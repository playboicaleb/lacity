// node --experimental-default-type=module tools/taller/tests/design.mjs
import assert from 'node:assert/strict'
import * as T from '../serie/lib/three.js'
import {inspect,audit} from '../serie/adapt.js'
import {variant} from '../serie/design.js'
const root=new T.Group()
for(const [name,x,y,z] of [['FL',-3,0,-4.8],['FR',3,0,-4.8],['RL',-3,0,4.8],['RR',3,0,4.8],['Interior',0,1,0],['Steering',-2,1,-1],['Glass.001',0,3,0],['Body',0,1,0]]){
 const dims=name==='Body'?[8,2,15]:name==='Glass.001'?[6,1,3]:[1,1,1]
 const o=new T.Mesh(new T.BoxGeometry(...dims),new T.MeshStandardMaterial())
 o.name=name+'_1';o.position.set(x,y,z);root.add(o)
}
const check=audit(inspect(root),0)
assert.deepEqual(check.errors,[])
assert(check.groups.Roof[0].inferredGlass)
const make=(shape,zone=0)=>variant(check,0,{level:0,shape,zone})
const positions=(car,part)=>car.getObjectByName(part+'_1').geometry.attributes.position.array
const original=make(0)
for(const shape of [1,2,3]){
 const car=make(shape,1)
 for(const part of ['FL','FR','RL','RR','Interior','Steering'])assert.deepEqual(positions(car,part),positions(original,part))
 const a=positions(original,'Body'),b=positions(car,'Body')
 assert.notDeepEqual(a,b)
 for(let i=0;i<a.length;i+=3)if(a[i+2]>0)assert.deepEqual(a.slice(i,i+3),b.slice(i,i+3))
 assert(car.getObjectByName('Body_1').geometry.attributes.normal.array.every(Number.isFinite))
}
assert.deepEqual(positions(make(0),'Body'),positions(original,'Body'))
