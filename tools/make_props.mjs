// The shape half of tools/make_props.py. Takes the chosen parts of a glTF, puts them in the middle with
// their feet on the ground, throws away see-through bits, thins them out, and writes one mesh to a .glb.
// Run: node make_props.mjs jobs.json   (needs @gltf-transform/core and meshoptimizer)
import {createRequire} from 'module'; import {pathToFileURL} from 'url'; import fs from 'fs';
const need = async n => { const r = createRequire((process.env.NODE_MODULES || process.cwd()) + '/x.js'); return import(pathToFileURL(r.resolve(n))) };
const {NodeIO, Document} = await need('@gltf-transform/core');
const {MeshoptSimplifier: S} = await need('meshoptimizer');
await S.ready;
const io = new NodeIO();
for (const job of JSON.parse(fs.readFileSync(process.argv[2]))) {
  const doc = await io.read(job.from), only = new RegExp(job.parts || '.'), sets = new Map();
  let lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9], before = 0;
  for (const node of doc.getRoot().listNodes()) {
    if (!node.getMesh() || !only.test(node.getName())) continue;
    const M = node.getWorldMatrix();
    for (const p of node.getMesh().listPrimitives()) {
      const mat = p.getMaterial();
      if (mat.getAlphaMode() === 'BLEND') continue;
      if (!sets.has(mat)) sets.set(mat, {v: [], i: []});
      const s = sets.get(mat), base = s.v.length / 8;
      const P = p.getAttribute('POSITION'), N = p.getAttribute('NORMAL'), U = p.getAttribute('TEXCOORD_0'), I = p.getIndices().getArray();
      for (let k = 0; k < P.getCount(); k++) {
        const a = P.getElement(k, []), n = N.getElement(k, []), t = U.getElement(k, []);
        const at = [0, 1, 2].map(r => M[r] * a[0] + M[4 + r] * a[1] + M[8 + r] * a[2] + M[12 + r]);
        const nn = [0, 1, 2].map(r => M[r] * n[0] + M[4 + r] * n[1] + M[8 + r] * n[2]), l = Math.hypot(...nn) || 1;
        for (let r = 0; r < 3; r++) { lo[r] = Math.min(lo[r], at[r]); hi[r] = Math.max(hi[r], at[r]) }
        s.v.push(...at, ...nn.map(x => x / l), ...t);
      }
      for (const k of I) s.i.push(base + k);
      before += I.length / 3;
    }
  }
  const out = new Document(), buf = out.createBuffer(), mesh = out.createMesh(job.name);
  const mid = [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2];
  let after = 0, k = 0, worst = 0; const pictures = [];
  for (const [mat, s] of sets) {
    const v = Float32Array.from(s.v), n = v.length / 8, pos = new Float32Array(n * 3), attr = new Float32Array(n * 5);
    for (let j = 0; j < n; j++) {
      for (let r = 0; r < 3; r++) pos[j * 3 + r] = v[j * 8 + r] - mid[r];
      attr.set(v.subarray(j * 8 + 3, j * 8 + 8), j * 5);
    }
    let idx = Uint32Array.from(s.i);
    const goal = Math.floor(job.triangles * s.i.length / 3 / before) * 3;
    if (idx.length > goal) {
      const [a, err] = S.simplifyWithAttributes(idx, pos, 3, attr, 5, [.25, .25, .25, .6, .6], null, goal, .08, ['Prune']);
      idx = a; worst = Math.max(worst, err);
      if (idx.length > goal * 1.3) idx = S.simplifySloppy(idx, pos, 3, null, goal, .08)[0];
    }
    const [map, count] = S.compactMesh(idx);
    const P = new Float32Array(count * 3), N = new Float32Array(count * 3), U = new Float32Array(count * 2);
    map.forEach((to, j) => { if (to !== 0xffffffff) { P.set(pos.subarray(j * 3, j * 3 + 3), to * 3); N.set(attr.subarray(j * 5, j * 5 + 3), to * 3); U.set(attr.subarray(j * 5 + 3, j * 5 + 5), to * 2) } });
    const acc = (type, a) => out.createAccessor().setType(type).setArray(a).setBuffer(buf);
    mesh.addPrimitive(out.createPrimitive().setAttribute('POSITION', acc('VEC3', P)).setAttribute('NORMAL', acc('VEC3', N)).setAttribute('TEXCOORD_0', acc('VEC2', U))
      .setIndices(acc('SCALAR', count < 65536 ? Uint16Array.from(idx) : idx)).setMaterial(out.createMaterial('s' + k++)));
    pictures.push([mat.getBaseColorTexture(), mat.getNormalTexture(), mat.getMetallicRoughnessTexture()].map(t => t && t.getURI()));
    after += idx.length / 3;
  }
  out.createScene().addChild(out.createNode(job.name).setMesh(mesh));
  await io.write(job.to, out);
  console.log(JSON.stringify({name: job.name, before, after, error: +worst.toFixed(4), size: hi.map((x, r) => +(x - lo[r]).toFixed(3)), pictures}));
}
