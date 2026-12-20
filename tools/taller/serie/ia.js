// Diseño con IA por archivo: el taller prepara un ZIP (vistas, piezas, texturas e instrucciones), Caleb se lo
// da a ChatGPT o Claude y el chat devuelve «respuesta-lacity.json». El taller lo valida y lo aplica pieza a pieza.
// La IA decide; ops.js ejecuta. Nada de esto gasta tokens salvo lo que haga el chat.
import * as T from './lib/three.js'
import {GLTFExporter} from './lib/GLTFExporter.js'
import {zipSync,unzipSync,strToU8,strFromU8} from './lib/fflate.module.js'
import {zoneOf,small,PRESETS,PATTERNS,ACTIONS} from './ops.js'
import {candidates} from './components.js'
import {anchors} from './cabin.js'
import {roles,wheelbase} from './adapt.js?v=studio147'

const $=id=>document.getElementById(id)
const r2=x=>Math.round(x*100)/100
const BRAND=/bugatti|lamborghini|ferrari|porsche|mercedes|bmw|audi|chevrolet|corvette|ford|toyota|nissan|honda|mclaren|bentley|rolls|aston|jaguar|maserati|dodge|tesla|chiron|urus|logo|badge|emblem|insign|brand|crest|monogram|script/i
const EMBLEM=/logo|loh\b|lgo|badge|emblem|insign|crest|monogram|lettering|script|marque/i
export const ZONE_LIST={todo:'Todo el coche',frente:'Frente',trasera:'Parte trasera',lateral:'Laterales',interior:'Interior',ruedas:'Ruedas y frenos',techo:'Techo'}
const drawable=i=>i&&(i instanceof ImageBitmap||i instanceof HTMLImageElement||i instanceof HTMLCanvasElement||(self.OffscreenCanvas&&i instanceof OffscreenCanvas))

export function carKey(api){return (api.model?.userData.modelSHA256||api.source||'coche').slice(0,12)}

// Inventario compacto: solo lo que el chat necesita para decidir (nunca vértices ni archivos 3D)
export function inventory(api,zone='todo'){
 const {rows,check}=api,inv=check.transform,ids={},textures=new Map(),piezas=[]
 for(const r of rows){
  if(r.role==='Off')continue
  const z=zoneOf(r,check)
  if(zone!=='todo'&&z!==zone)continue
  const id='p'+r.id,m=[r.base].flat()[0],box=r.box.clone().applyMatrix4(inv),c=box.getCenter(new T.Vector3()),s=box.getSize(new T.Vector3())
  ids[id]=r.path
  let tex=null
  if(m?.map?.image&&drawable(m.map.image)&&[r.base].flat().length===1){
   if(!textures.has(m.map.image))textures.set(m.map.image,{id:'t'+textures.size,w:m.map.image.width,h:m.map.image.height,piezas:[],image:m.map.image})
   const t=textures.get(m.map.image);t.piezas.push(id);tex=t.id
  }
  const words=[r.name,r.path,m?.name,m?.map?.name].join(' ')
  piezas.push({id,nombre:r.name.slice(0,60),funcion:roles[r.role]||r.role,zona:z,material:(m?.name||'').slice(0,60),
   color:m?.color?'#'+m.color.getHexString():null,metal:r2(m?.metalness||0),rugosidad:r2(m?.roughness||0),
   pintura:!!m?.userData?.paint,transparente:!!(m?.transparent&&m.opacity<.98)||!!m?.transmission,textura:tex,
   centro:c.toArray().map(r2),tamano:s.toArray().map(r2),triangulos:r.tri,pequena:small(r,check),posible_marca:EMBLEM.test(words)||BRAND.test([m?.name,m?.map?.name].join(' '))})
 }
 return {ids,piezas,textures:[...textures.values()]}
}

