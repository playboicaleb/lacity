// Administrador central de vehículos de LaCity: garaje (catálogo), clasificación, publicación,
// taller de pruebas (PreviewConfig) y mod kits. Nada se publica desde aquí: cada acción prepara un
// pedido que se abre como issue en GitHub; el workflow "Vehículos" lo ejecuta con Open Cloud.
import {install,direct} from './publicar.js?v=studio4'
import * as T from './lib/three.js'
import {GLTFLoader} from './lib/GLTFLoader.js'
import {deflateSync,strToU8} from './lib/fflate.module.js'
import {roles} from './adapt.js?v=frontal2'
const $=id=>document.getElementById(id),REPO='playboicaleb/lacity'
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';')
const el=(tag,props={},...kids)=>{const e=Object.assign(document.createElement(tag),props);e.append(...kids.filter(k=>k!=null));return e}
let A,data={vehicles:{},modkits:null,accessories:[]},current=null, selected=null, linkedModel=null // selección del catálogo y modelo cargado para editar
const store={get(k,d){try{return JSON.parse(localStorage.getItem(k))??d}catch{return d}},set(k,v){try{localStorage.setItem(k,JSON.stringify(v))}catch{}}}

// ---------- pedidos: issue de GitHub con PEDIDO-VEHICULO (deflate + base64) ----------
function pack(obj){const z=deflateSync(strToU8(JSON.stringify(obj)),{level:9});let b='';for(const x of z)b+=String.fromCharCode(x);return btoa(b)}
const SAY={publicar:'adapta el modelo, lo sube a Roblox, lo comprueba en un servidor y abre un PR',actualizar:'sube una versión nueva (la anterior se conserva) y abre un PR',renombrar:'cambia el nombre en el catálogo',clasificar:'cambia categoría y etiquetas',apariencia:'cambia la apariencia sin volver a subir el modelo',modkit:'guarda el mod kit de este vehículo',ocultar:'lo quita del menú sin borrar nada',restaurar:'lo vuelve a poner en el menú',revertir:'vuelve a una versión anterior',prueba:'guarda esta prueba (no llega al juego)'}
function order(p,box){
 const body=`Pedido del administrador de vehículos: ${SAY[p.action]}.\n\nPEDIDO-VEHICULO:${pack(p)}\n`
 const title=`Vehículo: ${p.action} ${p.id}`
 if(!['prueba','modkit'].includes(p.action)){
  if(box!==$('pubOut')){
   const b=el('button',{textContent:'Enviar a procesamiento · '+p.action+' '+p.id,className:'action full'})
   b.onclick=()=>direct(title,body,p)
   A.pane(2);$('pubOut').hidden=false;$('pubOut').replaceChildren(b);return
  }
  direct(title,body,p);return
 }
 let url=`https://github.com/${REPO}/issues/new?title=${encodeURIComponent(title)}&body=${encodeURIComponent(body)}`,long=url.length>7800
 if(long)url=`https://github.com/${REPO}/issues/new?title=${encodeURIComponent(title)}&body=${encodeURIComponent('(pega aquí el pedido copiado)')}`
 const ta=el('textarea',{readOnly:true,value:body,className:'code'}),copy=el('button',{textContent:'Copiar pedido'})
 copy.onclick=async()=>{try{await navigator.clipboard.writeText(body);copy.textContent='Copiado'}catch{ta.select();copy.textContent='Mantén pulsado para copiar'}}
 box.replaceChildren(...[el('p',{className:'how',innerHTML:`<b>Casi listo:</b> esto ${esc(SAY[p.action])}.<br>1. Toca «Abrir en GitHub».<br>2. Allí pulsa <b>Create</b> (abajo).<br>3. En unos minutos aparece un comentario con el resultado${['publicar','actualizar','renombrar','clasificar','apariencia','ocultar','restaurar','revertir'].includes(p.action)?' y un enlace: ábrelo y pulsa <b>Merge</b> para que llegue al juego':''}.`}),
  el('a',{href:url,className:'action full',target:'_blank',rel:'noopener',textContent:'Abrir en GitHub'}),long?el('p',{className:'warn',textContent:'El pedido es largo: cópialo y pégalo en el cuerpo del issue.'}):null,copy,ta].filter(Boolean))
 box.hidden=false
}

