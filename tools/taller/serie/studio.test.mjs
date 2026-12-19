import assert from 'node:assert/strict'
import fs from 'node:fs'
globalThis.location={hash:''}
const {classify}=await import('./garaje.js')
import {inspect,audit,loadCar} from './adapt.js'
import {anchors} from './cabin.js'
import {operations,coat,candidates} from './components.js'

globalThis.ProgressEvent=class{}
const bytes=fs.readFileSync(new URL('LC01.glb',import.meta.url))
const rows=inspect(await loadCar('LC01.glb',bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.length)))
const row=rows.find(r=>r.name==='Dash_1'),m=row.o.material,original=m.color.clone()
const op={path:row.path,finish:'cuero',color:'#441122'}
assert.equal(operations(rows,[op]).length,1)
assert.throws(()=>operations(rows,[op,op]))
assert.throws(()=>operations([...rows,row],[op]))
assert.throws(()=>operations(rows,[{...op,finish:'__proto__'}]))
const after=coat(m,op)
assert.equal(after.color.getHexString(),'441122')
assert.equal(after.roughness,.62)
assert.ok(original.equals(m.color))
m.userData.slots=['logo_wheel.dds']
assert.ok(candidates(row))
assert.equal(classify({name:'Urus',tags:['4x4']},rows).category,'SUVs')
for(const i of [0,6]){
 const check=audit(rows,i)
 const driver=anchors(check,i,[0,0,0,0])
 const rear=anchors(check,i,[0,0,0,0],3)
 assert.equal(driver.seat.x,-rear.seat.x)
 assert.ok(Math.abs(rear.seat.z-driver.seat.z-3.24)<1e-6)
 const adjusted=anchors(check,i,[0,-.2,0,0])
 assert.ok(adjusted.roof>driver.roof)
 assert.ok(adjusted.eye.y<=adjusted.roof-.68)
}
console.log('OK · malla, color, mapa, ambigüedad, clasificación SUV y anclajes LC01/07')
