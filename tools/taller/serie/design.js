import {anchors} from './cabin.js'
import {section,build,applyNose} from './frente.js'
import {warp,valid,localPlans,parsePlans} from './forma.js?v=vision1'
import {sheet} from './vision.js'
import {trace,addDetails,replaceAccent} from './detalles.js'
import {checkSize,openZip} from './large.js'
import {setupModels} from './models.js'
import * as T from './lib/three.js'
import {GLTFExporter} from './lib/GLTFExporter.js'
import {roles as labels,output,profiles,wheelbase,loadCar,inspect,audit} from './adapt.js?v=studio147'

const $=key=>document.getElementById('ds'+key)
const role=o=>o.name.replace(/_\d+$/,'')
const fixed=/^(FL|FR|RL|RR|Brake|Steering|Engine|Interior)$/
const center=o=>new T.Box3().setFromObject(o).getCenter(new T.Vector3())

// Work in the exporter's coordinate system. Leave the axle span and all pivots intact.
export function variant(check,index,{shape,level,zone,forma,style,details,nose,paint}){
 const car=output(check,index)
 if(forma){
  if(!valid(forma))throw Error('Propuesta inválida')
  const v=new T.Vector3()
  for(const o of car.children){
   if(fixed.test(role(o)))continue
   const g=o.geometry,p=g.attributes.position
   for(let j=0;j<p.count;j++){
    v.fromBufferAttribute(p,j).add(o.position)
    warp(v,wheelbase(index),forma)
    v.sub(o.position);p.setXYZ(j,v.x,v.y,v.z)
   }
   p.needsUpdate=true;g.computeBoundingBox();g.computeBoundingSphere()
  }
  if(nose){
   const b=wheelbase(index),s=nose===true?section(car,b):null
   const spec=s?{version:1,section:s,style:style||[]}:nose
   if(spec!==true){
    applyNose(car,b,build(spec.section,forma,spec.style),paint||'#889397')
    car.userData.nose=spec
   }
  }
  if(style||details){
   const b=wheelbase(index),lines=details||trace(car,b,car.userData.nose?[0,style[1],0,0,...style.slice(4)]:style)
   addDetails(car,b,lines);car.userData.lines=lines
  }
  return car
 }
 if(!shape)return car
 const bounds=new T.Box3().setFromObject(car),half=wheelbase(index)/2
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

function guide(car,{seat,grip,floor,roof}){
 const dummy=new T.Group(),mat=new T.MeshBasicMaterial({color:0xb8ff70,wireframe:true,depthTest:false})
 function block(x,y,z,w,h,d){
  const o=new T.Mesh(new T.BoxGeometry(w,h,d),mat)
  o.position.set(x,y,z);o.userData.preview=true;o.renderOrder=5;dummy.add(o)
 }
 if(roof<3.2)mat.color.set(0xff6347)
 block(0,2.6,0,1.2,1.2,1.2)
 block(0,1,0,2,2,1)
 for(const s of [-1,1]){
  const hand=grip.clone().add(new T.Vector3(s*.72,.16,0))
  const shoulder=new T.Vector3(s*1.05,1.7,0)
  const arm=hand.clone().sub(shoulder)
  block(...hand.clone().lerp(shoulder,.5).toArray(),.42,.42,arm.length())
  dummy.children.at(-1).quaternion.setFromUnitVectors(new T.Vector3(0,0,1),arm.normalize())
  block(...hand.toArray(),.45,.4,.4)
  block(s*.48,.2,-.85,.86,.65,1.7)
  block(s*.48,floor/2+.25,-1.7,.65,Math.max(.1,-floor),.65)
  block(s*.48,floor+.4,Math.max(-2.9,Math.min(-1.85,grip.z-.45)),.65,.48,1)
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
  $('Build').textContent=local?'Crear versión LaCity':'4 · Aplicar diseño de '+name
  $('BlockedBuild').textContent=$('Build').textContent
  $('Instructions').textContent='Prepara una imagen con las vistas 3D y la solicitud. Tú eliges si la compartes. El ZIP se queda en tu dispositivo.'
  $('Chat').href=name==='Claude'?'https://claude.ai/new':'https://chatgpt.com/'
  $('Chat').textContent='2 · Abrir '+name+' y adjuntar la imagen ↗'
  $('Prompt').hidden=true;$('Reply').value=''
 }
 $('Provider').onchange=provider
 provider()
 let bundle=null,serial=0
 function resetSheet(){
  serial++
  if(bundle)URL.revokeObjectURL(bundle.url)
  bundle=null;$('FilesAI').hidden=true;$('Photo').removeAttribute('src')
  $('Prepare').disabled=false;$('Prepare').textContent='1 · Preparar fotos y medidas'
  $('Prompt').hidden=true;$('SheetMsg').textContent=''
 }
 function instructions(){
  const intent=$('Intent').value.trim().replace(/\s+/g,' ')
  return [
   'Analiza estas vistas. Diseña '+$('Count').value+' propuesta(s) distintas para LaCity. Conserva arquetipo, materiales y cabina. Sin marcas.',
   'Devuelve solo una línea por propuesta, formato exacto LC2|'+originalKey+'|Nombre ficticio|24 enteros separados por comas',
   'Enteros de −100 a 100. Sin espacios entre cifras. Al menos uno de los primeros 16 con valor absoluto ≥20.',
   '1–8 frente y 9–16 trasera. En cada extremo controla ancho, ensanche superior, alturas exterior, intermedia y central,',
   'salientes central y lateral e inclinación. Positivo ensancha, sube o alarga. Respeta las uniones y no satures los extremos.',
   '17–24 detalles en faros, pilotos, parrilla, defensa frontal, defensa trasera, tablero y dos líneas de motor, en ese orden.',
   $('Nose').value==='new'?'Nuevo frente. Parámetro 6 para cada propuesta en orden +80, -65, +35. El 17 ajusta luces, 19 parrilla y 20 tomas.':'0 omite el detalle. El signo define la pendiente y la magnitud el grosor. Usa solo zonas visibles y reconocibles.',
   'Transformación '+$('Level').value+'. '+(intent.slice(0,110)||'Define una firma visual original.'),
   intent.slice(110,220)]
 }
 $('Prepare').onclick=async()=>{
  resetSheet()
  const id=serial,lines=instructions(),key=originalKey
  $('Prepare').disabled=true;$('SheetMsg').textContent='Capturando el modelo original…'
  let original
  try{
   await new Promise(r=>setTimeout(r,30))
   if(id!==serial||document.getElementById('pane5').hidden)return
   leave()
   original=output(api.check,api.index)
   const {info,canvas}=sheet(api,original,key,lines)
   release(original);original=null
   const blob=await new Promise(r=>canvas.toBlob(r,'image/jpeg',.92))
   canvas.width=canvas.height=1
   if(!blob)throw Error('No se pudo crear la imagen.')
   if(id!==serial)return
   const photo=new File([blob],'LaCity-'+key+'.jpg',{type:'image/jpeg'})
   const url=URL.createObjectURL(photo)
   bundle={info,photo,url}
   $('Photo').src=url;$('FilesAI').hidden=false
   $('PhotoLink').href=url;$('PhotoLink').download=photo.name
   $('PastePhoto').hidden=!(window.ClipboardItem&&navigator.clipboard?.write)
   $('Share').hidden=!navigator.canShare?.({files:[photo]})
   $('Prompt').value=lines.join('\n')+'\nMedidas en studs '+info.size.join(' × ')+'. Batalla '+wheelbase(api.index)+'. Secciones Z, ancho, Y inferior y superior '+JSON.stringify(info.sections)+'. Grupos '+Object.keys(api.check.groups).join(', ')+'.'
   $('Prepare').textContent='Volver a capturar'
   $('SheetMsg').textContent='Lista. Adjunta la imagen completa al chat. Incluye la solicitud y el código '+key+'.'
  }catch(e){if(id===serial)$('SheetMsg').textContent='No se creó la lámina. '+e.message}
  finally{
   if(original)release(original)
   if(id===serial){$('Prepare').disabled=false;if(!document.getElementById('pane5').hidden&&!preview)draw()}
  }
 }
 $('PastePhoto').onclick=async()=>{
  if(!bundle)return
  try{
   const picture=$('Photo')
   const png=picture.decode().then(()=>new Promise((resolve,reject)=>{
    const canvas=document.createElement('canvas')
    canvas.width=picture.naturalWidth;canvas.height=picture.naturalHeight
    canvas.getContext('2d').drawImage(picture,0,0)
    canvas.toBlob(b=>{canvas.width=canvas.height=1;b?resolve(b):reject(Error('PNG'))},'image/png')
   }))
   await navigator.clipboard.write([new ClipboardItem({'image/png':png})])
   $('SheetMsg').textContent='Imagen copiada. Pégala en el chat y escribe «Diseña las propuestas de la imagen».'
  }catch{$('SheetMsg').textContent='Usa Compartir o guarda la imagen y adjúntala en el chat.'}
 }
 $('Share').onclick=async()=>{
  if(!bundle)return
  try{await navigator.share({files:[bundle.photo]})}
  catch(e){if(e.name!=='AbortError')$('SheetMsg').textContent='Guarda la imagen y adjúntala desde el chat.'}
 }
 $('Manifest').onclick=()=>{
  if(bundle)download(JSON.stringify(bundle.info),'Piezas-'+originalKey+'.txt','text/plain')
 }
 $('Copy').onclick=async()=>{
  try{await navigator.clipboard.writeText($('Prompt').value);$('SheetMsg').textContent='Texto copiado. Adjunta también la imagen para que la IA vea el carro.'}
  catch{$('Prompt').hidden=false;$('Prompt').select();$('SheetMsg').textContent='Copia el texto seleccionado y adjunta la imagen.'}
 }
 for(const k of ['Count','Intent','Level','Nose'])$(k).addEventListener('input',resetSheet)
 function pick(p){
  chosen=p
  $('Shape').selectedIndex=0;$('Zone').selectedIndex=0;$('View').selectedIndex=0
  $('Name').value=p?.name||''
  $('Use').hidden=!p
  for(const [i,b] of [...$('Choices').children].entries())b.classList.toggle('on',i===proposals.indexOf(p)+1)
  draw()
  $('Status').textContent=p?'Vista 3D · '+p.name+' · '+p.provider:'Original'
 }
 function selectAccent(){
  const i=$('Family').selectedIndex
  $('Stroke').value=chosen?.style?.[i]||0
  $('StrokeInfo').textContent=''
 }
 $('Family').onchange=selectAccent
 function accent(undo){
  if(!preview||!chosen)return
  const i=$('Family').selectedIndex
  const original=chosen.initialStyle||chosen.style||Array(8).fill(0)
  const value=undo?original[i]:Number($('Stroke').value)
  try{
   if($('View').selectedIndex!==0)throw Error('Selecciona la vista completa para editar.')
   const count=replaceAccent(preview,wheelbase(api.index),i,value)
   chosen.initialStyle=[...original];chosen.style=[...(chosen.style||original)]
   chosen.style[i]=value;$('Stroke').value=value
   $('StrokeInfo').textContent=$('Family').value+' · '+count+' trazos · '+(undo?'propuesta restaurada':'ajuste local')
   api.render()
   try{localStorage.setItem(key+':plans',JSON.stringify(proposals))}catch{}
  }catch(e){$('StrokeInfo').textContent=e.message}
 }
 $('ApplyStroke').onclick=()=>accent(false)
 $('UndoStroke').onclick=()=>accent(true)
 function choices(){
  $('Choices').replaceChildren(...[null,...proposals].map(p=>{
   const b=document.createElement('button')
   b.textContent=p?.name||'Original';b.onclick=()=>pick(p);return b
  }))
 }
 $('Build').onclick=()=>{
  try{
   const provider=$('Provider').value
   if(provider!=='local'&&!$('Reply').value.trim()){
    $('Status').textContent='Pega la respuesta de '+provider+' para aplicar el diseño.'
    $('Reply').focus();return
   }
   const items=provider==='local'?localPlans(api.check,Number($('Count').value)):parsePlans($('Reply').value,originalKey)
   if(provider!=='local')$('Received').textContent='Se recibieron '+items.length+' de '+$('Count').value+' propuestas. Puedes usar cualquiera de las recibidas.'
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
  if(v.nose&&!preview?.userData.nose){$('Status').textContent='No se pudo construir el frente. Selecciona Conservar frente para continuar.';return}
  api.newDesign({v:v.forma,nose:preview?.userData.nose,details:preview?.userData.lines||[],name:v.name||chosen.name,make:v.make||'LaCity',provider:chosen.provider})
 }

 $('Nose').onchange=()=>draw()
 const settings=()=>({nose:!!chosen&&$('Nose').value==='new',paint:api.recipe().paint,plan:chosen,style:chosen?.style,forma:chosen?.v.map(n=>Math.round(n*[.8,.9,1][$('Level').selectedIndex])),shape:$('Shape').selectedIndex,level:$('Level').selectedIndex,zone:$('Zone').selectedIndex,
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
  // Sin silueta, frente nuevo ni capa especial se ve el coche real: así se ven los cambios de la IA
  if(!published&&!chosen&&$('Nose').value!=='new'&&!$('View').selectedIndex&&!$('Dummy').checked&&!$('Finish').checked){report('');return}
  document.getElementById('hint').textContent='Vista de diseño · Gira con un dedo'
  const final=Array.isArray(published?.v)
  $('Accent').hidden=final||!chosen
  selectAccent()
  preview=variant(api.check,api.index,final?{forma:published.v,details:published.details,nose:published.nose,paint:api.recipe().paint}:settings())
  if(!final&&chosen?.style){
   const roles=[...new Set(preview.userData.lines.map(x=>x[0]))]
   $('DetailInfo').textContent=roles.length?'Detalles ajustados en '+roles.map(r=>labels[r]||r).join(', ')+'. Comprueba las uniones.':'Sin superficie continua para los detalles. Se aplicó la silueta.'
  }else $('DetailInfo').textContent=''
  if(!final&&chosen&&$('Nose').value==='new'){
   $('DetailInfo').textContent=preview.userData.nose?'Frente nuevo · parachoques, parrilla, tomas y faros. Revisa el encuentro con el capó y los guardabarros.':'No hay suficiente espacio delante de las ruedas. Se conserva el frente.'
  }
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
  if(!final&&$('Dummy').checked)guide(preview,anchors(api.check,api.index,api.cabin))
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
  $('Blocked').hidden=!invalid
  $('Fix').hidden=!api.model
  const centers=api.check?.pivotIssues?.length||0
  $('Fix').textContent=centers?'Corregir centros de giro':api.check.groups.Roof?'Revisar piezas':'Identificar parabrisas'
  if(invalid){
   $('Status').textContent=''
   $('BlockReason').textContent=!api.model?'Abre el archivo del coche para crear una versión.':
    centers?'Hay '+centers+(centers===1?' centro de giro por corregir.':' centros de giro por corregir.')+
     ' El taller te muestra las piezas válidas y te guía una por una.':api.check.errors.join(' · ')
   report('');return
  }
  const data=JSON.stringify([api.source,api.index,api.recipe(),api.check.live.map(r=>[r.id,r.tri,r.box.min,r.box.max])])
  let hash=2166136261
  for(let i=0;i<data.length;i++)hash=Math.imul(hash^data.charCodeAt(i),16777619)
  if(key!=='lc:design:v1:'+hash){
   key='lc:design:v1:'+hash
   resetSheet()
   originalKey=(hash>>>0).toString(36)
   $('Received').textContent='';proposals=[];chosen=null;$('Use').hidden=true;$('Status').textContent=''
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
 $('Fix').onclick=()=>{
  if(api.check.pivotIssues.length)api.openCenterGuide()
  else if(api.check.groups.Roof)api.pane(1)
  else document.getElementById('windFix').click()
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
  $('Nose').value=v.nose?'new':'keep';chosen=v.plan||null;$('Use').hidden=!chosen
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
  if(!v.shape&&!v.forma){report('Elige una propuesta distinta de Original para el lote.');return}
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
