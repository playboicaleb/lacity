import fs from 'node:fs'
import {fileURLToPath} from "node:url"
process.chdir(fileURLToPath(new URL(".",import.meta.url)))
import assert from 'node:assert/strict'
import {loadCar,inspect,audit,output} from './adapt.js'
import {openZip} from './large.js'
import {zipSync} from './lib/fflate.module.js'
globalThis.ProgressEvent=class{}
globalThis.FileReader=class{async readAsArrayBuffer(blob){this.result=await blob.arrayBuffer();this.onloadend?.()}}
globalThis.self=globalThis
const {GLTFExporter}=await import('./lib/GLTFExporter.js')
for(let i=1;i<3;i++){
 let name='LC0'+i+'.glb',bytes=fs.readFileSync(name)
 let zip=zipSync({[name]:bytes}),list=await openZip(new Blob([zip]))
 assert.equal(list.models[0].name,name)
 let root=await loadCar(name,await list.read(name))
 let rows=inspect(root),check=audit(rows,i-1)
 console.log(name,rows.length,check.errors,check.warnings,check.scale,check.tris)
 let car=output(check,i-1),glb=await new GLTFExporter().parseAsync(car,{binary:true})
 let after=audit(inspect(await loadCar(name,glb)),i-1)
 assert.deepEqual(after.errors,[]);assert.equal(after.tris,check.tris)
 console.log(after.size.toArray(),glb.byteLength)
}
// Fixture KN5 sin recursos externos. Un nodo padre y siete mallas con pivotes conocidos.
function fixture(version){
 const chunks=[]
 function int(n){let b=Buffer.alloc(4);b.writeUInt32LE(n);chunks.push(b)}
 function float(n){let b=Buffer.alloc(4);b.writeFloatLE(n);chunks.push(b)}
 function text(s){int(s.length);chunks.push(Buffer.from(s))}
 function bytes(...values){chunks.push(Buffer.from(values))}
 chunks.push(Buffer.from('sc6969'));int(version);if(version>5)int(0)
 int(0);int(1);text('base');text('ksPerPixel');bytes(0,0);int(0);int(1);text('ksDiffuse');for(let i=0;i<10;i++)float(.5);int(0)
 int(1);text('ROOT');int(7);bytes(1)
 for(let i=0;i<16;i++)float(i%5===0?1:0)
 for(let [name,x,z] of [['WHEEL_LF',-1,-1.2],['WHEEL_RF',1,-1.2],['WHEEL_LR',-1,1.2],['WHEEL_RR',1,1.2],['STEER_HR',-.6,-.2],['COCKPIT_HR',0,0],['WINDSCREEN',0,-.4]]){
  int(2);text(name);int(0);bytes(1,1,1,0);int(3)
  for(let j=0;j<3;j++)for(let a of [x+j*.1,j===1?1:0,z,0,0,1,0,0,1,0,0])float(a)
  int(3);bytes(0,0,1,0,2,0);int(0);int(0);for(let j=0;j<6;j++)float(0);bytes(1)
 }
 return Uint8Array.from(Buffer.concat(chunks)).buffer
}
for(let v of [5,6]){
 let n=fixture(v)
 let rows=inspect(await loadCar('sample.kn5',n)),a=audit(rows,0)
 assert.deepEqual(a.errors,[]);assert.ok(Math.abs(a.scale-4.8)<.001)
 assert.equal(output(a,0).children.length,7)
 await assert.rejects(loadCar('bad.kn5',n.slice(0,42)))
 rows[0].role='Off';assert.ok(audit(rows,0).errors.length)
}
let obj=await loadCar('simple.obj',new TextEncoder().encode('o Tire\nv 0 0 0\nv 1 0 0\nv 1 1 0\nf 1 2 3\n').buffer)
assert.equal(inspect(obj)[0].tri,1)
console.log('KN5 5/6, truncado, rueda ausente y OBJ OK')
