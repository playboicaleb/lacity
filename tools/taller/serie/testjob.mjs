import {install,direct} from './publicar.js'
import assert from 'node:assert/strict'
const map={}
const el=id=>map[id]??={value:'',hidden:true}
globalThis.document={getElementById:el}
globalThis.localStorage={setItem(){},getItem(){return null}}
const pr={base:{ref:'main'},head:{repo:{full_name:'playboicaleb/lacity'},ref:'claude/vehiculos-5',sha:'abcd'},body:'(issue #5)',title:'Vehículos: publicar V003',number:7,changed_files:1,state:'open'}
const responses=[{number:5,user:{login:'test'}},{state:'closed'},[pr],[{filename:'src/shared/Config/Vehiculos.json'}],pr,{merged:true,sha:'def'},{workflow_runs:[{id:123,name:'Publicar en Roblox',conclusion:'success'}]},{jobs:[{steps:[{name:'Publicar',conclusion:'skipped'}]}]}]
globalThis.fetch=async()=>({ok:true,json:async()=>responses.shift()})
install()
el('access').value='dummy'
el('setAccess').onclick()
direct('Vehículo: publicar V003','prueba',{name:'Mar',brand:'Costa',id:'V003'})
await new Promise(r=>setTimeout(r,20))
await el('refreshJob').onclick()
assert.equal(el('confirmJob').hidden,false)
await el('confirmJob').onclick()
await el('refreshJob').onclick()
assert.match(el('jobStatus').textContent,/no consta el envío/)
responses.push({workflow_runs:[{id:124,name:'Publicar en Roblox',conclusion:'success'}]},{jobs:[{steps:[{name:'Publicar',conclusion:'success'}]}]})
await el('refreshJob').onclick()
assert.match(el('jobStatus').textContent,/Publicado en Roblox/)
console.log('OK')
