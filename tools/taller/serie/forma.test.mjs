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
