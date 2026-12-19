import assert from 'node:assert/strict'
import * as T from './lib/three.js'
import {inspect,audit} from './adapt.js'
import {variant} from './design.js'
import {localPlans,parsePlans} from './forma.js'
const model=new T.Group()
function add(name,x,y,z,w=.6,h=.6,d=.6){
 const part=new T.Mesh(new T.BoxGeometry(w,h,d),new T.MeshStandardMaterial())
 part.name=name;part.position.set(x,y,z);model.add(part)
}
add('FL',-1,0,-1.5);add('FR',1,0,-1.5);add('RL',-1,0,1.5);add('RR',1,0,1.5)
add('Steering',-.5,.6,-.8);add('Interior',0,.5,0)
add('Body',0,.4,0,2,1,4.8)
add('glass_side',1,.9,0,.02,.5,1.2)
add('glass_rear',0,.9,1,1.7,.6,.4)
add('glass_07',0,.9,-.9,1.7,.55,.6)
const rows=inspect(model)
assert.deepEqual(rows.filter(r=>r.role==='Roof').map(r=>r.name),['glass_07'])
const checked=audit(rows,0)
assert.deepEqual(checked.errors,[])
const geom=(car,name)=>car.getObjectByName(name+'_1').geometry.attributes.position.array
const base=variant(checked,0,{shape:0})
const plans=localPlans(checked,3)
for(const p of plans){
 const result=variant(checked,0,{forma:p.v})
 assert.notDeepEqual(geom(base,'Body'),geom(result,'Body'))
 for(const k of ['FL','FR','RL','RR','Steering','Interior'])assert.deepEqual(geom(base,k),geom(result,k))
}
assert.deepEqual(geom(base,'Body'),geom(variant(checked,0,{shape:0}),'Body'))
const answer='LC1|xyz|Vela|'+plans[0].v.join(',')
assert.deepEqual(parsePlans(answer,'xyz')[0],plans[0])
assert.throws(()=>parsePlans(answer,'other'))
assert.throws(()=>parsePlans(answer+',400','xyz'))
assert.throws(()=>parsePlans(answer+'\n'+answer,'xyz'))
rows.find(r=>r.role==='Roof').role='Off'
assert.match(audit(rows,0).errors[0],/cristal delantero/)
console.log('OK · parabrisas, exclusión, original, tres propuestas, piezas fijas y respuesta')

import {measure} from './vision.js'
import {trace,addDetails} from './detalles.js'
const id='test123'
const stats=measure(base,id)
assert.equal(stats.parts.length,base.children.length)
assert.equal(stats.sections.length,13)
assert.ok(stats.parts.every(p=>p.samples.length%3===0))
const reply='LC2|'+id+'|Río|'+plans[1].v.join(',')+',33,44,21,0,-40,10,60,-5'
const plan=parsePlans(reply,id)[0]
assert.equal(plan.style.length,8)
assert.throws(()=>parsePlans(reply+',1',id))
assert.throws(()=>parsePlans(reply.replace('33,44','33,120'),id))
const before=base.children.length
add('LampFL',-.7,.25,-2.38,.4,.2,.1)
const car=variant(audit(inspect(model),0),0,{shape:0})
const lines=trace(car,9.6,plan.style)
assert.ok(lines.some(([k])=>k==='LampFL'))
assert.ok(!lines.some(([k])=>k==='Engine'))
addDetails(car,9.6,lines)
assert.equal(car.children.length,before+1+lines.length)
assert.ok(car.children.at(-1).geometry.attributes.position.array.every(Number.isFinite))
console.log('OK · inventario, LC2, proyección y omisión de motor ausente')

for(const plan of plans){
 const car=variant(checked,0,{forma:plan.v,nose:true,paint:'#d6d7d6'})
 assert.equal(car.userData.nose.version,1)
 const panels=car.children.filter(o=>o.userData.detail)
 assert.equal(panels.length,8)
 assert.ok(panels.every(o=>o.geometry.attributes.position.array.every(Number.isFinite)))
 const restored=variant(checked,0,{forma:plan.v,nose:car.userData.nose})
 assert.deepEqual(geom(restored,'BumperFront'),geom(car,'BumperFront'))
 assert.deepEqual(geom(base,'FL'),geom(car,'FL'))
}
console.log('OK · tres frentes, reconstrucción y ruedas')

const {replaceAccent}=await import('./detalles.js')
car.userData.lines=lines
const keep=car.getObjectByName('FL_1')
assert.ok(replaceAccent(car,9.6,0,40)>0)
assert.equal(car.getObjectByName('FL_1'),keep)
assert.throws(()=>replaceAccent(car,9.6,1,40))
assert.equal(replaceAccent(car,9.6,0,0),0)
assert.ok(!car.userData.lines.some(([k])=>k.startsWith('LampF')))
console.log('OK · regeneración de faros, rechazo y reversión')