// ---------- clasificación por reglas (ficha ui_car.json de AC, medidas y piezas) ----------
const JDM=/toyota|nissan|honda|mazda|subaru|mitsubishi|lexus|acura|infiniti|datsun|suzuki/i
export function classify(ui,rows){
 const why=[],tags=new Set(),t=([ui?.tags||[]].flat().join(' ')+' '+(ui?.class||'')+' '+(ui?.name||'')).toLowerCase()
 const bhp=parseFloat(ui?.specs?.bhp)||0,year=+ui?.year||0
 const at=k=>rows.find(r=>r.role===k)?.box.getCenter(new T.Vector3())
 const wheels=['FL','FR','RL','RR'].filter(at).length,box=new T.Box3()
 for(const r of rows)if(r.role!=='Off')box.union(r.box)
 const s=box.getSize(new T.Vector3()),fl=at('FL'),rl=at('RL')
 let wb=fl&&rl?fl.distanceTo(rl):Math.max(s.x,s.z)*.6,k=wb>1.5&&wb<4.5?1:1/4.8 // metros o studs
 const L=Math.max(s.x,s.z)*k,H=s.y*k,doors4=rows.some(r=>/Door(RL|RR)/.test(r.role))
 if(bhp)why.push(bhp+' CV');if(year)why.push('año '+year);why.push(`${L.toFixed(1)} × ${H.toFixed(2)} m`)
 let c
 if(wheels===2&&/bicycle|bike|bmx|motorcycle|scooter/.test(t))c=/bicycle|bike|bmx/.test(t)&&!bhp?'Cycles':'Motorcycles'
 else if(/formula|open.?wheel|\bf1\b|single.?seater/.test(t))c='Open Wheel'
 else if(/\bvan\b|minibus/.test(t))c='Vans'
 else if(/\b(police|ambulance|fire truck|sheriff)\b/.test(t))c='Emergency'
 else if(/\bpick[ _-]?up\b/.test(t)){c='Off-Road';tags.add('Pickup')}
 else if(/\b(truck|lorry|semi[ -]?truck|tractor trailer)\b/.test(t)||/^semi$/i.test(ui?.class||''))c='Industrial'
 else if(/\burus\b/.test(t))c='SUVs'
 else if(/offroad|off-road|4x4|rally.?raid|crawler/.test(t))c='Off-Road'
 else if(/\bsuv\b/.test(t)||H>1.62&&L>4.2)c='SUVs'
 else if(/muscle/.test(t))c='Muscle'
 else if(year&&year<1980)c=/v8|american/.test(t)?'Muscle':'Sports Classics'
 else if(bhp>=550||/hypercar|supercar/.test(t))c='Super'
 else if(bhp>=300||/sport|coupe|gt\b|racing|track/.test(t))c='Sports'
 else if(H&&H<1.25&&L>4.1){c='Sports';why.push('bajo y largo')}
 else if(L&&L<4.05)c='Compacts'
 else c=doors4?'Sedans':'Coupes'
 if(bhp>=900||/hypercar/.test(t))tags.add('Hypercar')
 if(JDM.test((ui?.brand||'')+' '+t))tags.add('JDM')
 if(/drift/.test(t))tags.add('Drift');if(/tuned|tuner|street.?race/.test(t))tags.add('Tuner')
 if(/lowrider/.test(t))tags.add('Lowrider');if(/convertible|cabrio|roadster|spider|spyder/.test(t))tags.add('Convertible')
 if(/electric|\bev\b/.test(t))tags.add('Electric');if(year&&year<1980)tags.add('Classic')
 if(/luxury|limousine/.test(t)||bhp>=400&&['Sedans','SUVs'].includes(c))tags.add('Luxury')
 return {category:c,tags:[...tags],why:why.join(' · ')}
}

// ---------- mod kits: perfil de la categoría + etiquetas + ajustes del vehículo ----------
function kitSlots(category,tags,over={}){
 const P=data.modkits.profiles,list=P[category]||P._base
 const set=new Set(list[0]==='+'?[...P._base,...list.slice(1)]:list)
 for(const t of tags||[])for(const s of data.modkits.tagSlots[t]||[])set.add(s)
 for(const s of over.allow||[])set.add(s);for(const s of over.deny||[])set.delete(s)
 return set
}
function present(){const out=new Set();for(const r of A.rows)if(r.role!=='Off')out.add(r.role.replace(/[LR]$/,'').replace(/(Lamp|Door)(F|R)?[LR]?$/,'$1'));for(const r of A.rows)if(r.role!=='Off')out.add(r.role);return out}
// materiales de pintura: los marca el lector KN5; en un GLB, el material con más superficie de carrocería
function paintNames(){
 const n=[];A.model?.traverse(o=>{for(const m of [o.material].flat())if(m?.userData?.paint&&!n.includes(m.name))n.push(m.name)})
 if(n.length)return n
 const area={};for(const r of A.rows)if(/^(Body|Hood|Deck|Door|Bumper)/.test(r.role))for(const m of [r.o.material].flat()){if(m.transparent)continue;const s=r.box.getSize(new T.Vector3());area[m.name]=(area[m.name]||0)+s.x*s.y+s.y*s.z+s.x*s.z}
 const best=Object.entries(area).sort((a,b)=>b[1]-a[1])[0];return best?[best[0]]:[]
}
// ranuras visibles: compatibles y con algo que elegir (pieza de serie, accesorio o un ajuste)
function visible(slots){
 const S=data.modkits.slots,have=present(),out=[]
 for(const key of slots){
  const s=S[key];if(!s)continue
  if(s.needs==='paint2'?paintNames().length<2:s.needs&&!have.has(s.needs))continue
  if(s.kind==='part'&&!(s.replaces||[]).some(r=>have.has(r))&&!library(key).length)continue
  out.push(key)
 }
 return out
}
const local=[] // accesorios GLB importados en esta sesión (solo vista previa)
function library(slot){return [...data.accessories.filter(a=>a.slot===slot),...local.filter(a=>a.slot===slot)]}

// ---------- anclajes: reglas geométricas sobre la caja del coche y las piezas detectadas ----------
function frame(){
 const box=new T.Box3();for(const r of A.rows)if(r.role!=='Off'&&!/^(FL|FR|RL|RR)$/.test(r.role))box.union(r.box)
 const at=k=>A.rows.find(r=>r.role===k)?.box.getCenter(new T.Vector3())
 const f=at('FL')&&at('FR')?at('FL').lerp(at('FR'),.5):null,b=at('RL')&&at('RR')?at('RL').lerp(at('RR'),.5):null
 const s=box.getSize(new T.Vector3()),c=box.getCenter(new T.Vector3())
 const long=f&&b?Math.abs(f.x-b.x)>Math.abs(f.z-b.z)?'x':'z':s.x>s.z?'x':'z',lat=long==='x'?'z':'x'
 const back=f&&b?Math.sign(b[long]-f[long])||1:1
 return {box,s,c,long,lat,back,wheels:['FL','FR','RL','RR'].map(at).filter(Boolean)}
}
function anchorOf(slot,kit){
 const F=frame(),S=data.modkits.slots[slot],name=S?.anchor,frac=kit?.anchors?.[slot]?.p||data.modkits.anchors[name]
 if(!frac)return null
 const p=new T.Vector3()
 // pieza de serie que esta ranura sustituye: su centro manda (regla geométrica + nombre)
 const stock=A.rows.filter(r=>r.role!=='Off'&&(S.replaces||[]).includes(r.role))
 if(stock.length&&!kit?.anchors?.[slot]){const b=new T.Box3();stock.forEach(r=>b.union(r.box));b.getCenter(p);return {p,size:b.getSize(new T.Vector3()),F}}
 p[F.lat]=F.c[F.lat]+frac[0]*F.s[F.lat]/2;p.y=F.box.min.y+frac[1]*F.s.y;p[F.long]=F.c[F.long]+frac[2]*F.back*F.s[F.long]/2
 return {p,size:null,F}
}

