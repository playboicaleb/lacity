import {anchors,cameraAt,fitSeat} from './cabin.js'
import {candidates} from './components.js'
import {build,normalize,PRESETS,small as ops_small0} from './ops.js'
import {check as rigCheck,autoFit,draw as drawRig} from './maniqui.js'
import {makePackage,readAnswer,localDesign,carKey,ZONE_LIST,fromModelado} from './ia.js'
import {checkSize,openZip} from './large.js'
import {studio,variant} from './design.js?v=studio147'
import * as T from './lib/three.js'
import {OrbitControls} from './lib/OrbitControls.js'
import {RoomEnvironment} from './lib/RoomEnvironment.js'
import {GLTFExporter} from './lib/GLTFExporter.js'
import {findWind,loadCar,inspect,roles,profiles,wheelbase,audit,output} from './adapt.js?v=studio147'
import {deflateSync,strToU8} from './lib/fflate.module.js'
import {init as garage} from './garaje.js?v=studio147'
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
let historyOps=[],cabin=[0,0,0,0],cutaway=false,before=false,storageKey=''
// Interior: por función, por nombre o por posición (dentro del volumen de la cabina), aunque la malla esté mal nombrada
const OUTSIDE=/^(FL|FR|RL|RR|Brake|Glass|Roof|Engine|Exhaust|Lamp|Mirror|Wing|Bumper|Hood|Deck|Grille|Sill|Off)/
function isInside(r){
 if(['Steering','Interior'].includes(r.role)||/seat|dash|cockpit|stitch|console|leather|headrest|pedal|asiento|tablero/i.test(r.path))return true
 if(OUTSIDE.test(r.role)||!check?.transform)return false
 const b=r.box.clone().applyMatrix4(check.transform),c=b.getCenter(new T.Vector3()),z=b.getSize(new T.Vector3()),S=check.size,base=wheelbase(index())
 return Math.abs(c.x)<.36*S.x&&c.z>-.42*base&&c.z<.42*base&&c.y<.72*S.y&&Math.max(z.x,z.y,z.z)<.55*Math.max(S.x,S.z)
}
const IN_GROUPS=[
 ['Asientos',r=>/seat|chair|asiento|headrest|cushion/i.test(r.path)],['Volante',r=>r.role==='Steering'||/steer|volante/i.test(r.path)],
 ['Tablero',r=>/dash|panel|gauge|cluster|screen|display|tablero|instrument/i.test(r.path)],['Consola',r=>/console|shift|gear|consola|lever/i.test(r.path)],
 ['Puertas',r=>/door|puerta/i.test(r.path)],['Techo',r=>/headliner|roof|ceiling|techo/i.test(r.path)],['Costuras',r=>/stitch|costura|seam/i.test(r.path)],['Otros',()=>true]]
