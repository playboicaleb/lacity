import * as T from './lib/three.js'
import {GLTFLoader} from './lib/GLTFLoader.js'
import {OBJLoader} from './lib/OBJLoader.js'
import {readKN5,paintMaterial} from './kn5.js?v=studio147'
import {checkSize} from './large.js'

// batalla (studs) con la que se escaló el último coche revisado
let lastBase=null
export const wheelbase=index=>lastBase??profiles[index][0]
export const profiles=[[9.6,8,4.55,1.24,1,.79],[10.5,8.5,4.52,1.32,.67,.79],[10.6,8,4.98,1.31,1.94,.79],[10,8.25,4.66,1.26,.86,.79],[10.6,7.85,5.42,1.22,-.5,1.16],[10.85,7.9,5.58,1.28,-.5,1.16],[11.2,8.4,6.35,1.56,-.5,1.78],[13.1,8.55,6.52,1.61,-1.5,1.78]]
export const roles={FL:'Delantera izquierda',FR:'Delantera derecha',RL:'Trasera izquierda',RR:'Trasera derecha',Steering:'Volante',Interior:'Interior',Roof:'Parabrisas',Body:'Carrocería',DoorFL:'Puerta delantera izq.',DoorFR:'Puerta delantera der.',DoorRL:'Puerta trasera izq.',DoorRR:'Puerta trasera der.',BumperFront:'Parachoques delantero',BumperRear:'Parachoques trasero',MirrorL:'Espejo izquierdo',MirrorR:'Espejo derecho',LampFL:'Faro izquierdo',LampFR:'Faro derecho',LampRL:'Piloto izquierdo',LampRR:'Piloto derecho',Hood:'Capó',Deck:'Tapa trasera',Wing:'Alerón',SillL:'Faldón izquierdo',SillR:'Faldón derecho',Engine:'Motor',Exhaust:'Escape',Grille:'Rejillas',Brake:'Frenos',Glass:'Cristales',Off:'Excluir'}
const corner={LF:'FL',RF:'FR',LR:'RL',FL:'FL',FR:'FR',RL:'RL',RR:'RR'}
function guess(name,path){
 const prefix=name.replace(/_\d+$/,'')
 if(Object.hasOwn(roles,prefix))return prefix
 let t=path.toUpperCase()
 if(/COLLIDER|SHADOW|DAMAGE|BLUR|DRIVER|^LOD_[BCD]|COCKPIT_LR/.test(t))return 'Off'
 let w=t.match(/(?:WHEEL|RIM|TYRE|TIRE)[_. -]*(LF|RF|LR|RL|FL|FR|RR)/)
 if(w&&!/CALIPER|BRAKE_PAD/.test(t))return corner[w[1]]
 if(/STEER(ING)?(_WHEEL|_HR|_LR|ING)?($|[ _/])/.test(t))return 'Steering'
 if(/WIND[ _.-]?(SCREEN|SHIELD)|PARABRISAS|GLASS[ _.-]?FRONT|FRONT[ _.-]?(GLASS|WINDOW)|WINDOW[ _.-]?FRONT/.test(t)&&!/WIPER|SEAL|GASKET|RUBBER|SIDE|DOOR|LEFT|RIGHT/.test(t))return 'Roof'
 if(/GLASS|WINDOW/.test(t))return 'Glass'
 if(/COCKPIT|DASH|INTERIOR|SEAT/.test(t))return 'Interior'
 if(/CALIPER|BRAKE|DISC|DISK|SUSP/.test(t))return 'Brake'
 if(/BUMPER[_ ]?(FRONT|F)|FRONT_BUMPER/.test(t))return 'BumperFront'
 if(/BUMPER[_ ]?(REAR|R)|REAR_BUMPER/.test(t))return 'BumperRear'
 if(/SPOILER|WING/.test(t))return 'Wing'
 if(/HOOD|BONNET/.test(t))return 'Hood'
 if(/TRUNK|BOOT|DECKLID/.test(t))return 'Deck'
 if(/EXHAUST|MUFFLER/.test(t))return 'Exhaust'
 if(/GRILLE|GRID/.test(t))return 'Grille'
 if(/ENGINE|MOTOR/.test(t))return 'Engine'
 if(/MIRROR/.test(t))return 'Mirror'
 if(/DOOR/.test(t))return 'Door'
 if(/FRONT_LIGHT|HEADLIGHT|HEAD_LIGHT|LIGHT_?FRONT|_LF\b|_RF\b/.test(t)&&/LIGHT|LAMP|TS_/.test(t))return 'LampF'
 if(/REAR_LIGHT|TAIL_?LIGHT|BRAKE_?LIGHT|LIGHT_?REAR|TS_|LIGHT|LAMP/.test(t))return 'LampR'
 return 'Body'
}
export async function loadCar(name,buffer){
 checkSize(buffer.byteLength)
 if(/\.kn5$/i.test(name)){const root=await readKN5(buffer,buffer.extra);root.userData.ui=buffer.extra?.ui;return root}
 if(/\.obj$/i.test(name)){
 const root=new OBJLoader().parse(new TextDecoder().decode(buffer))
 root.userData.notice='OBJ · Solo geometría. Para conservar texturas, usa un GLB con los mapas incluidos.'
 return root
 }
 if(!/\.glb$/i.test(name))throw Error('Usa GLB, OBJ, KN5 o ZIP.')
 const view=new DataView(buffer)
 if(view.getUint32(0,true)!==0x46546c67)throw Error('Cabecera GLB inválida.')
 const json=JSON.parse(new TextDecoder().decode(new Uint8Array(buffer,20,view.getUint32(12,true))))
 for(let item of [...json.buffers||[],...json.images||[]])if(item.uri&&!item.uri.startsWith('data:'))throw Error('Incluye las texturas y los buffers dentro del GLB.')
 const manager=new T.LoadingManager()
 manager.setURLModifier(url=>{if(!/^(data:|blob:)/.test(url))throw Error('Recurso externo bloqueado.');return url})
 return (await new GLTFLoader(manager).parseAsync(buffer,'')).scene
}
export function inspect(root){
 root.updateMatrixWorld(true)
 const rows=[]
 root.traverse(o=>{
 if(!o.isMesh||!o.geometry.attributes.position)return
 if(o.isInstancedMesh||o.isSkinnedMesh)throw Error('Aplica instancias y armaduras en Blender antes de exportar el GLB.')
 for(const m of [o.material].flat()){
 if(m&&m.userData.paint==null&&!m.transmission&&!/glass|window|windscreen|windshield/i.test(m.name))m.userData.paint=paintMaterial(m.name)
 }
 let path=[],omit=false
 for(let p=o;p;p=p.parent){path.unshift(p.name);omit ||= !!p.userData.omit||!p.visible}
 const name=o.name||'Pieza '+(rows.length+1)
 const geo=o.geometry,tri=(geo.index||geo.attributes.position).count/3
 if(!tri)return
 if(!Number.isInteger(tri))throw Error('La malla debe estar triangulada.')
 geo.computeBoundingBox()
 const box=geo.boundingBox.clone().applyMatrix4(o.matrixWorld)
 if(![...box.min.toArray(),...box.max.toArray()].every(Number.isFinite))throw Error('Coordenadas inválidas en '+name)
 const role=omit?'Off':guess(name,path.join('/'))
 rows.push({id:rows.length,o,name,path:path.filter(Boolean).join(' / '),role,tri,box,home:role})
 })
 if(!rows.length)throw Error('El archivo no contiene mallas visibles.')
 // espejos, puertas y faros: el lado sale de la posición respecto a las ruedas
 const at=k=>rows.find(r=>r.role===k)?.box.getCenter(new T.Vector3())
 const fl=at('FL'),fr=at('FR'),mid=fl&&fr?fl.clone().lerp(fr,.5):null,right=mid?fr.clone().sub(fl):null
 for(const r of rows){
 if(!['Mirror','Door','LampF','LampR'].includes(r.role))continue
 const left=!right||r.box.getCenter(new T.Vector3()).sub(mid).dot(right)<0
 r.role=r.role==='Mirror'?(left?'MirrorL':'MirrorR'):r.role==='Door'?(left?'DoorFL':'DoorFR'):r.role+(left?'L':'R')
 r.home=r.role
 }
 if(!rows.some(r=>r.role==='Roof')){
  const r=findWind(rows)
  if(r){r.role=r.home='Roof';r.inferred=true}
 }
 return rows
}
// Deduce solo lunas anchas, centradas y por encima del eje delantero.
// Si el usuario la excluyó, respeta su decisión y ofrece restaurarla.
export function findWind(rows){
 const old=rows.find(r=>r.role==='Off'&&(r.prev||r.home)==='Roof')
 if(old)return old
 const pts=['FL','FR','RL','RR'].map(k=>rows.find(r=>r.role===k)?.box.getCenter(new T.Vector3()))
 if(!pts.every(Boolean))return
 const [fl,fr,rl,rr]=pts,front=fl.clone().lerp(fr,.5)
 const x=fr.clone().sub(fl),z=rl.clone().lerp(rr,.5).sub(front)
 const w=x.length(),l=z.length()
 if(!w||!l)return
 z.normalize();x.normalize()
 const y=z.clone().cross(x).normalize()
 const frame=new T.Matrix4().makeBasis(x,y,z).setPosition(front).invert()
 const candidates=[]
 for(const r of rows){
  if(!['Glass','Body','Interior'].includes(r.role))continue
  const desc=[r.name,...[r.o.material].flat().map(m=>m?.name)].join(' ')
  if(!/glass|window|windscreen|windshield|cristal|vidrio|parabrisas|vetr[oi]/i.test(desc)||/wiper|gasket|mirror|headlight|rear|rubber|seal|lamp/i.test(desc))continue
  const b=r.o.geometry.boundingBox.clone().applyMatrix4(frame.clone().multiply(r.o.matrixWorld))
  const c=b.getCenter(new T.Vector3()),d=b.getSize(new T.Vector3())
  if(Math.abs(c.x)>.17*w||d.x<.48*w||d.x>1.35*w||d.y<.065*l||c.y<.1*l||c.z<-.12*l||c.z>.6*l)continue
  candidates.push({r,score:Math.abs(c.z/l-.2)+Math.abs(c.x/w)})
 }
 return candidates.sort((a,b)=>a.score-b.score)[0]?.r
}

