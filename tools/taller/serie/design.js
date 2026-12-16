import {warp,valid,localPlans,parsePlans} from './forma.js'
import {checkSize,openZip} from './large.js'
import {setupModels} from './models.js'
import * as T from './lib/three.js'
import {GLTFExporter} from './lib/GLTFExporter.js'
import {output,profiles,loadCar,inspect,audit} from './adapt.js?v=forma3'

const $=key=>document.getElementById('ds'+key)
const role=o=>o.name.replace(/_\d+$/,'')
const fixed=/^(FL|FR|RL|RR|Brake|Steering|Engine|Interior)$/
const center=o=>new T.Box3().setFromObject(o).getCenter(new T.Vector3())

// Work in the exporter's coordinate system. Leave the axle span and all pivots intact.
export function variant(check,index,{shape,level,zone,forma}){
 const car=output(check,index)
 if(forma){
  if(!valid(forma))throw Error('Propuesta inválida')
  const v=new T.Vector3()
  for(const o of car.children){
   if(fixed.test(role(o)))continue
   const g=o.geometry,p=g.attributes.position
   for(let j=0;j<p.count;j++){
    v.fromBufferAttribute(p,j).add(o.position)
    warp(v,profiles[index][0],forma)
    v.sub(o.position);p.setXYZ(j,v.x,v.y,v.z)
   }
   p.needsUpdate=true;g.computeBoundingBox();g.computeBoundingSphere()
  }
  return car
 }
 if(!shape)return car
 const bounds=new T.Box3().setFromObject(car),half=profiles[index][0]/2
 const width=Math.max(.1,bounds.max.x,-bounds.min.x)
 const slope=(value,min,max)=>{
  const u=T.MathUtils.clamp((value-min)/(max-min),0,1)
  return 6*u*(1-u)/(max-min)
 }
 const weight=[.12,.23,.36][level],v=new T.Vector3()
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
   const a=weight*t,x=v.x/width
   // Inverse transpose of the deformation keeps imported smooth shading at seams.
   const n=g.attributes.normal,sign=Math.sign(v.z)
   const dz=sign*weight*slope(Math.abs(v.z),half+.05,end)
   const normal=new T.Vector3().fromBufferAttribute(n,i)
   if(shape===1){
    normal.z/=1+sign*dz*(1-1.6*x*x)
    normal.x+=normal.z*sign*a*3.2*x/width
   }
   if(shape===2){
    normal.x/=1+a/width
    normal.z-=normal.x*x*dz
   }
   if(shape===3){
    normal.y/=1-a*slope(v.y,bounds.min.y,bounds.max.y)
    normal.z+=normal.y*dz*T.MathUtils.smoothstep(v.y,bounds.min.y,bounds.max.y)
   }
   normal.normalize()
   n.setXYZ(i,normal.x,normal.y,normal.z)
   if(shape===1)v.z+=Math.sign(v.z)*a*(1-1.6*x*x)
   if(shape===2)v.x+=x*a
   if(shape===3)v.y-=a*T.MathUtils.smoothstep(v.y,bounds.min.y,bounds.max.y)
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
   forma:settings.forma,manufacturer:settings.make,name:settings.name,profile:'LC0'+(index+1)}
  return await new GLTFExporter().parseAsync(car,{binary:true,maxTextureSize:1024})
 }finally{release(car)}
}