// ------------------------------------------------------------------ vistas renderizadas
function frameCam(api,cam,pos,target,up){
 up??=[0,1,0]
 const inv=api.check.transform.clone().invert()
 cam.position.fromArray(pos).applyMatrix4(inv)
 const t=new T.Vector3().fromArray(target).applyMatrix4(inv)
 const u=new T.Vector3().fromArray(up).transformDirection(inv)
 cam.up.copy(u);cam.lookAt(t);cam.updateProjectionMatrix()
}
async function shoot(api,list){
 const {renderer,scene,check}=api,old=renderer.getSize(new T.Vector2()),ratio=renderer.getPixelRatio(),out=[]
 const W=1024,H=640,cam=new T.PerspectiveCamera(30,W/H,.05,2000),size=check.size,L=Math.max(size.z,size.x)
 const keep=new Map(api.rows.map(r=>[r,r.o.visible])),bg=scene.background,rig=scene.getObjectByName('maniqui')
 if(rig)rig.visible=false
 try{
  renderer.setPixelRatio(1);renderer.setSize(W,H,false);scene.background=new T.Color('#d9dedb')
  for(const v of list){
   for(const r of api.rows)r.o.visible=keep.get(r)&&(!v.only||v.only(r))
   cam.fov=v.fov||30
   frameCam(api,cam,v.pos.map(x=>x*(v.abs?1:L)),v.target||[0,size.y*.25,0],v.up)
   renderer.render(scene,cam)
   const c=document.createElement('canvas');c.width=W;c.height=H
   const ctx=c.getContext('2d');ctx.drawImage(renderer.domElement,0,0)
   if(v.labels)label(ctx,cam,v.labels,W,H)
   ctx.fillStyle='#101414cc';ctx.fillRect(0,0,W,34);ctx.font='600 20px system-ui';ctx.fillStyle='#d6ff8f';ctx.fillText(v.title,12,24)
   out.push([v.file,await new Promise(r=>c.toBlob(b=>r(b),'image/jpeg',.86))])
  }
 }finally{
  for(const [r,vis] of keep)r.o.visible=vis
  if(rig)rig.visible=true
  scene.background=bg;renderer.setPixelRatio(ratio);renderer.setSize(old.x,old.y,false);api.render()
 }
 return out
}
function label(ctx,cam,items,W,H){
 ctx.font='bold 15px system-ui';ctx.textAlign='center'
 const used=[]
 for(const [id,r] of items){
  const p=r.box.getCenter(new T.Vector3()).project(cam)
  if(p.z>1||Math.abs(p.x)>1||Math.abs(p.y)>1)continue
  let x=(p.x+1)/2*W,y=(1-p.y)/2*H
  while(used.some(([a,b])=>Math.abs(a-x)<34&&Math.abs(b-y)<18))y+=18
  used.push([x,y])
  ctx.fillStyle='#111c';ctx.fillRect(x-18,y-12,36,18);ctx.fillStyle='#ffe066';ctx.fillText(id,x,y+2)
 }
 ctx.textAlign='left'
}
function viewList(api,zone,inv){
 const s=api.check.size,h=s.y,ids=new Set(inv.piezas.map(p=>p.id))
 const pick=fn=>api.rows.filter(r=>ids.has('p'+r.id)&&fn(r)).map(r=>['p'+r.id,r])
 const ext=r=>!/^(Interior|Steering)$/.test(r.role)
 const inside=r=>/^(Interior|Steering)$/.test(r.role)
 const views=[]
 if(zone==='todo'||zone==='frente')views.push({file:'vistas/frente.jpg',title:'Frente',pos:[0,.12,-1.45]},{file:'vistas/frente-piezas.jpg',title:'Frente · números de pieza',pos:[0,.12,-1.45],labels:pick(r=>ext(r)&&zoneOf(r,api.check)==='frente')})
 if(zone==='todo'||zone==='trasera')views.push({file:'vistas/trasera.jpg',title:'Parte trasera',pos:[0,.14,1.45]},{file:'vistas/trasera-piezas.jpg',title:'Trasera · números de pieza',pos:[0,.14,1.45],labels:pick(r=>ext(r)&&zoneOf(r,api.check)==='trasera')})
 if(zone==='todo'||zone==='lateral'||zone==='ruedas')views.push({file:'vistas/lateral.jpg',title:'Perfil izquierdo',pos:[-1.6,.08,0],labels:zone==='todo'?null:pick(ext)})
 if(zone==='todo')views.push({file:'vistas/tres-cuartos.jpg',title:'Tres cuartos delantero',pos:[-1.05,.42,-1.05]},{file:'vistas/tres-cuartos-trasero.jpg',title:'Tres cuartos trasero',pos:[1.05,.38,1.05]},{file:'vistas/arriba.jpg',title:'Desde arriba',pos:[0,1.7,.01],up:[0,0,-1]})
 if(zone==='todo'||zone==='techo')views.push({file:'vistas/techo.jpg',title:'Techo',pos:[-.7,1.2,.3]})
 if(zone==='todo'||zone==='interior'){
  let eye=[0,h*.55,0]
  try{const p=anchors(api.check,api.index,api.cabin||[0,0,0,0]);eye=p.eye.clone().add(p.seat).toArray()}catch{}
  views.push({file:'vistas/cabina-conductor.jpg',title:'Cabina desde el conductor',abs:true,fov:68,pos:eye,target:[eye[0]*.3,eye[1]-.25,eye[2]-6]},
   {file:'vistas/interior-piezas.jpg',title:'Interior sin carrocería · números de pieza',pos:[.55,1.05,.35],only:inside,labels:pick(inside)})
 }
 if(zone==='ruedas')views.push({file:'vistas/rueda.jpg',title:'Rueda delantera',pos:[-1,.1,-.45],labels:pick(r=>zoneOf(r,api.check)==='ruedas')})
 return views
}

