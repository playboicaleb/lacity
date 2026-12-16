import {compatible,buildPilot} from './pilot.js'
import {setupModels} from './models.js'
import * as T from './lib/three.js'
import {GLTFExporter} from './lib/GLTFExporter.js'
import {output,profiles,archive,loadCar,inspect,audit} from './adapt.js'

const $=key=>document.getElementById('ds'+key)
const role=o=>o.name.replace(/_\d+$/,'')
const fixed=/^(FL|FR|RL|RR|Brake|Steering|Engine|Interior)$/
const center=o=>new T.Box3().setFromObject(o).getCenter(new T.Vector3())

// Work in the exporter's coordinate system. Leave the axle span and all pivots intact.
export function variant(check,index,{shape,level,zone,plan}){
 if(shape===5&&!compatible(check))throw Error('Este diseño requiere la malla original del Pur Sport.')
 const car=output(check,index)
 if(shape===5)return buildPilot(car,profiles[index][0])
 if(!shape)return car
 const bounds=new T.Box3().setFromObject(car),half=profiles[index][0]/2
 const width=Math.max(.1,bounds.max.x,-bounds.min.x)
 const slope=(value,min,max)=>{
  const u=T.MathUtils.clamp((value-min)/(max-min),0,1)
  return 6*u*(1-u)/(max-min)
 }
 const strength=[.12,.23,.36][level],v=new T.Vector3()
 for(const o of car.children){
  if(fixed.test(role(o)))continue
  const g=o.geometry,p=g.attributes.position
  let changed=false
  for(let i=0;i<p.count;i++){
   v.fromBufferAttribute(p,i).add(o.position)
   const back=v.z>0
   if((zone===1&&back)||(zone===2&&!back))continue
   const end=back?bounds.max.z:-bounds.min.z
   if(end<=half+.05)continue
   const t=T.MathUtils.smoothstep(Math.abs(v.z),half+.05,end)
   if(!t)continue
   const endPlan=shape===4?plan[back?'trasera':'frente']:null
   const style=endPlan?endPlan.forma:shape
   const weight=endPlan?strength*endPlan.intensidad:strength
   const a=weight*t,x=v.x/width
   // Inverse transpose of the deformation keeps imported smooth shading at seams.
   const n=g.attributes.normal,sign=Math.sign(v.z)
   const dz=sign*weight*slope(Math.abs(v.z),half+.05,end)
   const normal=new T.Vector3().fromBufferAttribute(n,i)
   if(style===1){
    normal.z/=1+sign*dz*(1-1.6*x*x)
    normal.x+=normal.z*sign*a*3.2*x/width
   }
   if(style===2){
    normal.x/=1+a/width
    normal.z-=normal.x*x*dz
   }
   if(style===3){
    normal.y/=1-a*slope(v.y,bounds.min.y,bounds.max.y)
    normal.z+=normal.y*dz*T.MathUtils.smoothstep(v.y,bounds.min.y,bounds.max.y)
   }
   normal.normalize()
   n.setXYZ(i,normal.x,normal.y,normal.z)
   if(style===1)v.z+=Math.sign(v.z)*a*(1-1.6*x*x)
   if(style===2)v.x+=x*a
   if(style===3)v.y-=a*T.MathUtils.smoothstep(v.y,bounds.min.y,bounds.max.y)
   v.sub(o.position)
   p.setXYZ(i,v.x,v.y,v.z)
   changed=true
  }
  if(changed){p.needsUpdate=true;g.computeBoundingBox();g.computeBoundingSphere();g.attributes.normal.needsUpdate=true}
 }
 return car
}

