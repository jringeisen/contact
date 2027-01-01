// node dump.mjs in.gltf outdir : world-space triangles of each mesh node, one JSON header + raw floats
import {NodeIO} from '@gltf-transform/core'; import {ALL_EXTENSIONS} from '@gltf-transform/extensions';
import {MeshoptDecoder} from 'meshoptimizer'; import fs from 'fs'; import path from 'path';
await MeshoptDecoder.ready;
const io=new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({'meshopt.decoder':MeshoptDecoder});
const [,,inp,out]=process.argv; fs.mkdirSync(out,{recursive:true});
const doc=await io.read(inp); doc.getRoot().listTextures().forEach((t,i)=>{if(!t.getURI())t.setURI('picture_'+i+(t.getMimeType()==='image/png'?'.png':'.jpg'))}); // a .glb holds its pictures without names
const parts=[]; const bufs=[]; let off=0;
const put=a=>{const b=Buffer.from(a.buffer,a.byteOffset,a.byteLength);bufs.push(b);const o=off;off+=b.length;return [o,a.length]};
const mul=(a,b)=>{const r=new Array(16).fill(0);for(let c=0;c<4;c++)for(let i=0;i<4;i++)for(let k=0;k<4;k++)r[c*4+i]+=a[k*4+i]*b[c*4+k];return r};
for(const n of doc.getRoot().listNodes()){const m=n.getMesh();if(!m)continue;const sk=n.getSkin();let J=null;
 if(sk){const ib=sk.getInverseBindMatrices();J=sk.listJoints().map((j,i)=>mul(j.getWorldMatrix(),ib.getElement(i,[])))}
 const W=n.getWorldMatrix();
 m.listPrimitives().forEach((p,pi)=>{const P=p.getAttribute('POSITION'),N=p.getAttribute('NORMAL'),U=p.getAttribute('TEXCOORD_0'),I=p.getIndices();const c=P.getCount();
  const pos=new Float32Array(c*3),nor=new Float32Array(c*3),uv=new Float32Array(c*2),joint=new Float32Array(c);
  for(let i=0;i<c;i++){let M=W;if(J){const j=p.getAttribute('JOINTS_0').getElement(i,[]),w=p.getAttribute('WEIGHTS_0').getElement(i,[]);M=new Array(16).fill(0);let s=w.reduce((a,b)=>a+b,0),best=0;for(let k=0;k<4;k++){if(w[k]>w[best])best=k;for(let q=0;q<16;q++)M[q]+=J[j[k]][q]*w[k]/s}joint[i]=j[best]}
   const v=P.getElement(i,[]),q=N?N.getElement(i,[]):[0,1,0];for(let r=0;r<3;r++){pos[i*3+r]=M[r]*v[0]+M[4+r]*v[1]+M[8+r]*v[2]+M[12+r];nor[i*3+r]=M[r]*q[0]+M[4+r]*q[1]+M[8+r]*q[2]}
   if(U){const t=U.getElement(i,[]);uv[i*2]=t[0];uv[i*2+1]=t[1]}}
  const idx=I?Uint32Array.from(I.getArray()):Uint32Array.from({length:c},(_,i)=>i);
  const mt=p.getMaterial(),uri=t=>t?t.getURI():null;
  parts.push({name:n.getName(),mesh:m.getName(),n:c,pos:put(pos),nor:put(nor),uv:put(uv),joint:J?put(joint):null,joints:J?sk.listJoints().map(j=>j.getName()):null,idx:put(idx),
   mat:mt&&{name:mt.getName(),base:uri(mt.getBaseColorTexture()),mr:uri(mt.getMetallicRoughnessTexture()),nrm:uri(mt.getNormalTexture()),color:mt.getBaseColorFactor(),metal:mt.getMetallicFactor(),rough:mt.getRoughnessFactor(),alpha:mt.getAlphaMode()}})})}
fs.writeFileSync(path.join(out,'d.bin'),Buffer.concat(bufs));fs.writeFileSync(path.join(out,'d.json'),JSON.stringify(parts));
for(const t of doc.getRoot().listTextures())if(!/ktx2/.test(t.getURI())&&t.getImage()){fs.mkdirSync(path.join(out,path.dirname(t.getURI()||'x')),{recursive:true});fs.writeFileSync(path.join(out,t.getURI()||t.getName()+'.png'),t.getImage())}
console.log(inp.split('/').slice(-2).join('/'),parts.map(p=>[p.name,p.n,p.joints&&p.joints.length]).join(' | '));
