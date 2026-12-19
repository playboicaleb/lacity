import {checkSize,openZip} from './large.js'
import {studio,variant} from './design.js?v=guia-ruedas'
import * as T from './lib/three.js'
import {OrbitControls} from './lib/OrbitControls.js'
import {RoomEnvironment} from './lib/RoomEnvironment.js'
import {GLTFExporter} from './lib/GLTFExporter.js'
import {findWind,loadCar,inspect,roles,profiles,audit,output} from './adapt.js?v=guia-ruedas'
import {deflateSync,strToU8} from './lib/fflate.module.js'
import {init as garage} from './garaje.js?v=direct3'
const $=id=>document.getElementById(id),C=document.querySelector('canvas'),tabs=[...document.querySelectorAll('nav button')]
const scene=new T.Scene(),camera=new T.PerspectiveCamera(36,1,.01,500)
const renderer=new T.WebGLRenderer({canvas:C,antialias:true})
renderer.setPixelRatio(Math.min(devicePixelRatio,1.5))
renderer.toneMapping=T.ACESFilmicToneMapping
scene.background=new T.Color('#cdd1ca')
scene.environment=new T.PMREMGenerator(renderer).fromScene(new RoomEnvironment(),.04).texture
const sun=new T.DirectionalLight(0xfff8ee,2.3);sun.position.set(-7,11,-6)
scene.add(sun,new T.HemisphereLight(0xddeaff,0xffddbf,1.2))
const orbit=new OrbitControls(camera,C)
orbit.enablePan=false
const box=new T.Box3Helper(new T.Box3(),0x57fa48)
box.visible=false;scene.add(box)
let model,rows=[],picked,tab=0,solo=false,zip,source='',revision=0,check,saveURL,skinName=''
const index=()=>Number($('profile').value),code=()=>'LC0'+(index()+1)
function render(){renderer.render(scene,camera)}
orbit.addEventListener('change',render)
function fit(){
 const bounds=new T.Box3()
 for(let r of rows)if(r.o.visible)bounds.union(r.box)
 if(bounds.isEmpty())return
 let radius=bounds.getSize(new T.Vector3()).length()*.51
 if(!radius)return
 orbit.target.copy(bounds.getCenter(new T.Vector3()))
 const dist=radius/Math.sin(Math.atan(Math.tan(camera.fov*Math.PI/360)*Math.min(1,camera.aspect)))
 camera.position.copy(orbit.target).addScaledVector(new T.Vector3(-.82,.46,-1).normalize(),dist)
 camera.near=radius*.0005;camera.far=radius*55;camera.updateProjectionMatrix()
 orbit.minDistance=radius*.01;orbit.maxDistance=radius*15;orbit.update();render()
}
new ResizeObserver(()=>{let w=C.clientWidth,h=C.clientHeight;if(w*h){renderer.setSize(w,h,false);camera.aspect=w/h;camera.updateProjectionMatrix();fit()}}).observe(C.parentElement)
$('home').onclick=fit
const openDesign = new URLSearchParams(location.search).get('vista') === 'diseno'
function pane(i){
 tab=i
 tabs.forEach((button,index)=>button.classList.toggle('on',index===i))
 for(let index=0;index<=5;index++)$('pane'+index).hidden=index!==i
 $('designOpen').classList.toggle('on',i===5)
 $('designOpen').setAttribute('aria-pressed',String(i===5))
 document.querySelector('aside').scrollTop=0
 if(i!==1&&solo){solo=false;visibility();fit()}
 design.leave();api.onpane?.(i)
 if(i===1)showCenterGuide()
 if(i===5)design.enter()
 box.visible=!!picked&&i===1;render()
}
tabs.forEach((t,i)=>t.onclick=()=>pane(i))
$('next').onclick=()=>pane(1);$('verify').onclick=()=>pane(2)
for(const [i,n] of ['Cuña corta · V10','Cuña larga · V12','Gran turismo','Berlinetta','Sedán','Familiar','Todoterreno','Pickup'].entries())$('profile').add(new Option('LC0'+(i+1)+' · '+n,i))
for(const [v,label] of Object.entries(roles))$('role').add(new Option(label,v))
function visibility(){
 for(let r of rows)r.o.visible=solo?r===picked:r.role!=='Off'
 $('isolate').textContent=solo?'Ver todo':'Aislar';render()
}
function select(r){
 picked=r;box.visible=!!r&&tab===1
 $('markWind').hidden=!r||!!check?.groups?.Roof
 $('picked').textContent=r?r.path+' · '+r.tri.toLocaleString('es')+' triángulos':'Sin coincidencias'
 for(let id of ['role','pivot','isolate','undo'])$(id).disabled=!r
 $('parts').selectedIndex=-1
 if(r){
 $('parts').value=String(r.id);$('role').value=r.role
 box.box.copy(r.box)
 $('pivot').disabled=!['FL','FR','RL','RR','Steering'].includes(r.role)
 }else solo=false
 visibility();if(solo)fit()
}
$('restoreList').onclick=()=>{$('query').value='';list(picked)}
function list(prefer){
 $('restoreList').hidden=!$('query').value.trim()
 let q=$('query').value.trim().toLowerCase(),first=null,found=false,frag=document.createDocumentFragment()
 rows.forEach((r,i)=>{
 if(!(r.path+' '+roles[r.role]+' '+roles[r.prev||r.home]).toLowerCase().includes(q))return
 first??=r;found ||= r===prefer
 frag.append(new Option((r.role==='Off'?'× ':'')+r.name+' · '+roles[r.prev||r.role]+' #'+r.id,r.id))
 })
 $('parts').replaceChildren(frag);select(found?prefer:$('parts').options.length===1?first:null)
}
function review(){
 check=audit(rows,index())
 const wind=check.groups.Roof
 $('wind').hidden=!source||!!wind&&!wind.some(r=>r.inferred)
 $('windMsg').textContent=wind?'Parabrisas detectado por su posición. Puedes revisar la pieza.':'No reconocimos el cristal delantero por su nombre. Tócalo en el carro y confirma la pieza.'
 $('windFix').textContent=wind?'Ver parabrisas':'Identificar parabrisas'
 $('markWind').hidden=!!wind||!picked
 let {errors,warnings,size,scale,tris,live}=check
 $('stats').textContent=source?source+' · '+live.length+' mallas · '+tris.toLocaleString('es')+' tri.':'Sin coche abierto · pulsa «Abrir archivo» para ver uno aquí'
 $('dims').textContent='Batalla objetivo '+profiles[index()][0]+' studs · '+(index()<4?'2 plazas':'4 plazas')
 $('code').textContent=code();if($('pubProfile'))$('pubProfile').textContent=code()
 $('result').textContent=errors.length?'Revisa el montaje':'Listo para exportar'
 $('result').className=errors.length?'warn':'good'
 $('report').textContent=[...errors,...warnings,...(errors.length?[]:['Escala × '+scale.toFixed(3),'Ancho × alto × largo en studs',size.toArray().map(v=>v.toFixed(2)).join(' × '),'Comprueba la posición de los asientos en Studio.'])].join('\n')
 $('save').disabled=!!errors.length;$('send').disabled=!!errors.length;$('spec').disabled=!rows.length
 if(tab===1)showCenterGuide()
}
$('profile').onchange=review
$('query').oninput=()=>list()
function current(){
 const opt=$('parts').selectedOptions[0]
 return opt&&rows.find(r=>String(r.id)===opt.value)
}
$('parts').onchange=()=>select(current())
$('isolate').onclick=()=>{solo=!solo;visibility();fit()}
function update(){ $('query').value='';list(picked);review();groups();remember() }
// grupos: quitar o poner todas las piezas de una función de una vez
function groups(){
 const count={},off={}
 for(const r of rows){const g=r.role==='Off'?r.prev:r.role;if(!g)continue;count[g]=(count[g]||0)+1;if(r.role==='Off')off[g]=(off[g]||0)+1}
 $('groups').replaceChildren(...Object.keys(roles).filter(g=>count[g]&&g!=='Off').map(g=>{
 const b=document.createElement('button'),all=off[g]===count[g]
 b.textContent=(off[g]?'Restaurar '+off[g]+' · ':'')+roles[g]+' · '+count[g];b.className=all?'off':''
 b.onclick=()=>{
 for(const r of rows){if(off[g]){if(r.role==='Off'&&r.prev===g){r.role=g;delete r.prev}}else if(r.role===g){r.prev=g;r.role='Off'}}
 update()
 }
 return b
 }))
}
// pintura: tiñe los materiales de pintura del coche (en el juego, SurfaceAppearance.Color)
const swatches=['#b01218','#f2b705','#e8e8e6','#121417','#1d4e89','#2f7d4f','#ff6a00','#7b7f86']
for(const c of swatches){const b=document.createElement('button');b.style.background=c;b.ariaLabel=c;b.onclick=()=>{$('paint').value=c;paint(c)};$('swatches').append(b)}
function paint(c){model?.traverse(o=>{for(const m of [o.material].flat())if(m?.userData?.paint)m.color.set(c)});render();remember()}
$('paint').oninput=e=>paint(e.target.value)
// receta: lo que el taller en la nube necesita para repetir este montaje (comprimida para pegarla)
function recipe(){
 const parts={}
 for(const r of rows)parts[r.path]=r.role
 return {v:1,source,skin:skinName,profile:code(),paint:$('paint').value,parts}
}
let chosenCenters={}
function remember(){
 try{if(source)localStorage.setItem('receta:'+source,JSON.stringify({...recipe(),centers:chosenCenters}))}catch{}
}
function restore(){
 let saved;try{saved=JSON.parse(localStorage.getItem('receta:'+source)||'null')}catch{}
 if(!saved)return
 for(const r of rows){const role=saved.parts?.[r.path];if(role&&Object.hasOwn(roles,role)){if(role==='Off'&&r.role!=='Off')r.prev=r.role;r.role=role}}
 for(const [role,path] of Object.entries(saved.centers||{})){
  if(!['FL','FR','RL','RR','Steering'].includes(role))continue
  const i=rows.findIndex(row=>row.role===role&&row.path===path)
  if(i<0)continue
  rows.unshift(...rows.splice(i,1));chosenCenters[role]=path
 }
 if(saved.paint){$('paint').value=saved.paint;paint(saved.paint)}
}
$('send').onclick=async()=>{
 const json=JSON.stringify({...recipe(),...api.draftRecipe?.()}),z=deflateSync(strToU8(json),{level:9})
 let bin='';for(const b of z)bin+=String.fromCharCode(b)
 const text='RECETA-TALLER:'+btoa(bin)
 $('receta').hidden=false;$('receta').value=text
 try{await navigator.clipboard.writeText(text);message('Receta copiada ('+rows.filter(r=>r.role!==r.home).length+' cambios tuyos).')}
 catch{$('receta').select();message('Mantén pulsado el texto para copiarlo y pégalo en el chat del proyecto.')}
}
$('role').onchange=()=>{
 const r=current()
 if(!r||r!==picked)return
 if($('role').value==='Off'&&r.role!=='Off')r.prev=r.role
 else if($('role').value!=='Off')delete r.prev
 r.role=$('role').value;update()
}
$('undo').onclick=()=>{
 const r=current()
 if(!r||r!==picked)return
 r.role=r.prev||r.home
 delete r.prev
 update()
}
function setCenter(row){
 rows.splice(rows.indexOf(row),1);rows.unshift(row)
 chosenCenters[row.role]=row.path
 update()
}
$('pivot').onclick=()=>{
 if(!picked)return
 setCenter(picked);$('picked').textContent+=' · Centro seleccionado'
}
let centerGuide=false
function showCenterGuide(){
 const issues=check?.pivotIssues||[]
 const issue=issues.find(item=>item.candidates.length)||issues[0]
 $('centerGuide').hidden=!centerGuide&&!issue
 if($('centerGuide').hidden)return
 const options=issue?.candidates||[]
 $('centerCandidates').hidden=!options.length
 $('centerApply').hidden=!options.length
 $('centerBack').hidden=!!issue
 $('centerOptions').replaceChildren(...options.map((row,i)=>new Option(
  (i===0?'Sugerida · ':'')+row.name+' · '+row.tri.toLocaleString('es')+' triángulos',
  String(row.id))))
 $('centerGuideTitle').textContent=issue?roles[issue.role]:'Centros revisados'
 $('centerGuideStatus').textContent=!issue?'Puedes volver a LaCity IA.':
  issues.length+' por corregir. '+(options.length?'Comprueba en el visor que la pieza corresponde a esta rueda.':
  'No encontramos una pieza válida para este centro. Prueba una variante más ligera (LOD) del mismo coche. Si solo tienes este archivo, la pieza central necesita simplificarse antes de importarla.')
 if(centerGuide&&options.length)select(options[0])
}
function openCenterGuide(){
 centerGuide=true;pane(1);$('centerGuide').scrollIntoView({block:'nearest'})
}
function centerCandidate(){
 const id=$('centerOptions').value
 return check.pivotIssues.flatMap(issue=>issue.candidates).find(row=>String(row.id)===id)
}
$('centerOptions').onchange=()=>select(centerCandidate()||null)
$('centerApply').onclick=()=>{
 const row=centerCandidate()
 if(!row)return
 centerGuide=true;setCenter(row)
}
$('centerBack').onclick=()=>pane(5)
let start
C.addEventListener('pointerdown',e=>start=e)
C.addEventListener('pointerup',e=>{
 if(tab===5||(tab===2&&!$('chosenDesign').hidden)||!start||!model||Math.hypot(e.clientX-start.clientX,e.clientY-start.clientY)>6)return
 let b=C.getBoundingClientRect(),ray=new T.Raycaster()
 ray.setFromCamera(new T.Vector2((e.clientX-b.left)*2/b.width-1,1-(e.clientY-b.top)*2/b.height),camera)
 let hits=ray.intersectObjects(rows.filter(r=>r.o.visible).map(r=>r.o),false)
 if(!hits.length){select(null);return}
let hit=hits[0]
 $('query').value='';pane(1);$('advParts').open=true;list(rows.find(r=>r.o===hit.object));if(!check.groups.Roof)$('markWind').scrollIntoView({block:'nearest'})
})
$('windFix').onclick=()=>{
 pane(1);$('query').value='';$('advParts').open=true
 const r=check.groups.Roof?.[0]||findWind(rows)
 list(r)
 if(r){solo=true;visibility();fit()}
 $('advParts').scrollIntoView({block:'nearest'})
}
$('markWind').onclick=()=>{
 const r=current()
 if(!r||r!==picked||check.groups.Roof)return
 solo=false;r.role='Roof';delete r.prev;delete r.inferred;update();fit()
 message('Parabrisas asignado a '+r.name+'. Ya puedes abrir Crear LaCity.')
}
function dispose(root){
 let items=new Set()
 root?.traverse(o=>{if(o.geometry)items.add(o.geometry);for(let m of [o.material].flat())if(m){items.add(m);for(let v of Object.values(m))if(v?.isTexture)items.add(v)}})
 items.forEach(x=>{x.image?.close?.();x.dispose()})
}
function message(s){$('notice').textContent=s}
async function load(name,read,profile){
 let token=++revision;message('Abriendo '+name+'…');pane(0)
 try{
 let root=await loadCar(name,await read())
 if(token!==revision){dispose(root);return}
 let next=inspect(root)
 if(model){scene.remove(model);dispose(model)}
 model=root;scene.add(root);rows=next;source=name.split('/').pop();solo=false
 centerGuide=false;chosenCenters={}
 if(profile!=null)$('profile').value=profile
 $('query').value='';$('sourceInfo').textContent=root.userData.notice||'Vista estática. Revisa funciones, escala y materiales antes de exportar.'
 skinName=root.userData.skinName||''
 const first=[];root.traverse(o=>{for(const m of [o.material].flat())if(m?.userData?.paint)first.push(m)})
 if(first[0])$('paint').value='#'+first[0].color.getHexString()
 restore()
 if(!rows.some(r=>r.role==='Roof')){
  const r=findWind(rows)
  if(r&&r.role!=='Off'&&(r.role==='Glass'||r.inferred)){r.role='Roof';r.inferred=true}
 }
 list();review();groups();fit();message('');$('hint').textContent='Toca una pieza para editarla'
 $('empty').hidden=true
 api.onload?.()
 if(openDesign||api.designAfterOpen){api.designAfterOpen=false;pane(5)}
 }catch(e){if(token===revision)message('No se pudo abrir. '+e.message+(model?' Sigue visible el modelo anterior.':''))}
}
function sample(i){
 zip=null;$('archive').hidden=true
 let name='LC0'+(i+1)+'.glb'
 load(name,async()=>{let r=await fetch(name);if(!r.ok)throw Error('Muestra no disponible.');return r.arrayBuffer()},i)
}
$('sample1').onclick=()=>sample(0);$('sample2').onclick=()=>sample(1)
$('open').onclick=()=>$('in').click()
for(const b of document.querySelectorAll('[data-open]'))b.onclick=()=>$('in').click()
$('in').onchange=async e=>{
 const file=e.target.files[0];if(!file)return;e.target.value=''
 pane(0);zip=null;$('archive').hidden=true
 let token=++revision,compressed=/\.zip$/i.test(file.name)
 try{checkSize(file.size,compressed)}catch(err){message(err.message);return}
 if(/\.json$/i.test(file.name)){
 try{
 if(file.size>8*1024*1024)throw Error('La ficha supera 8 MB.')
 let data=JSON.parse(await file.text())
 if(token!==revision)return
 const preset=profiles.findIndex((_,i)=>data.profile==='LC0'+(i+1))
 if(!model||preset<0||data.source!==source||!Array.isArray(data.parts)||data.parts.length!==rows.length)throw Error('Abre primero el mismo modelo que usaste para guardar la ficha.')
 const byID=new Map(rows.map(r=>[r.id,r]))
 const sorted=data.parts.map(p=>{
 let r=byID.get(p.id)
 if(!r||r.path!==p.path||r.tri!==p.tri||!Object.hasOwn(roles,p.role))throw Error('La ficha y las piezas no coinciden.')
 byID.delete(p.id)
 return r
 })
 rows=sorted;rows.forEach((r,i)=>r.role=data.parts[i].role)
 $('profile').value=preset;solo=false;update();fit();message('Montaje restaurado.')
 }catch(err){message(err.message)}
 return
 }
 if(!compressed)return load(file.name,()=>file.arrayBuffer())
 try{
 const data=await openZip(file);if(token!==revision)return
 let files=data.models
 zip=data;$('files').replaceChildren(...files.map(f=>new Option(f.name+' · '+(f.size/1048576).toFixed(1)+' MB',f.name)))
 $('skin').replaceChildren(...data.skins.map(n=>new Option(n,n)));$('skin').parentElement.hidden=!$('skin').options.length
 $('archive').hidden=false;message('Cargando el coche…');$('read').click()
 }catch(err){message(err.message)}
}
$('read').onclick=()=>{let n=$('files').value;const skin=$('skin').value;load(n,()=>zip.read(n,skin))}
function download(data,name,type){
 if(saveURL)URL.revokeObjectURL(saveURL)
 saveURL=URL.createObjectURL(new Blob([data],{type}))
 let a=document.createElement('a');a.download=name;a.href=saveURL;document.body.append(a);a.click();a.remove()
}
$('save').onclick=async()=>{
 let car
 try{
 $('save').disabled=true;message('Preparando mallas…')
 let name=code()
 const v=api.draftRecipe?.()
 car=v?.forma?variant(check,index(),{...v,paint:recipe().paint}):output(check,index())
 let result=await new GLTFExporter().parseAsync(car,{binary:true,maxTextureSize:1024,onlyVisible:true})
 download(result,name+'.glb','model/gltf-binary');message('GLB preparado · '+car.children.length+' mallas. En iPhone elige Guardar en Archivos.')
 }catch(e){message('Error de exportación. '+e.message)}
 finally{car?.children.forEach(o=>{o.geometry.dispose();if(o.userData.detail)o.material.dispose()});$('save').disabled=!!check.errors.length}
}
$('spec').onclick=()=>download(JSON.stringify({source,profile:code(),scale:check.scale,size:check.size,errors:check.errors,warnings:check.warnings,parts:rows.map(({id,path,role,tri})=>({id,path,role,tri}))},null,2),code()+'.json','application/json')
// lo que necesitan el garaje, el taller de pruebas y la publicación (garaje.js)
const api={renderer,scene,camera,orbit,render,fit,message,pane,recipe,code,openCenterGuide,
 get rows(){return rows},get model(){return model},get check(){return check},get source(){return source},get index(){return index()}}
const design=studio(api,download,dispose)
garage(api)
review();if(!document.body.dataset.nosample&&!new URLSearchParams(location.search).has('coche'))sample(0)
if(openDesign)pane(5)