function guide(car,index){
 const wheel=center(car.getObjectByName('Steering_1'))
 const base=profiles[index][0],seat=wheel.clone()
 seat.z+=base*.24
 seat.y=-car.getObjectByName('FL_1').geometry.boundingBox.getSize(new T.Vector3()).y/2+base*.1
 const dummy=new T.Group(),mat=new T.MeshBasicMaterial({color:0xb8ff70,wireframe:true,depthTest:false})
 function block(x,y,z,w,h,d){
  const o=new T.Mesh(new T.BoxGeometry(w,h,d),mat)
  o.position.set(x,y,z);o.userData.preview=true;o.renderOrder=5;dummy.add(o)
 }
 block(0,2.6,0,1.2,1.2,1.2)
 block(0,1,0,2,2,1)
 for(const s of [-1,1]){
  block(s*1.23,1.42,-.75,.52,.55,1.8)
  block(s*.48,.2,-.85,.86,.65,1.7)
  block(s*.48,-.45,-1.7,.75,1.45,.7)
 }
 dummy.position.copy(seat);car.add(dummy)
}

function release(car){
 car?.traverse(o=>{if(o.isMesh){o.geometry.dispose();if(o.userData.preview)o.material.dispose()}})
}
async function encode(check,index,settings){
 const car=variant(check,index,settings)
 try{
  car.userData.lacity={version:1,shape:settings.shape,zone:settings.zone,level:settings.level,
   manufacturer:settings.make,name:settings.name,profile:'LC0'+(index+1)}
  return await new GLTFExporter().parseAsync(car,{binary:true,maxTextureSize:1024})
 }finally{release(car)}
}