const pivotRoles=['FL','FR','RL','RR','Steering']
const canBeCenter=row=>row.tri<=10000&&(!Array.isArray(row.o.material)||row.o.geometry.groups.length<=1)
export function audit(rows,index){
 let errors=[],warnings=[],live=rows.filter(r=>r.role!=='Off'),groups={}
 for(let r of live)(groups[r.role]??=[]).push(r)
 for(let k of Object.keys(roles).slice(0,7))if(!groups[k])errors.push(k==='Roof'?'No identificamos el cristal delantero. Toca «Identificar parabrisas».':'Falta '+roles[k])
 let box=new T.Box3(),tris=0
 for(let r of live){box.union(r.box);tris+=r.tri}
 let size=box.getSize(new T.Vector3()),scale=1,transform=new T.Matrix4()
 if(!errors.length){
 const centers=['FL','FR','RL','RR'].map(k=>groups[k][0].box.getCenter(new T.Vector3()))
 const [fl,fr,rl,rr]=centers,front=fl.clone().lerp(fr,.5),rear=rl.clone().lerp(rr,.5)
 const z=rear.clone().sub(front),x=fr.clone().sub(fl),back=rr.clone().sub(rl)
 // Modelos en metros (Assetto Corsa, la mayoría de GLB): escala realista del avatar R15, 4,8 studs/m, igual que
 // gestionar.py (geometry.wheelbase). Si no, la batalla del perfil LC0x.
 const real=z.length(),metric=real>1.8&&real<4.2,k=metric?real*4.8/profiles[index][0]:1
 const base=profiles[index][0]*k,width=profiles[index][1]*k,height=profiles[index][2]*k
 lastBase=base
 if(z.length()<1e-5||x.length()<1e-5||back.length()<1e-5||x.clone().normalize().dot(back.normalize())<.94||Math.abs(x.clone().normalize().dot(z.clone().normalize()))>.18)errors.push('Revisa las cuatro ruedas. Los ejes no son coherentes.')
 else{
 scale=base/z.length()
 z.normalize()
 const up=z.clone().cross(x).normalize()
 x.crossVectors(up,z).normalize()
 transform.makeBasis(x,up,z).setPosition(front.lerp(rear,.5)).invert().premultiply(new T.Matrix4().makeScale(scale,scale,scale))
 const scaled=new T.Box3()
 for(let r of live)scaled.union(r.o.geometry.boundingBox.clone().applyMatrix4(transform.clone().multiply(r.o.matrixWorld)))
 size=scaled.getSize(new T.Vector3())
 if(scaled.max.y<Math.abs(scaled.min.y))errors.push('El techo queda abajo. Comprueba izquierda y derecha.')
 if(Math.abs(size.x-width)>1.3||Math.abs(size.y-height)>.7)warnings.push('Comprueba cabina y colisión. Las medidas se alejan del preset.')
 if(Math.abs(fl.distanceTo(rl)-fr.distanceTo(rr))*scale>.45)errors.push('Los centros de rueda no están alineados.')
 }
 }
 // al publicar, la nube lo reduce sola (100 000 triángulos de cerca, 18 000 de lejos): no se bloquea.
 // Solo la exportación local en el navegador se desactiva por encima de 550 000 (el móvil se queda sin memoria).
 if(tris>120000)warnings.push('Malla pesada ('+Math.round(tris/1000)+' mil triángulos): al publicar, la nube la reduce sola a 100 000 sin tocar la pintura.')
 if(live.some(r=>r.tri>10000))warnings.push('Se dividirán las mallas de más de 10 000 triángulos.')
 const pivotIssues=[]
 for(const role of pivotRoles){
  const parts=groups[role]
  if(!parts||canBeCenter(parts[0]))continue
  const center=parts[0].box.getCenter(new T.Vector3())
  const tire=row=>/tyre|tire|neum[aá]tico/i.test(row.name)
  const candidates=parts.filter(canBeCenter).sort((a,b)=>
   Number(tire(b))-Number(tire(a))||
   a.box.getCenter(new T.Vector3()).distanceToSquared(center)-b.box.getCenter(new T.Vector3()).distanceToSquared(center))
  pivotIssues.push({role,candidates})
  errors.push(roles[role]+' requiere una malla central de un material y hasta 10 000 triángulos. Elige otra con «Usar de centro».')
 }
 if(!groups.Body)warnings.push('Falta la carrocería exterior.')
 return {errors,warnings,live,size,scale,transform,tris,groups,pivotIssues}
}
export function output(check,index){
 if(check.errors.length)throw Error(check.errors.join(' · '))
 const car=new T.Group(),counts={}
 car.name='LC0'+(index+1)
 for(let row of check.live){
 const {o,role}=row,src=o.geometry,materials=Array.isArray(o.material)?o.material:[o.material]
 const world=check.transform.clone().multiply(o.matrixWorld),mirrored=world.determinant()<0
 const ranges=Array.isArray(o.material)&&src.groups.length?src.groups:[{start:0,count:row.tri*3,materialIndex:0}]
 for(const range of ranges){
 for(let start=range.start;start<range.start+range.count;start+=30000){
 const count=Math.min(30000,range.start+range.count-start)
 const geo=new T.BufferGeometry()
 for(const key of ['position','normal','uv','color','uv1']){
 const attr=src.attributes[key];if(!attr)continue
 const data=new Float32Array(count*attr.itemSize)
 for(let i=0;i<count;i++){
 let v=start+i
 if(mirrored)v+=i%3===0?2:i%3===2?-2:0
 if(src.index)v=src.index.getX(v)
 for(let j=0;j<attr.itemSize;j++)data[i*attr.itemSize+j]=attr[['getX','getY','getZ','getW'][j]](v)
 }
 geo.setAttribute(key,new T.BufferAttribute(data,attr.itemSize))
 }
 geo.applyMatrix4(world)
 if(!geo.attributes.normal)geo.computeVertexNormals()
 geo.computeBoundingBox()
 const center=geo.boundingBox.getCenter(new T.Vector3())
 geo.translate(-center.x,-center.y,-center.z)
 const part=new T.Mesh(geo,materials[range.materialIndex]||materials[0])
 part.userData.badge=/logo|badge|emblem|licenseplate|geo_plate/i.test(row.name+' '+part.material.name)
 part.position.copy(center)
 counts[role]=(counts[role]||0)+1
 part.name=role+'_'+counts[role]
 car.add(part)
 }
 }
 }
 return car
}