// ------------------------------------------------------------------ instrucciones para el chat
function instructions(api,key,zone,inv,name,opts={}){
 const presets=Object.keys(PRESETS).join(', ')
 return `# Encargo de diseño · LaCity (${ZONE_LIST[zone]})

Eres el diseñador e ingeniero de vehículos de LaCity (sirve igual para ChatGPT, Claude o el agente del proyecto), un juego de Roblox con ciudad ficticia. Tienes el coche
«${name}» (clave ${key}). Debes convertirlo en un vehículo PROPIO de LaCity: conservar ~90 % de su esencia,
proporciones y arquetipo, pero con identidad ficticia, como hacen los coches inventados de GTA V (sin copiar ninguno).

## Qué hay en este archivo
- \`vistas/*.jpg\`: fotos reales del modelo tal como está ahora en el taller. Las que dicen «números de pieza»
  llevan encima el id de cada pieza (p12, p40…).
- \`piezas.json\`: inventario. Cada pieza: id, nombre, función, zona, material, color, metal, rugosidad,
  textura (t3…), centro y tamaño en studs (X derecha, Y arriba, Z hacia atrás; frente = Z negativa),
  triángulos, si es pequeña y si podría llevar una marca.
- \`modelo.glb\`: el modelo 3D completo. Cada malla se llama \`pNN__nombre\` (mismo id que piezas.json). Puedes
  analizarlo con Python (trimesh) para entender formas y uniones; no lo devuelvas, solo el JSON.
- \`texturas/t*.jpg\`: texturas que pueden tener logos impresos (carrocería pintada, alerón, volante, tablero, llantas, frenos, insignias).
${zone==='todo'?'':`\nSolo trabaja en la zona «${ZONE_LIST[zone]}». No toques nada fuera de ella.\n`}
## Qué tienes que hacer
1. Mira todas las vistas y entiende el diseño (frente, faros, pilotos, rejillas, defensas, capó, interior).
2. Busca TODA marca real: emblemas, letras (también las MODELADAS en la carrocería, p. ej. en el alerón),
   logos del volante, tablero, reposacabezas, pantallas, llantas, pinzas, motor y logos impresos en texturas.
   Revisa también el CUADRO DE INSTRUMENTOS (detrás del volante) y la TRASERA (escudo pequeño entre los pilotos):
   ahí se escapan muchos. Una pieza pequeña con forma de letras o escudo NO se pinta: se QUITA (el relieve
   seguiría dibujando la marca). El taller tapa solo el hueco si queda uno y deja ese sitio para el logo de LaCity.
   Un solo logo real que quede invalida el coche entero.
3. Dale identidad propia manteniendo ~90 % de la esencia: colores y bitono, firma de luces, molduras,
   llantas, pinzas, interior coherente con el exterior. Estilo LIMPIO tipo Jailbreak/GTA: pintura lisa y
   brillante, sin parches. Si un cambio puede empeorar una pieza buena, no lo hagas.
4. Pon un nombre y marca ficticios (que no se parezcan a marcas reales) y la categoría.

## Fibra de carbono
${opts.carbono?'**El dueño PIDE fibra de carbono**: úsala en 1–3 zonas que la luzcan (capó, techo, alerón, espejos, difusor). Pon "carbono": true.':'**Prohibida.** No uses el acabado «carbono». Pon "carbono": false. Las piezas que hoy son de carbono pásalas a "tono": "secundario" con acabado "brillo".'}

## Lo que devuelves
Crea y entrégame para descargar un archivo llamado **respuesta-lacity.json** (no lo escribas en el chat).
Blender lo ejecutará en la nube sobre el modelo original; cada orden pasa una revisión automática y si no queda
perfecta se descarta (el coche conserva su pieza original). Formato exacto:

\`\`\`json
{
 "formato": "lacity-modelado-1",
 "coche": "${key}",
 "marca": "Marca ficticia",
 "nombre": "Modelo",
 "categoria": "Super | Sports | Sports Classics | Muscle | Sedans | Coupes | Compacts | SUVs | Off-Road | Vans ...",
 "pintura": "#1d58c4",
 "tono2": "#13214f",
 "carbono": ${opts.carbono?'true':'false'},
 "resumen": "2-3 frases sencillas: identidad y qué cambiaste",
 "ordenes": [
  {"orden": "pintar", "piezas": ["p11", "p24"], "tono": "principal", "acabado": "metalizado", "motivo": "carrocería lisa sin logos impresos"},
  {"orden": "pintar", "piezas": ["p49", "p48"], "tono": "secundario", "acabado": "brillo", "motivo": "bitono en la línea lateral"},
  {"orden": "recolorear_zona", "pieza": "p24", "caja": [-6, 2.9, 7.2, 6, 6, 12], "tono": "secundario", "acabado": "brillo", "motivo": "letras modeladas en el alerón"},
  {"orden": "quitar", "piezas": ["p129"], "motivo": "insignia del frente"},
  {"orden": "tira_led", "caja": [-4.2, 1.38, -12, -2.4, 1.45, -8], "color": "#eaf3ff", "motivo": "firma LED sobre el faro izquierdo"},
  {"orden": "luz", "piezas": ["p55"], "color": "#ff2a1e", "motivo": "pilotos"},
  {"orden": "deformar", "zona": "morro_bajo", "cantidad": 4, "motivo": "frente más bajo y agresivo"},
  {"orden": "deformar", "zona": "aletas_delanteras", "cantidad": 4, "motivo": "aletas más anchas"},
  {"orden": "deformar", "zona": "aletas_traseras", "cantidad": 5, "motivo": "caderas más anchas"},
  {"orden": "deformar", "zona": "difusor", "cantidad": 4, "motivo": "difusor más largo"},
  {"orden": "deformar", "zona": "aleron", "cantidad": 4, "motivo": "alerón más grande"}
 ]
}
\`\`\`

## Órdenes (solo estas)
- \`pintar\`: piezas + tono ("principal" = color del coche, "secundario" = tono2, o "#rrggbb") + acabado
  (${'brillo, metalizado, mate, satinado, cromo, cromo_oscuro, metal, plastico, plastico_brillo, goma, cuero, alcantara'}${opts.carbono?', carbono':''}).
  Deja la pieza LISA: borra cualquier logo impreso en su textura. Úsalo también para volante, llantas y tablero con logos.
- \`recolorear_zona\`: pieza + caja [x0, y0, z0, x1, y1, z1] en studs (mismos ejes que piezas.json) → solo las caras
  dentro de la caja cambian de tono. Para letras o logos MODELADOS dentro de una pieza grande y para bitonos
  (capó, techo). Nunca borra caras.
- \`quitar\`: solo piezas PEQUEÑAS que sean un emblema o letras sueltas.
- \`tira_led\`: caja fina (alto ≤ 0,3 studs) delante (Z negativa) o detrás (Z positiva) → tira de luz que sigue la
  superficie. Si la superficie tiene bordes se recorta o se descarta sola.
- \`luz\`: piezas que deben brillar (reflectores, tiras ya existentes), con su color.
- \`deformar\`: zona + cantidad en cm (1–10) → cambia la FORMA de esa zona de manera suave. La nube ya ha
  medido las zonas en este coche; tú solo eliges zona y cantidad. Zonas:
  morro_bajo (baja y adelanta el parachoques delantero), labio_delantero (alarga el labio inferior),
  capo (sube el centro del capó), aletas_delanteras y aletas_traseras (ensanchan las aletas; las ruedas se
  mueven con ellas), faldones (bajan los faldones laterales), difusor (alarga y baja la trasera inferior),
  aleron (agranda y levanta el alerón o el borde del techo).

## Cambios de forma: OBLIGATORIOS y sutiles, como GTA
GTA cambia poco pero se nota: el coche se reconoce al instante y aun así es otro. Haz SIEMPRE al menos:
- 1 cambio en el frente (morro_bajo o labio_delantero, 3–6 cm),
- 1 en los laterales (aletas_delanteras, aletas_traseras o faldones, 3–6 cm),
- 1 en la trasera (difusor o aleron, 3–6 cm).
Un deportivo o un SUV agresivo admite 5–7 cm en aletas; un sedán o un clásico, 2–3 cm. No pases de 8 cm salvo
que el resumen explique por qué. Si te falta alguno, la nube pone uno por defecto.

## Comprobación antes de entregar
- ¿Quitaste o alisaste TODOS los logos y letras, también los del volante y las llantas?
- ¿Hay al menos un cambio de forma en el frente, en los laterales y en la trasera?
- ¿La pintura es lisa${opts.carbono?'':' y no hay ningún acabado «carbono»'}?
- ¿Cada id existe en piezas.json?

Reglas: ids solo de piezas.json; nada de piezas nuevas pegadas; la forma solo se cambia con \`deformar\`;
máximo 150 órdenes; explica cada una en «motivo». Si no estás seguro de dónde está un logo, dilo en el resumen.
`
}

