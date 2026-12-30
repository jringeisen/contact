// Thins out a mesh for tools/make_plants.py. Run: node thin.mjs <folder with p, a, i> <triangles>   (needs meshoptimizer)
import {createRequire} from 'module'; import {pathToFileURL} from 'url'; import fs from 'fs';
const need = async n => { const r = createRequire((process.env.NODE_MODULES || process.cwd()) + '/x.js'); return import(pathToFileURL(r.resolve(n))) };
const {MeshoptSimplifier: S} = await need('meshoptimizer');
await S.ready;
const [dir, goal] = process.argv.slice(2), read = f => { const b = fs.readFileSync(`${dir}/${f}`); return b.buffer.slice(b.byteOffset, b.byteOffset + b.length) };
const pos = new Float32Array(read('p')), attr = new Float32Array(read('a')), want = goal * 3;
let idx = new Uint32Array(read('i'));
idx = S.simplifyWithAttributes(idx, pos, 3, attr, 5, [.1, .1, .1, .05, .05], null, want, .5, ['Prune'])[0];
if (idx.length > want * 1.3) idx = S.simplifySloppy(idx, pos, 3, null, want, .5)[0];
fs.writeFileSync(`${dir}/o`, idx);