// ---------- vista previa (PreviewConfig): nunca toca la base ni la receta ----------
let snap=null,extras=new T.Group(),cfg={},kit={}
function readyToEdit(){return !!A.model&&(!current||linkedModel===A.model)}
function snapshot(){
 if(snap||!readyToEdit())return
 snap=A.rows.map(r=>({r,m:r.o.material,mx:r.o.matrix.clone(),v:r.o.visible}))
 for(const s of snap)s.r.o.material=[s.m].flat().length>1?s.m.map(m=>m.clone()):s.m.clone()
 A.scene.add(extras)
}
function unsnap(){
 if(!snap)return
 for(const s of snap){for(const m of [s.r.o.material].flat())m.dispose();s.r.o.material=s.m;s.r.o.matrix.copy(s.mx);s.r.o.matrix.decompose(s.r.o.position,s.r.o.quaternion,s.r.o.scale);s.r.o.visible=s.v}
 snap=null;extras.clear();A.scene.remove(extras);A.render()
}
const FIN={Normal:[.35,.3],'Metálico':[.25,.7],Perla:[.18,.5],Mate:[.85,.05],Satinado:[.55,.3],Cromo:[.04,1]}
function moveWorld(o,d){const p=o.parent;if(!p){o.position.add(d);return}const a=p.worldToLocal(new T.Vector3()),b=p.worldToLocal(d.clone());o.position.add(b.sub(a))}
function apply(){
 if(!snap)return
 for(const s of snap){
  const o=s.r.o,orig=[s.m].flat(),mats=[o.material].flat()
  o.matrix.copy(s.mx);o.matrix.decompose(o.position,o.quaternion,o.scale);o.visible=s.v
  mats.forEach((m,i)=>{m.copy(orig[i]);m.userData=orig[i].userData})
 }
 extras.clear()
 const F=frame(),P=paintNames(),R=s=>s.r.role,isPaint=m=>m.userData.paint||P.includes(m.name),rad=F.wheels.length?A.rows.find(r=>r.role==='FL').box.getSize(new T.Vector3()).y/2:F.s.y*.2
 for(const s of snap){
  for(const m of [s.r.o.material].flat()){
   if(isPaint(m)&&(m.userData.paint||/^(Body|Hood|Deck|Door|Bumper|Mirror|Wing|Sill)/.test(R(s)))){const second=P.indexOf(m.name)>0&&cfg.paint2;m.color.set(second?cfg.paint2:cfg.paint1||m.color);const f=FIN[cfg.finish];if(f){m.roughness=f[0];m.metalness=f[1]}}
   if(cfg.interiorColor&&R(s)==='Interior')m.color.multiply(new T.Color(cfg.interiorColor).multiplyScalar(1.6))
   if(cfg.tint!=null&&(m.userData.glass||R(s)==='Glass'||R(s)==='Roof')&&m.transparent){m.opacity=Math.min(.97,.45+cfg.tint*.55);m.color.multiplyScalar(1-cfg.tint*.8)}
   if(cfg.xenon&&/^LampF/.test(R(s))){m.emissive=new T.Color(cfg.xenon);m.emissiveIntensity=1.6}
   if(cfg.lightColor&&/^LampR/.test(R(s))){m.emissive=new T.Color(cfg.lightColor);m.emissiveIntensity=1.6}
  }
 }
 const up=((cfg.height||0)+(cfg.lift||0))*rad
 if(up)for(const s of snap)if(!/^(FL|FR|RL|RR|Brake)$/.test(R(s)))moveWorld(s.r.o,new T.Vector3(0,up,0))
 if(cfg.camber){
  const axis=new T.Vector3();axis[F.long]=1
  for(const s of snap){const m=/^(F|R)(L|R)$/.exec(R(s));if(!m)continue
   const c=s.r.box.getCenter(new T.Vector3()),q=new T.Quaternion().setFromAxisAngle(axis,(m[2]==='L'?1:-1)*F.back*cfg.camber*Math.PI/180)
   const w=new T.Matrix4().makeTranslation(c.x,c.y,c.z).multiply(new T.Matrix4().makeRotationFromQuaternion(q)).multiply(new T.Matrix4().makeTranslation(-c.x,-c.y,-c.z))
   const o=s.r.o,pw=o.parent.matrixWorld,inv=pw.clone().invert();o.applyMatrix4(inv.multiply(w).multiply(pw))}
 }
 if(cfg.neon){
  const g=new T.PlaneGeometry(F.s[F.lat]*.8,F.s[F.long]*.85),n=new T.Mesh(g,new T.MeshBasicMaterial({color:cfg.neon,transparent:true,opacity:.75,side:T.DoubleSide}))
  n.rotation.x=-Math.PI/2;if(F.long==='x')n.rotation.z=Math.PI/2;n.position.set(F.c.x,F.box.min.y-rad*.25+up,F.c.z);extras.add(n)
 }
 // piezas: Stock, Quitar (si hay de serie) o un accesorio; las de serie que sustituye se ocultan
 for(const [slot,choice] of Object.entries(cfg.parts||{})){
  if(!choice||choice==='stock')continue
  const S=data.modkits.slots[slot],hide=kit.replaces?.[slot]||S.replaces||[]
  for(const s of snap)if(hide.includes(R(s)))s.r.o.visible=false
  if(choice==='off')continue
  const acc=library(slot).find(a=>a.key===choice),an=slot==='rims'?null:anchorOf(slot,kit);if(!acc)continue
  const t=kit.anchors?.[slot]||{},spots=slot==='rims'?F.wheels:[an?.p].filter(Boolean)
  for(const p of spots){
   let obj
   if(acc.object){obj=acc.object.clone();const b=new T.Box3().setFromObject(obj),sz=b.getSize(new T.Vector3()),fit=slot==='rims'?rad*1.5/Math.max(sz.y,1e-6):F.s[F.lat]*.82/Math.max(sz.x,sz.z,1e-6);obj.scale.multiplyScalar(fit*(t.s||1));b.setFromObject(obj);obj.position.sub(b.getCenter(new T.Vector3())).add(p);obj.position.y+=b.getSize(new T.Vector3()).y/2*(slot==='rims'?0:1)}
   else{obj=new T.Mesh(new T.BoxGeometry(1,1,1),new T.MeshBasicMaterial({color:0xc6fa83,wireframe:true}));obj.scale.set(F.s[F.lat]*.82*(t.s||1),F.s.y*.12,F.s[F.long]*.08);obj.position.copy(p)}
   if(t.r)obj.rotation.set(...t.r.map(d=>d*Math.PI/180));obj.position.y+=up
   extras.add(obj)
  }
 }
 A.render()
}