// lacity-modelado-1 → órdenes para la nube (ids → rutas) + vista previa inmediata con las operaciones del visor
const FIN2PRESET={brillo:'lacado',metalizado:'lacado',mate:'plastico',satinado:'satinado',cromo:'cromo',cromo_oscuro:'cromo_oscuro',
 metal:'metal',plastico:'plastico',plastico_brillo:'plastico_brillo',goma:'goma',cuero:'cuero',alcantara:'alcantara',carbono:'carbono'}
export function fromModelado(j,ids,batalla){
 const path=id=>ids[id]||id,hex=/^#[0-9a-f]{6}$/i,preview=[],later=[]
 const ordenes=j.ordenes.slice(0,200).map(o=>{
  const c={...o}
  if(Array.isArray(o.piezas))c.piezas=o.piezas.map(path)
  if(o.pieza)c.pieza=path(o.pieza)
  return c
 })
 for(const o of j.ordenes.slice(0,200)){
  if(o.orden==='pintar'&&Array.isArray(o.piezas)){
   let acabado=o.acabado||'brillo',tono=o.tono||'principal'
   if(acabado==='carbono'&&j.carbono!==true){acabado='brillo';if(tono==='principal')tono='secundario'}
   const preset=tono==='principal'?'pintura':FIN2PRESET[acabado]||'lacado'
   const color=tono==='principal'?undefined:tono==='secundario'?(hex.test(j.tono2)?j.tono2:'#1a1c22'):tono
   for(const p of o.piezas)preview.push({pieza:p,accion:'material',preset,color,motivo:o.motivo})
  }else if(o.orden==='luz'&&Array.isArray(o.piezas))for(const p of o.piezas)preview.push({pieza:p,accion:'luz',color:o.color,intensidad:.9,motivo:o.motivo})
  else if(o.orden==='quitar'&&Array.isArray(o.piezas))for(const p of o.piezas)preview.push({pieza:p,accion:'ocultar',motivo:o.motivo})
  else later.push(o)
 }
 return {modelado:{formato:j.formato,coche:j.coche,pintura:j.pintura,tono2:j.tono2,carbono:j.carbono===true,batalla_studs:batalla,ordenes},preview,later}
}