function inGroup(r){return IN_GROUPS.find(([,f])=>f(r))[0]}
let inFilter=null
function catalogue(){
 const filter=inFilter||[isInside,candidates,()=>true][$('area').selectedIndex]
 const options=rows.filter(filter).map(r=>new Option(r.name+' · '+r.role+' #'+r.id,r.id))
 $('component').replaceChildren(new Option('Selecciona · '+options.length,''),...options)
 showPart(picked)
}
let startUV,rect
const atlas=$('atlas')
function drawAtlas(){
 const image=picked?.base?.map?.image
 if(!image||!$('mapEditor').open)return
 const scale=Math.min(1,768/Math.max(image.width,image.height))
 atlas.width=image.width*scale;atlas.height=image.height*scale
 const ctx=atlas.getContext('2d')
 ctx.drawImage(image,0,0,atlas.width,atlas.height)
 if(rect){
  const [l,t,r,b]=rect
  ctx.strokeStyle='#bbff55';ctx.lineWidth=3
  ctx.strokeRect(l*atlas.width,t*atlas.height,(r-l)*atlas.width,(b-t)*atlas.height)
 }
}
$('mapEditor').ontoggle=drawAtlas
const uv=e=>{const b=atlas.getBoundingClientRect();return [(e.clientX-b.left)/b.width,(e.clientY-b.top)/b.height].map(x=>Math.max(0,Math.min(1,x)))}
atlas.onpointerdown=e=>{atlas.setPointerCapture(e.pointerId);startUV=uv(e);rect=null;drawAtlas()}
atlas.onpointermove=e=>{
 if(!startUV)return
 const [x,y]=uv(e),[u,v]=startUV
 rect=[Math.min(x,u),Math.min(y,v),Math.max(x,u),Math.max(y,v)]
 drawAtlas()
}
atlas.onlostpointercapture=()=>startUV=null
for(const [id,modo] of [['cover','color'],['seal','emblema']])$(id).onclick=()=>runOps(()=>[{accion:'tapar',path:picked.path,color:modo==='emblema'?'#e8e8e8':null,modo,rect}],'Manual')
function releaseCoat(r){
 if(r.o.material===r.base)return
 if(r.o.material.map!==r.base.map)r.o.material.map?.dispose()
 r.o.material.dispose()
}
function showPart(r){
 rect=null;startUV=null;$('mapEditor').hidden=!r?.base?.map?.image||before
 if(!$('mapEditor').hidden)drawAtlas()
 $('component').value=r?.id??''
 $('surface').textContent=r?r.name+' · '+[r.base].flat().map(m=>[m.name,...(m.userData.slots||[]),m.map?.name].filter(Boolean).join(' / ')).join(', '):'Sin selección'
 $('coat').disabled=!r||r.role==='Off'
}
// Diseño por piezas (ops.js): cada operación es independiente, se puede deshacer sola y se repite igual en la nube
let opSeq=0
const AUTH={IA:'Hecho por la IA',Local:'Generador local',Manual:'A mano',Mapa:'A mano'}
function rebuild(paths){
 if(robloxView)robloxLook(false)
 for(const path of new Set(paths)){
  const r=rows.find(x=>x.path===path);if(!r)continue
  const ops=historyOps.filter(o=>o.path===path)
  releaseCoat(r)
  if(r.baseGeo){if(r.o.geometry!==r.baseGeo)r.o.geometry.dispose();r.o.geometry=r.baseGeo;delete r.baseGeo}
  r.hiddenByOp=false
  if(!ops.length){r.o.material=r.base;continue}
  const {m,geo,hidden}=build(r,ops,$('paint').value)
  r.o.material=m;r.hiddenByOp=hidden
  if(geo){r.baseGeo=r.o.geometry;r.o.geometry=geo}
 }
 visibility()
}
// Aplica una lista: las válidas entran, las que no se pueden hacer se explican (no se cae todo)
function applyOps(input,author,{zone,ids}={}){
 if(!Array.isArray(input))throw Error('Se esperaba una lista de operaciones')
 if(input.length>400)throw Error('Demasiadas operaciones (máximo 400)')
 const touched=[],rejected=[],ok=[]
 if(zone){for(const o of historyOps.filter(o=>o.autor===author&&(zone==='todo'||o.zona===zone)))touched.push(o.path);historyOps=historyOps.filter(o=>!(o.autor===author&&(zone==='todo'||o.zona===zone)))}
 for(const raw of input){
  try{const op=normalize(rows,raw,ids,check);op.id=++opSeq;op.autor=author;historyOps.push(op);ok.push(op);touched.push(op.path)}
  catch(e){rejected.push((raw?.pieza||raw?.path||'?')+': '+e.message)}
 }
 rebuild(touched);showHistory()
 return {ok,rejected}
}
function describe(op){
 const r=rows.find(x=>x.path===op.path),name=r?r.name:op.path.split('/').pop()
 const what={material:'material '+op.preset+(op.color?' '+op.color:''),tapar:op.modo==='emblema'?'logo tapado con emblema LaCity':'logo tapado',ocultar:'emblema quitado',rejilla:'rejilla '+op.patron,luz:'luz '+op.color}[op.accion]
 return name+' · '+what
}
// barra fija: qué coche, original o LaCity, si está guardado y qué falta para publicar
function status(){
 const el=$('status');if(!el)return
 if(!model){el.hidden=true;return}
 el.hidden=false
 const n=historyOps.length,ia=historyOps.filter(o=>o.autor==='IA').length
 el.textContent='Editando: '+source+' · '+(before?'viendo el ORIGINAL':n?'versión LaCity · '+n+' cambios'+(ia?' ('+ia+' de la IA)':''):'original sin cambios')+' · '+(storageKey?'guardado en este dispositivo':'sin guardar')+' · '+(check?.errors.length?'Falta: '+check.errors[0]:'listo para publicar')
}
function showHistory(){
 const by={}
 for(const op of historyOps)(by[op.autor]??=[]).push(op)
 const out=[]
 for(const [author,ops] of Object.entries(by)){
  const head=document.createElement('p');head.className='tag';head.textContent=(AUTH[author]||author)+' · '+ops.length+' cambios'
  const all=document.createElement('button');all.textContent='Deshacer todo';all.onclick=()=>{const paths=ops.map(o=>o.path);historyOps=historyOps.filter(o=>o.autor!==author);rebuild(paths);showHistory();remember();render()}
  out.push(head,all)
  for(const op of ops){
   const b=document.createElement('button');b.className='op'
   b.innerHTML='<span></span><small></small>';b.firstChild.textContent='↺ '+op.zona+' · '+describe(op);b.lastChild.textContent=op.motivo||''
   b.onclick=()=>{historyOps=historyOps.filter(o=>o!==op);rebuild([op.path]);showHistory();remember();render()}
   out.push(b)
  }
 }
 for(const id of ['changes','dzChanges'])$(id)?.replaceChildren(...out.map(n=>{const c=n.cloneNode(true);c.onclick=n.onclick;return c}))
 api.onops?.();status()
}
function runOps(read,author){
 try{const {ok,rejected}=applyOps(read(),author);remember();message(ok.length+' cambios aplicados.'+(rejected.length?' No se pudo: '+rejected.join(' · '):''))}
 catch(e){message(e.message)}
}
$('component').onchange=()=>{ $('query').value='';list(rows.find(r=>String(r.id)===$('component').value)) }
$('area').onchange=catalogue
for(const key of Object.keys(PRESETS))$('trim').add(new Option(key.replace('_',' '),key))
$('coat').onclick=()=>runOps(()=>[{accion:'material',path:picked.path,preset:$('trim').value,color:$('tone').value}],'Manual')
$('brief').onclick=()=>{
 const paths=new Set([...$('component').options].map(o=>o.value))
 const parts=rows.filter(r=>paths.has(String(r.id))&&r.role!=='Off').map(r=>[r.path,[r.base].flat().map(m=>m.name)])
 $('ops').value='Propón acabados coherentes con la pintura '+$('paint').value+'. Devuelve solo JSON [{"path":"ruta exacta","finish":"cuero","color":"#663322"}]. Una operación por pieza opaca, sin pintura, vidrio, insignias ni mapas compartidos con otros detalles. Acabados: '+Object.keys(finishes).join(', ')+'. Rutas y materiales: '+JSON.stringify(parts)
 $('ops').select()
}
$('applyOps').onclick=()=>runOps(()=>{const j=JSON.parse($('ops').value);return Array.isArray(j)?j:j.operaciones},'IA')
$('shell').onclick=()=>{cutaway=!cutaway;solo=false;visibility()}
function compare(on){
 before=on
 for(const r of rows){
  if(on){r.modified=r.o.material;r.o.material=r.base;if(r.baseGeo){r.modGeo=r.o.geometry;r.o.geometry=r.baseGeo}}
  else if(r.modified){r.o.material=r.modified;delete r.modified;if(r.modGeo){r.o.geometry=r.modGeo;delete r.modGeo}}
 }
 showPart(picked)
 $('compare').textContent=on?'Volver a LaCity':'Ver acabados originales';status()
 for(const id of ['coat','applyOps','changes'])$(id).hidden=on
 visibility()
}
$('compare').onclick=()=>compare(!before)
// Laboratorio R15: maniquí estándar contra las mallas reales (maniqui.js). Ajuste automático por vehículo.
let dummy=null
function fitCabin(){
 if(!check||check.errors.length)return
 const {cabin:c,res}=autoFit(api,[0,0,0,0],$('place').selectedIndex)
 cabin=c;syncSliders();pose();message(res.ok?'Asiento ajustado: el maniquí R15 cabe sin tocar nada.':'Ajustado lo posible. Revisa en rojo lo que aún no cabe.')
}
function syncSliders(){
 $('offsets').querySelectorAll('input').forEach((s,i)=>{s.value=cabin[i];s.previousSibling.textContent=cabin[i]})
}
$('autoSeat').onclick=()=>{fitCabin();remember()}
function pose(){
 if(!check||check.errors.length){message('Revisa el montaje antes de entrar en cabina.');return}
 const res=rigCheck(api,cabin,$('place').selectedIndex)
 $('clearance').replaceChildren(...res.rows.map(r=>{const d=document.createElement('div');d.className=r.ok?'good':'warn';d.textContent=(r.ok?'✓ ':'✗ ')+r.text;return d}))
 if(dummy){scene.remove(dummy);dummy.traverse(o=>{o.geometry?.dispose();o.material?.dispose()});dummy=null}
 if($('showRig')?.checked){dummy=drawRig(api,res);scene.add(dummy)}
 render()
 return res.pose
}
for(const [i,name] of ['Lateral','Altura','Hacia atrás','Altura de cámara'].entries()){
 const l=document.createElement('label'),s=document.createElement('input'),v=document.createElement('span')
 s.type='range';s.min=-1.2;s.max=1.2;s.step=.02;s.value=0
 s.oninput=()=>{cabin[i]=+s.value;v.textContent=s.value;pose();remember()}
 l.append(name+' ',v,s);$('offsets').append(l)
}
$('eyes').onclick=()=>{const a=pose();if(a)cameraAt(api,a)}
$('place').onchange=$('eyes').onclick
$('pose').onclick=()=>{$('showRig').checked=!$('showRig').checked;pose()}
$('showRig').onchange=()=>pose()


