import * as T from './lib/three.js'
import {GLTFLoader} from './lib/GLTFLoader.js'
import {OBJLoader} from './lib/OBJLoader.js'
import {readKN5,paintMaterial} from './kn5.js'
import {unzipSync} from './lib/fflate.module.js'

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
 if(/WINDSCREEN|WINDSHIELD|GLASS_FRONT/.test(t))return 'Roof'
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
export function archive(buffer,choose=''){
 let list=[],total=0
 const skins=new Set(),extraFiles=[]
 const files=unzipSync(new Uint8Array(buffer),{filter:f=>{
 const sk=('/'+f.name).match(/\/skins\/([^/]+)\/[^/]+\.dds$/i)
 if(sk){skins.add(sk[1]);if(choose){extraFiles.push(f.name);return true}return false}
 if(/(^|\/)ui\/ui_car\.json$/i.test(f.name)){if(choose){extraFiles.push(f.name);return true}return false}
 if(/extension\/ext_config\.ini$/i.test(f.name)){if(choose){extraFiles.push(f.name);return true}return false}
 if(!/\.(glb|obj|kn5)$/i.test(f.name)||f.name.startsWith('__MACOSX/'))return false
 list.push({name:f.name,size:f.originalSize})
 if(f.name!==choose)return false
 total+=f.originalSize
 if(total>120*1024*1024)throw Error('Elige un archivo inferior a 120 MB.')
 return true
 }})
 if(!list.length)throw Error('El ZIP debe contener GLB, OBJ o KN5. Extrae antes los RAR o 7z.')
 if(!choose)return list.sort((a,b)=>b.size-a.size)
 const file=files[choose]
 if(!file)throw Error('No se encontró el modelo.')
 const out=file.buffer.slice(file.byteOffset,file.byteOffset+file.byteLength)
 // pinturas y colores del primer skin (o el elegido) y materiales de pintura del mod
 const first=[...skins].sort()[0],chosen=archive.skin&&skins.has(archive.skin)?archive.skin:first
 const skin=new Map(),paint=new Set();let ui=null
 for(const n of extraFiles){
 const f=files[n];if(!f)continue
 if(/ui_car\.json$/i.test(n)){try{ui=JSON.parse(new TextDecoder().decode(f).replace(/[\u0000-\u001f]+/g,' '))}catch{}continue}
 if(/\.ini$/i.test(n)){for(const m of new TextDecoder().decode(f).matchAll(/^\s*CarPaintMaterial\s*=\s*([^;\r\n]+)/gmi))m[1].split(',').map(x=>x.trim()).filter(Boolean).forEach(x=>paint.add(x))}
 else if(chosen&&n.includes('/skins/'+chosen+'/'))skin.set(n.split('/').pop().toLowerCase(),f)
 }
 out.extra={skin,paint,ui,skinName:chosen||'',skins:[...skins].sort()}
 return out
}
// nombres de skins/ del ZIP, sin descomprimir nada
archive.skinsOf=buffer=>{
 const set=new Set()
 unzipSync(new Uint8Array(buffer),{filter:f=>{const m=('/'+f.name).match(/\/skins\/([^/]+)\//);if(m)set.add(m[1]);return false}})
 return [...set].sort()
}
export async function loadCar(name,buffer){
 if(buffer.byteLength>120*1024*1024)throw Error('Elige un modelo inferior a 120 MB.')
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
 // Some KN5 files combine the windshield and side glazing in a single shell.
 if(!rows.some(r=>r.role==='Roof')&&fl&&fr){
 const track=fl.distanceTo(fr)
 const shells=rows.filter(r=>r.role==='Glass'&&!/inside|insiide|lamp|light|tail|gauge/i.test(r.path+' '+r.o.material?.name))
 .map(r=>({r,s:r.box.getSize(new T.Vector3())}))
 .filter(({s})=>track>0&&Math.max(s.x,s.z)>.62*track&&Math.min(s.x,s.z)>.22*track&&s.y>.09*track)
 .sort((a,b)=>b.s.x*b.s.z-a.s.x*a.s.z)
 if(shells.length){
 const r=shells[0].r
 r.home=r.role='Roof';r.inferredGlass=true
 }
 }
 return rows
}
export function audit(rows,index){
 let errors=[],warnings=[],live=rows.filter(r=>r.role!=='Off'),groups={}
 for(let r of live)(groups[r.role]??=[]).push(r)
 for(let k of Object.keys(roles).slice(0,7))if(!groups[k])errors.push('Falta '+roles[k])
 let box=new T.Box3(),tris=0
 for(let r of live){box.union(r.box);tris+=r.tri}
 let size=box.getSize(new T.Vector3()),scale=1,transform=new T.Matrix4()
 if(!errors.length){
 const centers=['FL','FR','RL','RR'].map(k=>groups[k][0].box.getCenter(new T.Vector3()))
 const [fl,fr,rl,rr]=centers,front=fl.clone().lerp(fr,.5),rear=rl.clone().lerp(rr,.5)
 const z=rear.clone().sub(front),x=fr.clone().sub(fl),back=rr.clone().sub(rl)
 const [base,width,height]=profiles[index]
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
 if(groups.Roof?.some(r=>r.inferredGlass))warnings.push('Verifica el parabrisas sugerido por tamaño. Puede incluir cristales laterales.')
 if(tris>120000)warnings.push('Malla pesada para móvil. Utiliza una variante LOD más ligera.')
 if(tris>550000)errors.push('Supera el presupuesto del exportador móvil de 550 000 triángulos.')
 if(live.some(r=>r.tri>10000))warnings.push('Se dividirán las mallas de más de 10 000 triángulos.')
 for(let key of ['FL','FR','RL','RR','Steering']){
 const pivot=groups[key]?.[0]
 if(pivot&&(pivot.tri>10000||Array.isArray(pivot.o.material)&&pivot.o.geometry.groups.length>1))errors.push(roles[key]+' requiere una malla central de un material y hasta 10 000 triángulos. Elige otra con «Usar de centro».')
 }
 if(!groups.Body)warnings.push('Falta la carrocería exterior.')
 return {errors,warnings,live,size,scale,transform,tris,groups}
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
 part.position.copy(center)
 counts[role]=(counts[role]||0)+1
 part.name=role+'_'+counts[role]
 car.add(part)
 }
 }
 }
 return car
}