export async function makePackage(api,zone,name,opts={}){
 if(!api.model||!api.check?.transform)throw Error('Abre y revisa un coche antes de preparar el archivo.')
 const key=carKey(api),inv=inventory(api,zone)
 if(!inv.piezas.length)throw Error('No hay piezas en esa zona.')
 const files={}
 files['INSTRUCCIONES.md']=strToU8(instructions(api,key,zone,inv,name,opts))
 files['piezas.json']=strToU8(JSON.stringify({coche:key,zona:zone,ejes:'studs · X derecha, Y arriba, Z atrás',medidas:api.check.size.toArray().map(r2),batalla_studs:r2(wheelbase(api.index)),piezas:inv.piezas},null,1))
 for(const [file,blob] of await shoot(api,viewList(api,zone,inv)))files[file]=new Uint8Array(await blob.arrayBuffer())
 // texturas que pueden llevar logos, máx. 32: primero piezas marcadas, luego carrocería pintada
 // (los rótulos de alerones y costados suelen ir en su textura) y luego interior, ruedas y motor
 const rank=t=>Math.min(...t.piezas.map(id=>{const p=inv.piezas.find(x=>x.id===id);return p.posible_marca?0:p.pintura?1:['interior','ruedas','motor'].includes(p.zona)?2:9}))
 const wanted=inv.textures.map(t=>[rank(t),t]).filter(([r])=>r<9).sort((a,b)=>a[0]-b[0]).map(([,t])=>t).slice(0,32)
 for(const t of wanted){
  const k=Math.min(1,1024/Math.max(t.w,t.h)),c=document.createElement('canvas');c.width=Math.max(1,t.w*k|0);c.height=Math.max(1,t.h*k|0)
  c.getContext('2d').drawImage(t.image,0,0,c.width,c.height)
  const b=await new Promise(r=>c.toBlob(r,'image/jpeg',.85));files['texturas/'+t.id+'.jpg']=new Uint8Array(await b.arrayBuffer())
 }
 files['texturas/indice.json']=strToU8(JSON.stringify(wanted.map(({id,w,h,piezas})=>({id,ancho:w,alto:h,piezas})),null,1))
 // el modelo 3D tal como está en el taller; cada malla se llama «pNN__nombre» (mismo id que piezas.json)
 let note='modelo.glb incluido'
 // geometría + materiales simples (color, metal, rugosidad); las texturas van aparte en texturas/
 try{
  const g=new T.Group()
  api.model.updateMatrixWorld(true)
  for(const r of api.rows){
   const id=Object.keys(inv.ids).find(k=>inv.ids[k]===r.path)
   if(!id||!r.o.visible)continue
   const m=[r.o.material].flat()[0]
   const mat=new T.MeshStandardMaterial({name:(m?.name||'').slice(0,60),color:m?.color||0x888888,metalness:m?.metalness??0,roughness:m?.roughness??.5,transparent:!!m?.transparent,opacity:m?.opacity??1})
   const mesh=new T.Mesh(r.o.geometry,mat);mesh.name=id+'__'+r.name;mesh.matrixAutoUpdate=false;mesh.matrix.copy(r.o.matrixWorld);g.add(mesh)
  }
  const glb=await new GLTFExporter().parseAsync(g,{binary:true})
  for(const c of g.children)c.material.dispose()
  if(glb.byteLength<80e6)files['modelo.glb']=[new Uint8Array(glb),{level:6}];else note='modelo demasiado grande para el chat (más de 80 MB): van solo fotos y piezas'
 }catch(e){note='No se pudo incluir el modelo ('+e.message+'): van fotos y piezas'}
 const zip=zipSync(files,{level:0})
 return {file:new File([zip],'LaCity-'+key+'-'+zone+'.zip',{type:'application/zip'}),ids:inv.ids,key,count:inv.piezas.length,note}
}