function pane(i){
 if(before)compare(false)
 if(robloxView)robloxLook(false)
 if(i===2&&model){$('factoryChecks').textContent='Revisión de fábrica · '+rows.filter(r=>r.role!=='Off'&&candidates(r)).length+' posibles marcas activas. '+(check?.errors.length?'Corrige el montaje.':(pose(),$('clearance').textContent))}
 if(i!==1&&i!==6&&cutaway){cutaway=false;visibility()}
 tab=i
 tabs.forEach(button=>button.classList.toggle('on',+button.dataset.pane===i))
 for(let index=0;index<=6;index++)$('pane'+index).hidden=index!==i
 $('designOpen').classList.toggle('on',i===5)
 $('designOpen').setAttribute('aria-pressed',String(i===5))
 document.querySelector('aside').scrollTop=0
 if(i!==1&&solo){solo=false;visibility();fit()}
 design.leave();api.onpane?.(i)
 if(i===1)showCenterGuide()
 if(i===5)design.enter()
 if(i===6)interiorEnter()
 if(dummy)dummy.visible=i===1||i===6
 status()
 box.visible=!!picked&&i===1;render()
}
tabs.forEach(t=>t.onclick=()=>pane(+t.dataset.pane))
$('next').onclick=()=>pane(1);$('verify').onclick=()=>pane(2)
for(const [i,n] of ['Cuña corta · V10','Cuña larga · V12','Gran turismo','Berlinetta','Sedán','Familiar','Todoterreno','Pickup'].entries())$('profile').add(new Option('LC0'+(i+1)+' · '+n,i))
for(const [v,label] of Object.entries(roles))$('role').add(new Option(label,v))
function visibility(){
 for(let r of rows)r.o.visible=solo?r===picked:r.role!=='Off'&&!(r.hiddenByOp&&!before)&&(!cutaway||isInside(r))
 $('shell').textContent=cutaway?'Mostrar carrocería':'Ocultar carrocería';$('isolate').textContent=solo?'Ver todo':'Aislar';render()
}
function select(r){
 picked=r;showPart(r);box.visible=!!r&&tab===1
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
 $('dims').textContent='Batalla objetivo '+wheelbase(index())+' studs · '+(index()<4?'2 plazas':'4 plazas')
 $('code').textContent=code();if($('pubProfile'))$('pubProfile').textContent=code()
 $('result').textContent=errors.length?'Revisa el montaje':'Listo para exportar'
 $('result').className=errors.length?'warn':'good'
 $('report').textContent=[...errors,...warnings,...(errors.length?[]:['Escala × '+scale.toFixed(3),'Ancho × alto × largo en studs',size.toArray().map(v=>v.toFixed(2)).join(' × '),'Comprueba la posición de los asientos en Studio.'])].join('\n')
 $('save').disabled=!!errors.length||tris>550000;$('send').disabled=!!errors.length;$('spec').disabled=!rows.length
 if(tab===1)showCenterGuide()
}
$('profile').onchange=()=>{review();fitCabin();remember()}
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
function paint(c,save=true){model?.traverse(o=>{for(const m of [o.material].flat())if(m?.userData?.paint)m.color.set(c)});render();if(save)remember()}
$('paint').oninput=e=>paint(e.target.value)
// receta: lo que el taller en la nube necesita para repetir este montaje (comprimida para pegarla)
function recipe(){
 const parts=Object.create(null)
 for(const r of rows)parts[r.path]=r.role
 const out={v:1,modelSHA256:model?.userData.modelSHA256,reviewedParts:true,cabin:[...cabin],ops:historyOps.map(({id,autor,...o})=>o),source,skin:skinName,profile:code(),paint:$('paint').value,parts}
 if(modelado)out.modelado=modelado // órdenes que Blender ejecuta en la nube (lacity-modelado-1)
 return out
}
function remember(){try{if(storageKey){
 localStorage.setItem(storageKey,JSON.stringify({...recipe(),centers:chosenCenters,historyOps,draft:api.getDraft?.()}))
 $('saved').textContent='Borrador local · '+source+' · vuelve a abrir el mismo archivo para recuperar'
 }}catch{$('saved').textContent='Sin guardar · comprueba el espacio disponible'}status()}
