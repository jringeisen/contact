// The thinning half of tools/make_vehicles.py. Reads [{file, vertices, triangles, goal}] from the json named; each file holds
// 8 floats a vertex and then the corners. Overwrites them with only the corners that are left, and prints how many.
import {createRequire} from 'module'; import {pathToFileURL} from 'url'; import fs from 'fs';
const r = createRequire(process.env.NODE_MODULES + '/x.js');
const {MeshoptSimplifier: S} = await import(pathToFileURL(r.resolve('meshoptimizer')));
await S.ready;
for (const j of JSON.parse(fs.readFileSync(process.argv[2]))) {
  const b = fs.readFileSync(j.file), a = b.buffer.slice(b.byteOffset, b.byteOffset + b.length);
  const v = new Float32Array(a, 0, j.vertices * 8), pos = new Float32Array(j.vertices * 3), attr = new Float32Array(j.vertices * 5);
  for (let k = 0; k < j.vertices; k++) { pos.set(v.subarray(k * 8, k * 8 + 3), k * 3); attr.set(v.subarray(k * 8 + 3, k * 8 + 8), k * 5) }
  let idx = new Uint32Array(a, j.vertices * 32, j.triangles * 3), off = 0;
  if (j.goal < j.triangles) [idx, off] = S.simplifyWithAttributes(idx, pos, 3, attr, 5, [.2, .2, .2, .5, .5], null, j.goal * 3, .05, ['Prune']);
  if (j.rough && idx.length > j.goal * 3.9) [idx, off] = S.simplifySloppy(idx, pos, 3, null, j.goal * 3, j.rough);
  fs.writeFileSync(j.file, Buffer.from(Uint32Array.from(idx).buffer));
  console.log(JSON.stringify({left: idx.length / 3, off}));
}