const read=(key,fallback=[])=>{
 try{return JSON.parse(localStorage.getItem(key))??fallback}catch{return fallback}
}
export function studio(api,download,dispose){
 let plan=null
 let preview,key,stop=false,urls=[]
 const selection=setupModels(()=>api.model&&!api.check.errors.length)
 const report=s=>$('Report').textContent=s
 const settings=()=>({plan:$('Shape').selectedIndex===4?plan:null,shape:$('Shape').selectedIndex,level:$('Level').selectedIndex,zone:$('Zone').selectedIndex,
  make:$('Make').value.trim(),name:$('Name').value.trim()})
 const leave=()=>{
  if(!preview)return
  api.scene.remove(preview);release(preview);preview=null
  document.getElementById('hint').textContent='Toca una pieza para editarla'
  api.model.visible=true;api.render()
 }
 function draw(){
  leave()
  if(!api.model||api.check.errors.length)return
  document.getElementById('hint').textContent='Vista de diseño · Gira con un dedo'
  $('Pilot').textContent=$('Shape').selectedIndex===5?'Comparar con original':'Crear versión LaCity · Pur Sport'
  preview=variant(api.check,api.index,settings())
  const mode=$('View').selectedIndex
  let visible=0
  for(const o of preview.children){
   const r=role(o)
   if(mode===1)o.visible=/^(Interior|Steering)$/.test(r)
   if(mode===2)o.visible=/^(Engine|Brake|Exhaust|FL|FR|RL|RR)$/.test(r)
   if(mode===3)o.visible=!['Hood','Deck'].includes(r)
   if(mode===4)o.position.addScaledVector(o.position.clone().normalize(),1.3)
   if(o.visible)visible++
   if($('Finish').checked&&o.material.userData.paint){
    o.material=o.material.clone();o.userData.preview=true
    o.material.metalness=.5;o.material.roughness=.32
   }
  }
  if($('Dummy').checked)guide(preview,api.index)
  preview.applyMatrix4(api.check.transform.clone().invert())
  api.model.visible=false;api.scene.add(preview);api.render()
  report(visible?visible+' mallas visibles · '+api.check.tris+' triángulos en total. '+api.check.warnings.join(' '):'No hay piezas asignadas a esta capa.')
 }
 function history(){
  $('History').replaceChildren(new Option('Seleccionar versión',''),...read(key).map((v,i)=>new Option((i+1)+' · '+(v.name||v.date),i)))
  $('Brands').replaceChildren(...read('lc:brands').map(n=>new Option(n,n)))
 }
 function enter(){
  $('QuickSave').disabled=!api.model||!!api.check.errors.length
  $('QuickSave').onclick=()=>$('Export').click()
  $('Pilot').hidden=!api.model||!!api.check.errors.length||!compatible(api.check)
  const invalid=!api.model||!!api.check.errors.length
  for(const k of ['Export','Save','Brief','History','Copy','Apply'])$(k).disabled=invalid
  if(invalid){report(api.model?api.check.errors.join(' · '):'Abre un carro o procesa un lote.');return}
  const data=JSON.stringify([api.source,api.index,api.recipe(),api.check.live.map(r=>[r.id,r.tri,r.box.min,r.box.max])])
  let hash=2166136261
  for(let i=0;i<data.length;i++)hash=Math.imul(hash^data.charCodeAt(i),16777619)
  if(key!=='lc:design:v1:'+hash){
   plan=null
   $('Answer').value=''
   $('Prompt').hidden=true
   $('Feedback').textContent=''
   key='lc:design:v1:'+hash
   $('Name').value='';$('Make').value=''
   for(const k of ['Shape','Zone','Level','View'])$(k).selectedIndex=0
  }
  history();draw();selection()
 }
 document.getElementById('designOpen').onclick=()=>api.pane(5)
 for(const button of document.querySelectorAll('[data-design]')){
  button.onclick=()=>api.pane(5)
 }
 for(const button of document.querySelectorAll('[data-design-section]')){
  button.onclick=()=>{
   const details=document.getElementById(button.dataset.designSection)
   details.open=true
   details.scrollIntoView({block:'center'})
  }
 }
 for(const k of ['Shape','Zone','Level','View','Dummy','Finish'])$(k).onchange=draw
 $('Save').onclick=()=>{
  const v=settings()
  try{
   if(v.make)localStorage.setItem('lc:brands',JSON.stringify([...new Set([...read('lc:brands'),v.make])]))
   localStorage.setItem(key,JSON.stringify([...read(key),{...v,date:new Date().toLocaleString()}]))
   history();report('Ajustes guardados en este navegador. Conserva el archivo fuente y descarga el GLB.')
  }catch{report('No se pudo guardar. Descarga el GLB.')}
 }
 $('History').onchange=()=>{
  const v=read(key)[$('History').value];if(!v)return
  if(v.shape===5&&!compatible(api.check))return
  plan=v.plan||null
  for(const k of ['Shape','Zone','Level'])$(k).selectedIndex=v[k.toLowerCase()]
  $('Name').value=v.name;$('Make').value=v.make;draw()
 }
 $('Export').onclick=async()=>{
  const v=settings()
  $('Export').disabled=true
  try{download(await encode(api.check,api.index,v),(v.name||'LaCity')+'.glb','model/gltf-binary')}
  catch(e){report(e.message)}finally{$('Export').disabled=false}
 }
 $('Pilot').onclick=()=>{
  $('Shape').selectedIndex=$('Shape').selectedIndex===5?0:5
  $('View').selectedIndex=0
  draw()
 }
 function updateTask(){
  const creating=$('Task').selectedIndex===1
  $('Create').hidden=!creating
  $('Brief').hidden=creating
 }
 $('Task').onchange=updateTask
 updateTask()
 $('Copy').onclick=async()=>{
  const chosen=selection()
  if($('Brief').disabled){$('Feedback').textContent='Revisa el saldo del agente o el montaje.';return}
  const prompt=[
   'Diseña una versión de fábrica de LaCity para este vehículo. Usa la captura y las medidas. Conserva ejes, ruedas y cabina R15. Propón un frente y una trasera coherentes con la marca y deja espacio para emblemas.',
   'Devuelve solo JSON con frente y trasera. Cada uno lleva forma (1 punta central, 2 hombros anchos, 3 perfil bajo) e intensidad decimal entre 0.1 y 1. Personaliza cada extremo según su silueta.',
   'Formato: {"frente":{"forma":1,"intensidad":0.7},"trasera":{"forma":2,"intensidad":0.5}}',
   JSON.stringify({archivo:api.source,marca:$('Make').value,medidas:api.check.size.toArray(),piezas:Object.keys(api.check.groups),estilo:$('Level').value,preferencias:$('Notes').value})
  ].join('\n')
  $('Prompt').value=prompt
  try{
   await navigator.clipboard.writeText(prompt)
   $('Feedback').textContent='Pedido copiado. Pégalo en '+chosen.agent+' usando '+chosen.model+'.'
  }catch{
   $('Prompt').hidden=false
   $('Prompt').select()
   $('Feedback').textContent='Copia el texto seleccionado.'
  }
 }
 $('Apply').onclick=()=>{
  try{
   const parsed=JSON.parse($('Answer').value.trim().replace(/^```(?:json)?\s*|\s*```$/gi,''))
   for(const part of [parsed.frente,parsed.trasera]){
    if(![1,2,3].includes(part?.forma)||!Number.isFinite(part.intensidad)||part.intensidad<0.1||part.intensidad>1)throw Error()
   }
   plan={frente:parsed.frente,trasera:parsed.trasera}
   $('Shape').selectedIndex=4
   $('Zone').selectedIndex=0
   $('View').selectedIndex=0
   draw()
   $('Feedback').textContent='Forma aplicada. Compara con Original y guarda la copia con Descargar GLB.'
  }catch{
   $('Feedback').textContent='Pega el JSON completo con frente y trasera. Cada extremo necesita forma e intensidad.'
  }
 }
 $('Brief').onclick=()=>{
  const c=api.check
  const brief={source:api.source,settings:settings(),profile:api.code(),...selection(),
   review:['Solo bloqueos','Bloqueos y coherencia visual','Auditar también uniones, cabina, materiales y piezas ocultas'][$('Budget').selectedIndex],
   notes:$('Notes').value,triangles:c.tris,groups:Object.fromEntries(Object.entries(c.groups).map(([r,a])=>[r,a.length])),
   warnings:c.warnings,task:'Revisar solo la versión de fábrica. Conservar original, pivotes, UV y compatibilidad R15. Priorizar correcciones locales. No publicar.'}
  download(JSON.stringify(brief,null,2),'revision.json','application/json')
 }
 $('Stop').onclick=()=>{stop=true}
 $('Run').onclick=async()=>{
  const files=[...$('Files').files],log=$('Log'),index=api.index,v=settings()
  if(!files.length||files.length>10){report('Elige de 1 a 10 archivos.');return}
  if(!v.shape){report('Elige una propuesta distinta de Original para el lote.');return}
  urls.forEach(url=>URL.revokeObjectURL(url));urls=[];log.replaceChildren()
  stop=false;$('Run').disabled=true;$('Stop').disabled=false
  try{
   for(const file of files){
    if(stop)break
    const line=document.createElement('p');log.append(line);line.textContent=file.name+' · Leyendo…'
    await new Promise(r=>setTimeout(r,30))
    let root
    try{
     let name=file.name
     const zip=/\.zip$/i.test(name)
     if(file.size>(zip?180:120)*1048576)throw Error('Archivo demasiado grande')
     let data=await file.arrayBuffer()
     if(zip){
      name=archive(data)[0].name
      const prior=archive.skin
      try{archive.skin='';data=archive(data,name)}finally{archive.skin=prior}
     }
     root=await loadCar(name,data)
     const check=audit(inspect(root),index)
     if(check.errors.length)throw Error(check.errors.join(' · '))
     const glb=await encode(check,index,{...v,name:''})
     const link=document.createElement('a')
     link.href=URL.createObjectURL(new Blob([glb],{type:'model/gltf-binary'}));urls.push(link.href)
     link.download=urls.length+'-'+name.split('/').pop().replace(/\.[^.]+$/,'')+'-LC.glb'
     link.textContent='Descargar '+link.download
     line.textContent=check.warnings.join(' · ')+' ';line.append(link)
    }catch(e){line.textContent=file.name+' · '+e.message}finally{if(root)dispose(root)}
   }
  }finally{$('Run').disabled=false;$('Stop').disabled=true}
 }
 return {enter,leave}
}