const read=(key,fallback=[])=>{
 try{return JSON.parse(localStorage.getItem(key))??fallback}catch{return fallback}
}
export function studio(api,download,dispose){
 let preview,key,stop=false,urls=[]
 const selection=setupModels(()=>api.model&&!api.check.errors.length)
 const report=s=>$('Report').textContent=s
 let chosen=null,proposals=[],originalKey=''
 function provider(){
  const name=$('Provider').value,local=name==='local'
  $('Remote').hidden=local
  $('Build').textContent=local?'Crear versión LaCity':'Aplicar diseño de '+name
  $('Instructions').textContent='Usa tu suscripción en otra pestaña. Elige allí el modelo de razonamiento que prefieras. Solo copias medidas, grupos e instrucciones. El archivo queda aquí.'
  $('Chat').href=name==='Claude'?'https://claude.ai/new':'https://chatgpt.com/'
  $('Chat').textContent='2 · Abrir '+name+' y pegar la solicitud ↗'
  $('Prompt').hidden=true;$('Reply').value=''
 }
 $('Provider').onchange=provider
 provider()
 function requestText(){
  const c=api.check
  return ['Diseña '+$('Count').value+' propuestas distintas y originales para un vehículo ficticio LaCity, sin logotipos ni referencias de marca. Mantén el arquetipo, materiales y cabina. El taller aplicará tus parámetros a las mallas actuales.',
  'Dimensiones ancho, alto y largo en studs '+c.size.toArray().map(x=>x.toFixed(2)).join(',')+' batalla '+profiles[api.index][0]+'. Grupos '+Object.keys(c.groups).join(',')+'.',
  'Estilo '+$('Level').value+'. '+$('Intent').value,
  'Responde exclusivamente una línea por propuesta con este formato: LC1|'+originalKey+'|Nombre ficticio|16 enteros separados por comas entre -100 y 100, sin espacios. Al menos uno debe superar 20 en magnitud.',
  'Primeros 8 valores frente, otros 8 trasera. En cada extremo: ancho, ensanche superior, altura exterior, altura intermedia, altura central, saliente central, saliente lateral e inclinación longitudinal. Positivo ensancha, sube o alarga. Usa contrastes coherentes y evita extremos simultáneos.'].join('\n')
 }
 $('Copy').onclick=async()=>{
  $('Prompt').value=requestText()
  try{await navigator.clipboard.writeText($('Prompt').value);$('Status').textContent='Copiado. Abre el chat y pega la solicitud.'}
  catch{$('Prompt').hidden=false;$('Prompt').select();$('Status').textContent='Copia el texto seleccionado.'}
 }
 function pick(p){
  chosen=p
  $('Shape').selectedIndex=0;$('Zone').selectedIndex=0;$('View').selectedIndex=0
  $('Name').value=p?.name||''
  $('Use').hidden=!p
  for(const [i,b] of [...$('Choices').children].entries())b.classList.toggle('on',i===proposals.indexOf(p)+1)
  draw()
  $('Status').textContent=p?'Vista 3D · '+p.name+' · '+p.provider:'Original'
 }
 function choices(){
  $('Choices').replaceChildren(...[null,...proposals].map(p=>{
   const b=document.createElement('button')
   b.textContent=p?.name||'Original';b.onclick=()=>pick(p);return b
  }))
 }
 $('Build').onclick=()=>{
  try{
   const provider=$('Provider').value
   const items=provider==='local'?localPlans(api.check,Number($('Count').value)):parsePlans($('Reply').value,originalKey)
   if(provider!=='local'&&items.length!==Number($('Count').value))throw Error('La cantidad de propuestas no coincide. Ajusta el selector.')
   proposals=items.map(p=>({...p,provider:provider==='local'?'Taller local':provider}))
   choices();pick(proposals[0])
   try{localStorage.setItem(key+':plans',JSON.stringify(proposals))}catch{}
   $('Choices').scrollIntoView({block:'nearest'})
  }catch(e){$('Status').textContent=e.message}
 }
 $('Use').onclick=()=>{
  if(!chosen)return
  if(!api.newDesign){$('Status').textContent='Catálogo no disponible. Puedes descargar el GLB.';return}
  const v=settings()
  api.newDesign({v:v.forma,name:v.name||chosen.name,make:v.make||'LaCity',provider:chosen.provider})
 }

 const settings=()=>({plan:chosen,forma:chosen?.v.map(n=>Math.round(n*[.8,.9,1][$('Level').selectedIndex])),shape:$('Shape').selectedIndex,level:$('Level').selectedIndex,zone:$('Zone').selectedIndex,
  make:$('Make').value.trim(),name:$('Name').value.trim()})
 const leave=()=>{
  if(!preview)return
  api.scene.remove(preview);release(preview);preview=null
  document.getElementById('hint').textContent='Toca una pieza para editarla'
  api.model.visible=true;api.render()
 }
 function draw(published){
  leave()
  if(!api.model||api.check.errors.length)return
  document.getElementById('hint').textContent='Vista de diseño · Gira con un dedo'
  const final=Array.isArray(published)
  preview=variant(api.check,api.index,final?{forma:published}:settings())
  const mode=final?0:$('View').selectedIndex
  let visible=0
  for(const o of preview.children){
   const r=role(o)
   if(mode===1)o.visible=/^(Interior|Steering)$/.test(r)
   if(mode===2)o.visible=/^(Engine|Brake|Exhaust|FL|FR|RL|RR)$/.test(r)
   if(mode===3)o.visible=!['Hood','Deck'].includes(r)
   if(mode===4)o.position.addScaledVector(o.position.clone().normalize(),1.3)
   if(o.visible)visible++
   if(!final&&$('Finish').checked&&o.material.userData.paint){
    o.material=o.material.clone();o.userData.preview=true
    o.material.metalness=.5;o.material.roughness=.32
   }
  }
  if(!final&&$('Dummy').checked)guide(preview,api.index)
  preview.applyMatrix4(api.check.transform.clone().invert())
  api.model.visible=false;api.scene.add(preview);api.render()
  report(visible?visible+' mallas visibles · '+api.check.tris+' triángulos en total. '+api.check.warnings.join(' '):'No hay piezas asignadas a esta capa.')
 }
 function history(){
  $('History').replaceChildren(new Option('Seleccionar versión',''),...read(key).map((v,i)=>new Option((i+1)+' · '+(v.name||v.date),i)))
  $('Brands').replaceChildren(...read('lc:brands').map(n=>new Option(n,n)))
 }
 function enter(){
  document.getElementById('notice').textContent=''
  $('Source').textContent=api.source||'Abre el archivo del carro'
  const invalid=!api.model||!!api.check.errors.length
  for(const k of ['Export','Save','Brief','History'])$(k).disabled=invalid
  $('Controls').hidden=invalid
  if(invalid){$('Status').textContent='';report(api.model?api.check.errors.join(' · '):'Abre un carro o procesa un lote.');return}
  const data=JSON.stringify([api.source,api.index,api.recipe(),api.check.live.map(r=>[r.id,r.tri,r.box.min,r.box.max])])
  let hash=2166136261
  for(let i=0;i<data.length;i++)hash=Math.imul(hash^data.charCodeAt(i),16777619)
  if(key!=='lc:design:v1:'+hash){
   key='lc:design:v1:'+hash
   originalKey=(hash>>>0).toString(36)
   proposals=[];chosen=null;$('Use').hidden=true;$('Status').textContent=''
   $('Choices').replaceChildren();$('Reply').value='';$('Prompt').hidden=true
   const stored=read(key+':plans')
   if(Array.isArray(stored)&&stored.length&&stored.length<=3&&stored.every(p=>valid(p?.v))){
    proposals=stored;choices();$('Status').textContent='Propuestas guardadas. Elige una para verla.'
   }
   $('Name').value='';$('Make').value=''
   for(const k of ['Shape','Zone','Level','View'])$(k).selectedIndex=0
  }
  history();draw();selection()
 }
 const launch=()=>{
  if(api.model){api.pane(5);return}
  api.designAfterOpen=true
  const input=document.getElementById('in')
  input.oncancel=()=>{api.designAfterOpen=false}
  input.click()
 }
 document.getElementById('designOpen').onclick=launch
 for(const button of document.querySelectorAll('[data-design]')){
  button.onclick=launch
 }
 for(const button of document.querySelectorAll('[data-design-section]')){
  button.onclick=()=>{
   const details=document.getElementById(button.dataset.designSection)
   details.open=true
   details.scrollIntoView({block:'center'})
  }
 }
 for(const k of ['Shape','Zone','Level','View','Dummy','Finish'])$(k).onchange=draw
 for(const k of ['Shape','Zone'])$(k).onchange=()=>{chosen=null;$('Use').hidden=true;$('Status').textContent='Ajuste manual';draw()}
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
  for(const k of ['Shape','Zone','Level'])$(k).selectedIndex=v[k.toLowerCase()]
  chosen=v.plan||null;$('Use').hidden=!chosen
  proposals=chosen?[chosen]:[];choices()
  $('Name').value=v.name;$('Make').value=v.make;draw()
 }
 $('Export').onclick=async()=>{
  const v=settings()
  $('Export').disabled=true
  try{download(await encode(api.check,api.index,v),(v.name||'LaCity')+'.glb','model/gltf-binary')}
  catch(e){report(e.message)}finally{$('Export').disabled=false}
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
     checkSize(file.size,zip)
     let data
     if(zip){
      const pack=await openZip(file)
      name=pack.models[0].name
      data=await pack.read(name)
     }else data=await file.arrayBuffer()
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
 api.previewDesign=v=>v?draw(v):leave()
 return {enter,leave}
}