let chosenCenters={}
function restore(){
 let saved
 try{
  saved=JSON.parse(localStorage.getItem(storageKey)||'null')
  if(!saved){
   const legacy=JSON.parse(localStorage.getItem('receta:'+source)||'null')
   if(legacy?.parts&&legacy.skin===skinName&&Object.keys(legacy.parts).length===rows.length&&rows.every(r=>Object.hasOwn(legacy.parts,r.path)))saved=legacy
  }
 }catch{}
 if(!saved)return false
 for(const r of rows){const role=saved.parts?.[r.path];if(role&&Object.hasOwn(roles,role)){if(role==='Off'&&r.role!=='Off')r.prev=r.role;r.role=role}}
 if(saved.profile)$('profile').value=Number(saved.profile.slice(-1))-1
 if(saved.cabin)cabin=saved.cabin
 modelado=saved.modelado||null
 try{const prev=saved.historyOps||[];for(const a of new Set(prev.map(o=>o.autor||o.author||'Manual')))applyOps(prev.filter(o=>(o.autor||o.author||'Manual')===a),a)}
 catch{$('saved').textContent='Revisa los acabados recuperados'}
 api.restored=saved.draft
 if(saved.paint){$('paint').value=saved.paint;paint(saved.paint,false)}
 for(const [role,path] of Object.entries(saved.centers||{})){
  if(!['FL','FR','RL','RR','Steering'].includes(role))continue
  const i=rows.findIndex(row=>row.role===role&&row.path===path)
  if(i<0)continue
  rows.unshift(...rows.splice(i,1));chosenCenters[role]=path
 }
 return true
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
 const bytes=await read()
 const hash=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),v=>v.toString(16).padStart(2,'0')).join('')
 let root=await loadCar(name,bytes)
 if(token!==revision){dispose(root);return}
 root.userData.modelSHA256=hash
 let next=inspect(root)
 if(model){for(const r of rows)if(r.base!==r.o.material){releaseCoat(r);r.o.material=r.base}
 scene.remove(model);dispose(model)}
 for(const r of next)r.base=r.o.material
 historyOps=[];cabin=[0,0,0,0];api.restored=null;showHistory();$('saved').textContent=''
 model=root;scene.add(root);rows=next;source=name.split('/').pop();solo=false
 centerGuide=false;chosenCenters={}
 if(profile!=null)$('profile').value=profile
 $('query').value='';$('sourceInfo').textContent=root.userData.notice||'Vista estática. Revisa funciones, escala y materiales antes de exportar.'
 skinName=root.userData.skinName||''
 const first=[];root.traverse(o=>{for(const m of [o.material].flat())if(m?.userData?.paint)first.push(m)})
 if(first[0])$('paint').value='#'+first[0].color.getHexString()
 storageKey='studio4:'+hash+':'+skinName
 const recovered=restore()
 syncSliders()
 catalogue()
 if(!rows.some(r=>r.role==='Roof')){
  const r=findWind(rows)
  if(r&&r.role!=='Off'&&(r.role==='Glass'||r.inferred)){r.role='Roof';r.inferred=true}
 }
 list();review();if(!recovered)fitCabin();groups();fit();message('');$('hint').textContent='Toca una pieza para editarla'
 $('empty').hidden=true
 api.onload?.();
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
// Borrador que no se pierde: el archivo original se guarda en este dispositivo (IndexedDB) y los cambios por
// huella del modelo (localStorage). Al recargar Safari aparece «Continuar con …».
const IDB={
 open(){return new Promise((ok,ko)=>{const r=indexedDB.open('lacity-taller',1);r.onupgradeneeded=()=>r.result.createObjectStore('f');r.onsuccess=()=>ok(r.result);r.onerror=()=>ko(r.error)})},
 async put(v){const db=await this.open();return new Promise(ok=>{const t=db.transaction('f','readwrite');t.objectStore('f').put(v,'ultimo');t.oncomplete=ok;t.onerror=()=>ok()})},
 async get(){const db=await this.open();return new Promise(ok=>{const r=db.transaction('f').objectStore('f').get('ultimo');r.onsuccess=()=>ok(r.result);r.onerror=()=>ok(null)})}
}
async function keepFile(file){
 try{if(file.size>450*1048576)return;navigator.storage?.persist?.();await IDB.put({file,name:file.name,at:Date.now()})}catch{}
}
IDB.get().then(v=>{
 if(!v?.file||model)return
 const b=document.createElement('button');b.className='action full big';b.id='resume'
 const mins=Math.round((Date.now()-v.at)/60000)
 b.textContent='Continuar con '+v.name+' (guardado hace '+(mins<60?mins+' min':Math.round(mins/60)+' h')+')'
 b.onclick=()=>{b.remove();openFile(v.file)}
 $('pane0').prepend(b)
}).catch(()=>{})
$('in').onchange=e=>{const file=e.target.files[0];e.target.value='';if(file)openFile(file)}
async function openFile(file){
 if(!/\.json$/i.test(file.name))keepFile(file)
 $('resume')?.remove()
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
const api={openCenterGuide,remember,get cabin(){return cabin},renderer,scene,camera,orbit,render,fit,message,pane,recipe,code,
 get rows(){return rows},get model(){return model},get check(){return check},get source(){return source},get index(){return index()}}
const design=studio(api,download,dispose)
// ---- Diseño por piezas con IA por archivo (ia.js) ----
let iaIds=null,modelado=null
const iaMsg=t=>{$('iaMsg').textContent=t}
async function giveFile(file){
 if(navigator.canShare?.({files:[file]})){try{await navigator.share({files:[file],title:file.name});return 'Archivo listo. '}catch(e){if(e.name==='AbortError')return ''}}
 download(file,file.name,file.type);return 'Archivo guardado en Descargas. '
}
$('iaMake').onclick=async()=>{
 if(!model||check?.errors.length){iaMsg('Primero abre el coche y deja la revisión sin errores (paso «Revisar»).');return}
 $('iaMake').disabled=true;iaMsg('Preparando fotos y piezas…')
 try{
  const zone=$('iaZone').value,pkg=await makePackage(api,zone,source,{carbono:$('iaCarbon').checked})
  iaIds=pkg.ids;remember()
  iaMsg((await giveFile(pkg.file))+'Súbelo a ChatGPT o Claude con: «Haz lo que dice INSTRUCCIONES.md». '+pkg.count+' piezas de '+ZONE_LIST[zone].toLowerCase()+' · '+pkg.note+'.')
 }catch(e){iaMsg('No se pudo preparar: '+e.message)}
 finally{$('iaMake').disabled=false}
}
$('iaOpen').onclick=()=>$('iaFile').click()
function showAnswer(j,res,who){
 const by={};for(const o of res.ok)by[o.accion]=(by[o.accion]||0)+1
 const lines=[(who==='IA'?'Lo que hizo la IA':'Lo que hizo el generador local')+(j.nombre?' · '+[j.marca,j.nombre].filter(Boolean).join(' '):'')]
 if(j.resumen)lines.push(String(j.resumen).slice(0,400))
 lines.push(Object.entries(by).map(([k,n])=>n+' × '+k).join(' · ')||'Ningún cambio aplicado')
 const box=[];for(const l of lines){const p=document.createElement('p');p.textContent=l;box.push(p)}
 if(res.later?.length){const p=document.createElement('p');p.textContent=res.later.length+' órdenes de forma (zonas recoloreadas, tiras LED) se ven en las fotos de la nube al publicar o probar.';box.push(p)}
 if(res.rejected.length){const w=document.createElement('p');w.className='warn';w.textContent='No se aplicaron '+res.rejected.length+':\n'+res.rejected.slice(0,12).join('\n');box.push(w)}
 $('iaResult').replaceChildren(...box)
}
function useAnswer(j,who){
 if(j.coche&&j.coche!==carKey(api))iaMsg('Aviso: la respuesta es de otro archivo ('+j.coche+'). Se aplica lo que coincida.')
 const zone=ZONE_LIST[j.zona]?j.zona:'todo',ids=iaIds||Object.fromEntries(rows.map(r=>['p'+r.id,r.path]))
 let res,later=[]
 if(j.formato==='lacity-modelado-1'){
  // órdenes de modelado: lo que se puede ver aquí se aplica ya; el resto lo hace Blender en la nube
  const m=fromModelado(j,ids,wheelbase(index()))
  modelado=m.modelado;later=m.later
  if(/^#[0-9a-f]{6}$/i.test(j.pintura||'')){$('paint').value=j.pintura;paint(j.pintura,false)}
  res=applyOps(m.preview,who,{zone:'todo',ids})
 }else res=applyOps(j.operaciones,who,{zone,ids})
 res.later=later
 if(j.nombre&&$('pubName'))$('pubName').value=String(j.nombre).slice(0,40)
 if(j.marca&&$('pubBrand'))$('pubBrand').value=String(j.marca).slice(0,30)
 if(j.categoria&&$('pubCat')&&[...$('pubCat').options].some(o=>o.value===j.categoria))$('pubCat').value=j.categoria
 showAnswer(j,res,who);remember()
 return res
}
$('iaFile').onchange=async e=>{
 const f=e.target.files[0];e.target.value=''
 if(!f)return
 if(!model){iaMsg('Abre primero el coche al que corresponde la respuesta.');return}
 try{const j=await readAnswer(f);const res=useAnswer(j,'IA');iaMsg(res.ok.length+' cambios de la IA aplicados. Compáralos con «Ver original».')}
 catch(err){iaMsg('No se pudo leer la respuesta: '+err.message)}
}
$('iaLocal').onclick=()=>{
 if(!model||check?.errors.length){iaMsg('Primero abre el coche y deja la revisión sin errores.');return}
 const res=useAnswer(localDesign(api),'Local');iaMsg(res.ok.length+' cambios locales, sin IA.')
}
// ---- Estudio de interiores ----
const ops_small=r=>ops_small0(r,check)
function interiorEnter(){
 if(!model||check?.errors.length){$('inMsg').textContent='Abre el coche y deja la revisión sin errores para trabajar el interior.';return}
 const inside=rows.filter(r=>r.role!=='Off'&&isInside(r)),by={}
 for(const r of inside)(by[inGroup(r)]??=[]).push(r)
 $('inGroups').replaceChildren(...Object.entries(by).map(([g,list])=>{const b=document.createElement('button');b.textContent=g+' · '+list.length;b.onclick=()=>{inFilter=r=>list.includes(r);catalogue();inFilter=null;select(list[0]);$('inMsg').textContent=g+': elige la pieza en la lista o tócala en el coche.'};return b}))
 $('inMsg').textContent=inside.length+' piezas de interior encontradas (por función, nombre y posición).'
 catalogue()
}
function seatView(place){const a=anchors(check,index(),cabin,place);cameraAt(api,a)}
$('inDriver').onclick=()=>{if(check?.transform){cutaway=false;visibility();seatView(0)}}
$('inPassenger').onclick=()=>{if(check?.transform){cutaway=false;visibility();seatView(1)}}
$('inRear').onclick=()=>{if(check?.transform){cutaway=false;visibility();seatView(2)}}
$('inTop').onclick=()=>{cutaway=true;solo=false;visibility();fit()}
$('inRig').onclick=()=>{$('showRig').checked=true;pose();cutaway=true;visibility();fit()}
$('inWheelLogo').onclick=()=>{
 const wheel=rows.filter(r=>r.role==='Steering'),logo=rows.find(r=>r.role!=='Off'&&(r.role==='Steering'||isInside(r))&&candidates(r)&&ops_small(r))
 if(logo){runOps(()=>[{accion:'ocultar',path:logo.path,motivo:'emblema del volante'}],'Manual');$('inMsg').textContent='Emblema del volante quitado ('+logo.name+'). Deshazlo en el historial si no era.';return}
 const tex=wheel.find(r=>[r.base].flat()[0]?.map?.image)
 if(tex){select(tex);$('mapEditor').hidden=false;$('mapEditor').open=true;drawAtlas();$('inMsg').textContent='Arrastra sobre el logo en la textura del volante y pulsa «Emblema LaCity».';return}
 $('inMsg').textContent='El logo del volante es parte de la malla: tócalo en el coche y, si es una pieza pequeña, quítalo; si no, la IA puede proponer cómo taparlo.'
}
$('inAI').onclick=()=>{$('iaZone').value='interior';pane(5);$('iaMake').click()}
// Vista «como en Roblox»: quita lo que SurfaceAppearance no admite (clearcoat, transmisión, emisivos, mapas AO)
// para que el visor no prometa calidad que se pierde al importar. Cristales = Glass 0,55; luces = Neon.
let robloxView=false
function robloxLook(on){
 robloxView=on
 for(const r of rows){
  if(on){
   const m=r.o.material;if(Array.isArray(m)||r.rbx)continue
   const k=m.clone();r.rbx=m
   if(m.transmission||(m.transparent&&m.opacity<.9)){k.transmission=0;k.transparent=true;k.opacity=.45;k.color.set('#a3a2a5');k.map=null;k.roughness=.05;k.metalness=0}
   else if(m.emissive&&m.emissiveIntensity>0&&m.emissive.getHex()){r.o.material=new T.MeshBasicMaterial({color:m.emissive});k.dispose();continue}
   k.clearcoat=0;k.sheen=0;k.aoMap=null;k.emissiveMap=null;k.envMapIntensity=.8
   r.o.material=k
  }else if(r.rbx){r.o.material.dispose();r.o.material=r.rbx;delete r.rbx}
 }
 $('rbxView').textContent=on?'Volver a la vista del taller':'Ver como quedará en Roblox';render()
}
$('rbxView').onclick=()=>robloxLook(!robloxView)
$('iaCompare').onclick=()=>{compare(!before);$('iaCompare').textContent=before?'Volver a la versión LaCity':'Ver original'}
$('iaClear').onclick=()=>{const paths=historyOps.filter(o=>o.autor==='IA'||o.autor==='Local').map(o=>o.path);historyOps=historyOps.filter(o=>o.autor!=='IA'&&o.autor!=='Local');modelado=null;rebuild(paths);showHistory();remember();$('iaResult').replaceChildren();iaMsg('Diseño quitado. El original sigue intacto.')}
garage(api)
review()
if(openDesign)pane(5)