// Lee la respuesta del chat: JSON suelto, un .txt con el JSON dentro o un ZIP que lo contenga
export async function readAnswer(file){
 let text
 const bytes=new Uint8Array(await file.arrayBuffer())
 if(bytes[0]===0x50&&bytes[1]===0x4b){
  const z=unzipSync(bytes),name=Object.keys(z).find(n=>/\.json$/i.test(n)&&!/piezas|indice/.test(n))
  if(!name)throw Error('El ZIP no trae respuesta-lacity.json')
  text=strFromU8(z[name])
 }else text=strFromU8(bytes)
 const start=text.indexOf('{'),end=text.lastIndexOf('}')
 if(start<0)throw Error('El archivo no contiene la respuesta en JSON')
 const j=JSON.parse(text.slice(start,end+1))
 if(j.formato==='lacity-modelado-1'){if(!Array.isArray(j.ordenes))throw Error('La respuesta no trae «ordenes»');return j}
 if(j.formato!=='lacity-diseno-2'||!Array.isArray(j.operaciones))throw Error('No es una respuesta del taller (lacity-modelado-1)')
 return j
}

// ------------------------------------------------------------------ generador local (sin IA, sin tokens)
export function localDesign(api){
 const {rows,check}=api,key=carKey(api)
 let h=0;for(const ch of key)h=(h*31+ch.charCodeAt(0))>>>0
 const pick=a=>a[h%a.length],ops=[],words=r=>[r.name,r.path,[r.base].flat().map(m=>m?.name).join(' ')].join(' ')
 const accent=pick(['#c8102e','#f2b705','#2f7dd6','#1fa37a','#ff6a00'])
 const leather=pick(['#3b2a20','#5a1f1f','#2b2b2d','#6b5a45','#1f2a3a'])
 const grille=pick(['panal','barras','malla','diamante'])
 for(const r of rows){
  if(r.role==='Off')continue
  const w=words(r),m=[r.base].flat()[0],glass=m?.transmission||(m?.transparent&&m.opacity<.9)
  // solo se quita una pieza si su nombre dice que ES un emblema; el nombre de la marca solo no basta
  // (muchos mods ponen «BUG_CHIRON_…» a todas las piezas)
  if(EMBLEM.test(w)&&small(r,check)){ops.push({path:r.path,accion:'ocultar',motivo:'emblema de la marca original'});continue}
  if(r.role==='Grille'&&!glass)ops.push({path:r.path,accion:'rejilla',patron:grille,celdas:22,color:'#1b1c1e',motivo:'rejilla propia LaCity'})
  else if(/^LampR/.test(r.role)&&!glass&&!m?.map)ops.push({path:r.path,accion:'luz',color:'#ff2a1e',intensidad:.85,motivo:'firma de pilotos'})
  else if(/^LampF/.test(r.role)&&!glass&&/led|drl|strip|ring|daytime/i.test(w))ops.push({path:r.path,accion:'luz',color:'#eef4ff',intensidad:.75,motivo:'luz diurna LED'})
  else if(/chrome|cromo|trim|molding|moulding/i.test(w)&&!glass&&!m?.userData?.paint)ops.push({path:r.path,accion:'material',preset:'cromo_oscuro',motivo:'molduras oscuras'})
  else if(r.role==='Brake'&&/caliper|pinza/i.test(w))ops.push({path:r.path,accion:'material',preset:'lacado',color:accent,motivo:'pinzas con color de acento'})
  else if(/^(FL|FR|RL|RR)$/.test(r.role)&&/rim|wheel|alloy|llanta/i.test(w)&&!/tyre|tire|rubber/i.test(w))ops.push({path:r.path,accion:'material',preset:pick(['cromo_oscuro','aluminio','metal']),motivo:'llantas propias'})
  else if(r.role==='Interior'&&/seat|leather|asiento|cuero/i.test(w))ops.push({path:r.path,accion:'material',preset:'cuero',color:leather,motivo:'tapicería LaCity'})
  else if(r.role==='Interior'&&/stitch|costura/i.test(w))ops.push({path:r.path,accion:'material',preset:'cuero',color:accent,motivo:'costuras de acento'})
 }
 return {formato:'lacity-diseno-2',coche:key,zona:'todo',resumen:'Versión local sin IA: emblemas fuera, rejilla '+grille+', molduras oscuras, pilotos LED, llantas y tapicería propias.',operaciones:ops}
}
export {ACTIONS}