// ---------- interfaz del taller ----------
function vehicleMeta(){return current?data.vehicles[current]:{category:$('pubCat').value,tags:pubTags()}}
function buildTaller(){
 const box=$('tallerSlots');$('tallerEmpty').hidden=readyToEdit();if(!readyToEdit()||!data.modkits){box.replaceChildren();$('tallerAdv').replaceChildren();$('tallerInfo').textContent=current?'Coche elegido: '+data.vehicles[current].brand+' '+data.vehicles[current].name+'.':'';return}
 const meta=vehicleMeta(),S=data.modkits.slots,slots=visible(kitSlots(meta.category,meta.tags,kit))
 $('tallerInfo').textContent=`${current?data.vehicles[current].brand+' '+data.vehicles[current].name:'Coche sin publicar'} · ${catLabel(meta.category)} · ${slots.length} cosas que puedes cambiar.`
 const groups={}
 for(const k of slots)(groups[S[k].group]??=[]).push(k)
 const mk=([g,keys])=>el('details',{open:g==='paint'},el('summary',{textContent:data.modkits.groups[g]}),...keys.map(k=>control(k,S[k])))
 box.replaceChildren(...Object.entries(groups).filter(([g])=>g!=='performance').map(mk))
 $('tallerAdv').replaceChildren(...Object.entries(groups).filter(([g])=>g==='performance').map(mk))
}
function control(k,s){
 const row=el('div',{className:'slot'}),label=el('label',{textContent:s.label}),set=v=>{cfg[k]=v;save();apply()}
 const nolook=['tires','hydraulics','engine','turbo','transmission','brakes','armor','horn','smoke'].includes(k)
 if(s.kind==='color'){const i=el('input',{type:'color',value:cfg[k]||'#ffffff'}),x=el('button',{textContent:'Stock'});i.oninput=()=>set(i.value);x.onclick=()=>{delete cfg[k];save();apply();i.value='#ffffff'};row.append(label,el('div',{className:'line'},i,x))}
 else if(s.kind==='range'){const i=el('input',{type:'range',min:s.min,max:s.max,step:s.step,value:cfg[k]??0}),o=el('small',{textContent:cfg[k]??0});i.oninput=()=>{o.textContent=i.value;set(+i.value)};row.append(label,i,o)}
 else if(s.kind==='choice'||s.kind==='level'){const opts=s.kind==='level'?['Stock',...Array.from({length:s.levels},(_,i)=>'Nivel '+(i+1))]:s.options,i=el('select');opts.forEach(o=>i.add(new Option(o,o)));i.value=cfg[k]||opts[0];i.onchange=()=>set(i.value);row.append(label,i)}
 else{
  const i=el('select'),have=(s.replaces||[]).some(r=>present().has(r))
  i.add(new Option('Stock','stock'));if(have)i.add(new Option('Quitar la de serie','off'))
  for(const a of library(k))i.add(new Option(a.name+(a.object?'':' · se ve en el juego'),a.key))
  i.value=cfg.parts?.[k]||'stock';i.onchange=()=>{(cfg.parts??={})[k]=i.value;save();apply()}
  row.append(label,i)
 }
 if(nolook)row.append(el('small',{textContent:'Se guarda en la prueba; sin vista 3D todavía.'}))
 return row
}
function save(){store.set('prueba:'+(current||A.source),cfg)}
function kitEditor(){
 const S=data.modkits.slots,meta=vehicleMeta(),allowed=kitSlots(meta.category,meta.tags,kit),pick=$('kitSlot')
 pick.replaceChildren(...Object.keys(S).map(k=>new Option((allowed.has(k)?'✓ ':'· ')+S[k].label,k)))
 pick.value=kit._slot||'Wing';showSlot()
}
function showSlot(){
 const k=$('kitSlot').value,S=data.modkits.slots[k],meta=vehicleMeta(),allowed=kitSlots(meta.category,meta.tags,kit)
 kit._slot=k;$('kitAllow').textContent=allowed.has(k)?'Compatible · quitar':'No compatible · permitir'
 const reps=kit.replaces?.[k]||S.replaces||[]
 $('kitReplaces').replaceChildren(...[...present()].filter(r=>roles[r]&&r!=='Off').map(r=>{const b=el('button',{textContent:roles[r],className:reps.includes(r)?'on':''});b.onclick=()=>{const l=new Set(kit.replaces?.[k]||S.replaces||[]);l.has(r)?l.delete(r):l.add(r);(kit.replaces??={})[k]=[...l];showSlot();apply()};return b}))
 const an=S.kind==='part'&&k!=='rims'?anchorOf(k,kit):null
 $('kitAnchor').textContent=an?`Anclaje ${an.size?'detectado en la pieza de serie':'por reglas ('+S.anchor+')'}`:'Sin anclaje (ajuste o color)'
 extras.children.filter(o=>o.userData.marker).forEach(o=>extras.remove(o))
 if(an&&snap){const m=new T.Mesh(new T.SphereGeometry(Math.max(an.F.s.y*.04,.01)),new T.MeshBasicMaterial({color:0xff3b8d}));m.position.copy(an.p);m.userData.marker=true;extras.add(m);A.render()}
}
function nudge(axis,d){
 const k=kit._slot,S=data.modkits.slots[k];if(S.kind!=='part')return
 const a=((kit.anchors??={})[k]??={p:[...(data.modkits.anchors[S.anchor]||[0,.5,0])],r:[0,0,0],s:1})
 if(axis==='s')a.s=Math.max(.2,Math.min(4,+(a.s*(d>0?1.1:1/1.1)).toFixed(3)))
 else if(axis==='r')a.r[1]=(a.r[1]+d*15)%360
 else a.p['xyz'.indexOf(axis)]=+(a.p['xyz'.indexOf(axis)]+d*.02).toFixed(3)
 showSlot();apply()
}

// ---------- garaje ----------
const STATUS={publicado:'En el juego',oculto:'Escondido'}
const CAT={Super:'superdeportivos',Sports:'deportivos','Sports Classics':'deportivos clásicos',Muscle:'muscle americanos',Sedans:'sedanes',Coupes:'cupés',Compacts:'compactos',SUVs:'todocamino','Off-Road':'todoterreno',Vans:'furgonetas',Utility:'utilitarios',Commercial:'comerciales',Industrial:'industriales',Service:'servicio',Emergency:'emergencias',Motorcycles:'motos','Open Wheel':'monoplazas',Cycles:'bicis'}
const catLabel=c=>c+(CAT[c]?' · '+CAT[c]:'')
function garage(){
 const q=$('gQuery').value.trim().toLowerCase(),cat=$('gCat').value,st=$('gStatus').value,tag=$('gTag').value
 const list=Object.entries(data.vehicles).filter(([id,v])=>(!q||(id+' '+v.name+' '+v.brand+' '+v.category+' '+(v.tags||[]).join(' ')).toLowerCase().includes(q))&&(!cat||v.category===cat)&&(!st||v.status===st)&&(!tag||(v.tags||[]).includes(tag)))
 $('gCount').textContent=`${list.length} de ${Object.keys(data.vehicles).length} vehículos · catálogo del ${data.updated||'repo'}`
 $('gList').replaceChildren(...list.map(([id,v])=>{
  const thumb=v.thumb||v.versions?.at(-1)?.thumb,img=el('div',{className:'thumb',textContent:(v.name||id).slice(0,2)})
  if(thumb){const i=el('img',{alt:'',src:thumb,loading:'lazy'});i.onerror=()=>i.remove();img.append(i)}
  const card=el('article',{className:'card'+(v.status==='oculto'?' hidden':'')},img,
   el('div',{},el('strong',{textContent:`${v.brand} ${v.name}`}),el('small',{textContent:`${id} · ${v.category} · v${v.version} · ${v.profile}`}),
    el('div',{className:'pills'},el('span',{className:'pill '+v.status,textContent:STATUS[v.status]||v.status}),v.madeForLaCity?el('span',{className:'pill',textContent:'Hecho para LaCity'}):null,v.license==='privado'?el('span',{className:'pill warn',textContent:'Solo pruebas privadas'}):null,...(v.tags||[]).map(t=>el('span',{className:'pill',textContent:t})))))
  card.onclick=()=>detail(id);return card
 }))
}
function cataloguePreview(id){
 const box=$('garagePreview'),v=data.vehicles[id]
 box.hidden=!v
 box.replaceChildren()
 if(!v)return
 const title=v.brand+' '+v.name
 const fallback=el('p',{textContent:'Vista previa no disponible. Abre el archivo del carro para verlo en 3D.'})
 const thumb=v.thumb||v.versions?.find(x=>x.v===v.version)?.thumb||v.versions?.at(-1)?.thumb
 if(thumb){
  const image=el('img',{alt:title,src:thumb})
  image.onerror=()=>image.replaceWith(fallback)
  box.append(image)
 }else box.append(fallback)
 box.append(el('figcaption',{textContent:title}))
}
function detail(id){
 selected=id
 cataloguePreview(id)
 const v=data.vehicles[id],box=$('gDetail'),out=el('div',{hidden:true,className:'out'}),C=data.modkits
 const name=el('input',{value:v.name,ariaLabel:'Nombre'}),brand=el('input',{value:v.brand,ariaLabel:'Marca'})
 const cat=el('select');C.categories.forEach(c=>cat.add(new Option(catLabel(c),c)));cat.value=v.category
 const tags=new Set(v.tags||[]),chips=el('div',{className:'chips'})
 const draw=()=>chips.replaceChildren(...C.tags.map(t=>{const b=el('button',{textContent:t,className:tags.has(t)?'on':''});b.onclick=()=>{tags.has(t)?tags.delete(t):tags.add(t);draw()};return b}))
 draw()
 const paint=el('input',{type:'color',value:v.appearance?.paint||'#b01218'}),fin=el('select');C.slots.finish.options.forEach(o=>fin.add(new Option(o,o)));fin.value=v.appearance?.finish||'Normal'
 const ver=el('select');(v.versions||[]).forEach(x=>ver.add(new Option(`v${x.v} · ${x.date||''} · Model ${x.asset}`,x.v)));ver.value=v.version
 const act=(label,fn,cls='')=>{const b=el('button',{textContent:label,className:cls});b.onclick=()=>{const p={id,...fn()},bad=p.name&&realName(p.name+' '+p.brand);bad?order0(out,`«${bad}» es una marca o modelo real. Usa uno inventado.`):order(p,out)};return b}
 const sec=(title,open,...kids)=>el('details',{open},el('summary',{textContent:title}),...kids)
 const create=el('button',{textContent:'Crear versión LaCity con IA',className:'action full big'})
 create.onclick=()=>{
  if(linkedModel===A.model&&A.model&&current===id){A.pane(5);return}
  current=null;linkedModel=null
  A.pane(0);A.message('Selecciona el ZIP o modelo original de '+v.brand+' '+v.name+'. La miniatura del catálogo no contiene las piezas 3D.')
  const input=$('in')
  A.designAfterOpen=true
  input.oncancel=()=>{A.designAfterOpen=false;current=null}
  input.click()
 }
 const tryIt=el('button',{textContent:'Probarle piezas y colores',className:'action full big'})
 tryIt.onclick=()=>{if(current!==id)linkedModel=null;current=id;kit=structuredClone(C.vehicles[id]||{});$('pubId').value=id;fillPublish();A.pane(3)}
 box.replaceChildren(el('h2',{textContent:`${v.brand} ${v.name}`}),el('small',{textContent:`${STATUS[v.status]} · ${catLabel(v.category)} · versión ${v.version}${v.madeForLaCity?' · Hecho para LaCity':''}`}),create,tryIt,
  sec('Cambiar nombre',false,el('div',{className:'line'},name,brand),act('Guardar nombre',()=>({action:'renombrar',name:name.value,brand:brand.value}))),
  sec('Cambiar tipo de coche y etiquetas',false,cat,chips,act('Guardar tipo',()=>({action:'clasificar',category:cat.value,tags:[...tags]}))),
  sec('Cambiar color del coche en el juego',false,el('div',{className:'line'},paint,fin),act('Guardar color',()=>({action:'apariencia',appearance:{paint:paint.value,finish:fin.value}}))),
  sec(v.status==='oculto'?'Volver a mostrarlo en el juego':'Esconderlo del juego',false,el('p',{textContent:v.status==='oculto'?'Vuelve a salir en el menú de coches.':'Deja de salir en el menú, pero no se borra nada.'}),v.status==='oculto'?act('Mostrar en el juego',()=>({action:'restaurar'}),'action'):act('Esconder',()=>({action:'ocultar'}))),
  sec('Volver a una versión anterior',false,ver,act('Usar esta versión',()=>({action:'revertir',version:+ver.value}))),
  sec('Subir una versión nueva del modelo',false,el('p',{textContent:`Abre su ZIP en «1 · Abrir», revisa en «2 · Revisar» y en «3 · Publicar» pon el código ${id} (en «Código interno»).`})),
  (v.events||[]).length?sec('Historial',false,...v.events.slice().reverse().map(e=>el('p',{textContent:`${e.date} · ${e.action} · ${e.detail||''}`}))):null,
  el('small',{textContent:`Código ${id} · Model ${v.asset} · chasis ${v.profile}`}),out)
 box.hidden=false;box.scrollIntoView({behavior:'smooth',block:'start'})
}

// ---------- publicar (solo la base aprobada: receta + clasificación; nunca la prueba) ----------
function pubTags(){return [...document.querySelectorAll('#pubTags .on')].map(b=>b.textContent)}
let suggestion=null,draft=null
function fillPublish(){
 if(!data.modkits)return
 const id=$('pubId').value.trim(),v=data.vehicles[id]
 if(!v&&!$('pubName').value.trim())$('pubName').value='Costa '+id.slice(1)
 $('pubMode').textContent=v?`Vas a subir la versión ${(v.version||0)+1} de «${v.brand} ${v.name}» (la ${v.version} se guarda).`:'Coche nuevo.'
 if(v){$('pubName').value=v.name;$('pubBrand').value=v.brand;$('pubCat').value=v.category;setTags(v.tags||[]);$('pubProfile').textContent=v.profile}
 $('pubGo').textContent=v?'Preparar actualización de «'+v.name+'»':'Enviar coche a revisión';if($('pubIdShow'))$('pubIdShow').textContent=id
}
function setTags(list){$('pubTags').replaceChildren(...data.modkits.tags.map(t=>{const b=el('button',{textContent:t,className:list.includes(t)?'on':''});b.onclick=()=>{b.classList.toggle('on')};return b}))}
function suggest(){
 if(!A.model||!data.modkits)return
 suggestion=classify(A.model.userData.ui||{name:A.source.replace(/[_-]/g,' ')},A.rows)
 $('pubSuggest').textContent=`Te sugiero: ${catLabel(suggestion.category)}${suggestion.tags.length?' · '+suggestion.tags.join(', '):''} (${suggestion.why}). Puedes cambiarlo.`
 if(!data.vehicles[$('pubId').value.trim()]){$('pubCat').value=suggestion.category;setTags(suggestion.tags)}
 const ui=A.model.userData.ui;if(ui&&!$('pubName').value)$('pubName').placeholder='Nombre inventado (no '+(ui.name||'el real')+')'
}
// marcas y modelos reales: se avisa aquí, antes de ir a GitHub (el workflow también lo comprueba)
const REAL='lamborghini ferrari porsche bmw mercedes audi toyota nissan honda ford chevrolet chevy dodge bugatti mclaren koenigsegg pagani aston bentley rolls jaguar mazda subaru mitsubishi lexus tesla jeep hyundai kia volkswagen maserati alfa lotus cadillac lincoln chrysler pontiac buick gmc ducati yamaha kawasaki suzuki harley gallardo aventador huracan chiron skyline supra mustang camaro corvette'.split(' ')
const realName=t=>REAL.find(b=>new RegExp('\\b'+b+'\\b','i').test(t))
function nextId(){let n=1;while(data.vehicles['V'+String(n).padStart(3,'0')])n++;return 'V'+String(n).padStart(3,'0')}
const supplied=new URLSearchParams(location.hash.slice(1))
let sourceRef=null
function manualSource(){
 sourceRef=null
 $('sourceLabel').hidden=false;$('changeSource').hidden=true
 $('sourceHelp').textContent='Comparte en Drive el ZIP original que contiene '+(A.source||'el modelo')+'. La nube reconstruye tu diseño con ese archivo. No tienes que subir el resultado de la IA.'
}
async function reuseSource(){
 manualSource()
 if(!A.model||!globalThis.crypto?.subtle)return
 const model=A.model,r=A.recipe(),input=JSON.stringify([r.source,Object.keys(r.parts).sort()])
 const hash=await crypto.subtle.digest('SHA-256',new TextEncoder().encode(input))
 const key=[...new Uint8Array(hash)].map(x=>x.toString(16).padStart(2,'0')).join('').slice(0,16)
 if(model!==A.model||$('pubSource').value.trim())return
 const match=Object.entries(data.vehicles).find(([,v])=>v.sourceKey===key)
 if(!match){
  const drive=supplied.get('drive')
  if(supplied.get('modelo')===key&&/^[a-zA-Z0-9_-]{15,100}$/.test(drive||'')){
   $('pubSource').value='https://drive.google.com/file/d/'+drive+'/view'
   $('sourceHelp').textContent='ZIP original precargado desde tu enlace. Al publicar, el pedido de GitHub incluirá ese enlace. Verifica la fuente.'
  }
  return
 }
 const [id,v]=match
 sourceRef={id,version:v.version}
 $('sourceHelp').textContent='Se usará el archivo original de '+v.brand+' '+v.name+' ('+id+'). La nube aplicará el diseño que elegiste.'
 $('sourceLabel').hidden=true;$('changeSource').hidden=false
}
function publish(){
 const out=$('pubOut'),id=$('pubId').value.trim(),v=data.vehicles[id],check=A.check
 if(!A.model)return order0(out,'Abre primero el modelo y revisa sus piezas.')
 if(check?.errors?.length)return order0(out,'Corrige el montaje antes de publicar: '+check.errors[0])
 if(!$('pubName').value.trim())return order0(out,'Ponle un nombre al coche.')
 const bad=realName($('pubName').value+' '+$('pubBrand').value);if(bad)return order0(out,`«${bad}» es una marca o modelo real. Usa un nombre y una marca inventados.`)
 if(!sourceRef&&!$('pubSource').value.trim()){
  $('pubSource').focus()
  return order0(out,'Falta el enlace de Drive del ZIP original que contiene '+A.source+'. La versión LaCity se construye al publicar.')
 }
 const dup=Object.entries(data.vehicles).find(([o,x])=>o!==id&&x.name.toLowerCase()===$('pubName').value.trim().toLowerCase()&&x.brand.toLowerCase()===$('pubBrand').value.trim().toLowerCase())
 if(dup)return order0(out,`Ya existe «${dup[1].brand} ${dup[1].name}» (${dup[0]}). Usa ese id para actualizarlo o cambia el nombre.`)
 if(draft&&v)return order0(out,'Elige un código libre para conservar el original.')
 if(v&&v.profile!==A.code())return order0(out,'El perfil del catálogo es '+v.profile+'. Selecciónalo en Abrir y vuelve a comprobar la cabina.')
 if(!$('reviewFactory').checked)return order0(out,'Confirma la revisión de marcas, cabina y permisos antes de enviar.')
 const receta=A.recipe()
 Object.assign(receta,A.draftRecipe())
 if(v?.madeForLaCity||$('pubAI').checked)receta.madeForLaCity=true
 order({action:v?'actualizar':'publicar',id,name:$('pubName').value.trim(),brand:$('pubBrand').value.trim()||'Taller',category:$('pubCat').value,tags:pubTags(),profile:v?.profile||A.code(),
  sourceRef,source:$('pubSource').value.trim(),license:$('pubLic').value,marca:$('pubMarca').value.trim()||null,receta,appearance:{paint:receta.paint}},out)
}
function order0(box,text){box.replaceChildren(el('p',{className:'warn',textContent:text}));box.hidden=false}

// ---------- arranque ----------
export async function init(api){
 A=api;install()
 try{const r=await fetch('catalogo.json',{cache:'no-store'});if(r.ok)data=await r.json()}catch{}
 if(!data.modkits){$('gCount').textContent='No se pudo leer el catálogo (catalogo.json).';return}
 const C=data.modkits
 for(const [sel,list] of [['gCat',C.categories],['gTag',C.tags],['pubCat',C.categories]])for(const x of list)$(sel).add(new Option(sel==='gTag'?x:catLabel(x),x))
 for(const id of ['gQuery','gCat','gStatus','gTag'])$(id).oninput=garage
 setTags([]);$('pubId').value=nextId();for(const id of ['pubName','pubBrand','pubCat','pubSource','pubLic','pubMarca','pubId'])$(id).addEventListener('input',()=>{$('pubOut').hidden=true;$('pubOut').replaceChildren()});$('pubTags').addEventListener('click',()=>{$('pubOut').hidden=true});$('gAdd').onclick=()=>{current=null;$('pubId').value=nextId();A.pane(0);$('in').click()};$('pubId').oninput=fillPublish;$('pubGo').onclick=publish
 $('pubCat').onchange=()=>{if(A.pane&&snap)buildTaller()}
 $('tBase').onclick=()=>{cfg={};save();apply();buildTaller()}
 $('tSave').onclick=()=>{const n=$('tName').value.trim()||'prueba';if(!current||!readyToEdit())return order0($('tOut'),'Para guardarla en GitHub, abre antes el vehículo desde el Garaje («Usar en el taller»).');order({action:'prueba',id:current,preset:n.replace(/[^\w-]/g,'-'),preview:{...cfg,kit:undefined}},$('tOut'))}
 $('kitSlot').onchange=showSlot
 $('kitAllow').onclick=()=>{const k=kit._slot,meta=vehicleMeta(),on=kitSlots(meta.category,meta.tags,kit).has(k);kit.allow=(kit.allow||[]).filter(x=>x!==k);kit.deny=(kit.deny||[]).filter(x=>x!==k);(on?kit.deny:kit.allow).push(k);kitEditor();buildTaller()}
 for(const b of document.querySelectorAll('[data-n]'))b.onclick=()=>nudge(b.dataset.n,+b.dataset.d)
 $('kitSave').onclick=()=>{if(!current)return order0($('kitOut'),'Abre antes el vehículo desde el Garaje («Usar en el taller»).');const {_slot,...k}=kit;order({action:'modkit',id:current,modkit:k},$('kitOut'))}
 $('accIn').onchange=async e=>{
  const f=e.target.files[0];e.target.value='';if(!f)return
  try{const g=await new GLTFLoader().parseAsync(await f.arrayBuffer(),'');const key='local'+(local.length+1);local.push({key,name:f.name.replace(/\.glb$/i,''),slot:$('accSlot').value,object:g.scene});A.message(`«${f.name}» añadido a la biblioteca en esta sesión (${data.modkits.slots[$('accSlot').value].label}).`);buildTaller()}
  catch(err){A.message('No se pudo leer el GLB: '+err.message)}
 }
 for(const [k,s] of Object.entries(C.slots))if(s.kind==='part')$('accSlot').add(new Option(s.label,k))
 $('changeSource').onclick=()=>{manualSource();$('pubOut').hidden=true;$('pubSource').focus()}
 api.getDraft=()=>draft
 api.draftRecipe=()=>draft?{design:'lacity-forma-v1',forma:draft.v,nose:draft.nose,details:draft.details,madeForLaCity:true}:{}
 api.newDesign=p=>{
  draft=p;api.remember()
  $('pubId').value=nextId();$('pubName').value=p.name;$('pubBrand').value=p.make
  $('pubAI').checked=true;$('pubAI').disabled=true
  $('chosenDesign').hidden=false;$('designTitle').textContent='Hecho para LaCity · '+p.name+' · '+p.provider
  $('pubOut').hidden=true;A.pane(2);A.message('Nueva versión. El original se conserva.')
 }
 $('cancelDesign').onclick=()=>{
  A.previewDesign(null);A.message('');draft=null;api.remember();$('chosenDesign').hidden=true;$('pubAI').checked=false;$('pubAI').disabled=false
  $('pubName').value='';$('pubBrand').value='Taller';$('pubId').value=current||nextId();$('pubOut').hidden=true;fillPublish()
 }
 api.onload=()=>{unsnap();draft=null;$('chosenDesign').hidden=true;$('pubAI').disabled=false;
 $('pubName').value='';$('pubBrand').value='Taller';$('pubId').value=current||nextId();$('pubOut').hidden=true;$('pubSource').value='';reuseSource()
 $('pubAI').checked=false;linkedModel=current?A.model:null;cfg=store.get('prueba:'+(current||A.source),{});suggest();fillPublish();if(!$('pubId').value)$('pubId').value=nextId();A.pane(A.designAfterOpen?5:current?3:1);A.designAfterOpen=false;A.message('');if(api.restored){api.newDesign(api.restored);api.restored=null}}
 api.onpane=i=>{
  cataloguePreview(i===4?selected:i===3&&!readyToEdit()?current:null)
  if(i===3){
   snapshot();buildTaller()
   if(readyToEdit()){kitEditor();apply()}
   $('tSave').disabled=!readyToEdit()
  }else unsnap()
  if(i===2){$('reviewFactory').checked=false;suggest();fillPublish();if(draft)A.previewDesign(draft)}
 }
 if(api.model&&api.restored)api.onload()
 garage()
 const focus=new URLSearchParams(location.search).get('coche')
 if(focus&&Object.hasOwn(data.vehicles,focus)){A.pane(4);detail(focus);return}
 if(window.NOSAMPLE||document.body.dataset.nosample)A.pane(4)
}
