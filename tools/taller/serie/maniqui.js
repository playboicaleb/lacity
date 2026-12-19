// Maniquí R15 estándar (AGENTS.md, regla 11) sentado en la cabina: mide contra las mallas REALES del coche
// (no contra la caja envolvente) techo, pies, rodillas, manos, hombros y cámara, y ajusta el asiento solo.
// Medidas en studs del marco del coche (X derecha, Y arriba, Z atrás; frente = Z negativa).
import * as T from './lib/three.js'
import {anchors} from './cabin.js'

export const R15={headTop:3.25,hair:.3,headR:.6,shoulder:2.25,shoulderW:1.1,arm:1.15,thigh:1.9,shin:1.75,foot:.3}
const V=(x,y,z)=>new T.Vector3(x,y,z)

// puntos del cuerpo sentado a partir del asiento (cadera) y el volante
// IK de dos huesos de igual o distinta longitud: rodilla/codo desplazado hacia «bend»
function ik(a,b,l1,l2,bend){
 const d=Math.min(a.distanceTo(b),l1+l2-1e-3),dir=b.clone().sub(a).normalize(),end=a.clone().addScaledVector(dir,d)
 const x=(l1*l1-l2*l2+d*d)/(2*d),h=Math.sqrt(Math.max(0,l1*l1-x*x))
 const side=bend.clone().sub(dir.clone().multiplyScalar(bend.dot(dir))).normalize()
 return {joint:a.clone().addScaledVector(dir,x).addScaledVector(side,h),end}
}
export function body(pose,floorY){
 const S=pose.seat,G=pose.seat.clone().add(pose.grip),p={}
 p.head=S.clone().add(V(0,R15.headTop-R15.headR,.32))
 p.eye=S.clone().add(pose.eye)
 for(const [k,s] of [['L',-1],['R',1]]){
  const hip=S.clone().add(V(.5*s,.35,0))
  // pies apoyados en el suelo real, hacia los pedales; la rodilla sube lo que haga falta (IK)
  const floor=floorY??S.y-1.1,target=V(hip.x,floor+R15.foot,S.z-2.7)
  const leg=ik(hip,target,R15.thigh,R15.shin,V(0,1,-.2)),knee=leg.joint,ankle=leg.end
  const sh=S.clone().add(V(R15.shoulderW*s,R15.shoulder,.25)),hand=G.clone().add(V(.72*s,-.1,.08))
  const reach=sh.distanceTo(hand)
  p['hip'+k]=hip;p['knee'+k]=knee;p['ankle'+k]=ankle;p['shoulder'+k]=sh;p['hand'+k]=hand;p['reach'+k]=reach
  // codo: IK de dos huesos (brazo y antebrazo iguales), doblado hacia fuera y abajo
  const mid=sh.clone().lerp(hand,.5),half=Math.min(reach/2,R15.arm*.999),bend=Math.sqrt(Math.max(0,R15.arm**2-half**2))
  p['elbow'+k]=mid.add(V(.45*s,-.89,0).normalize().multiplyScalar(bend))
 }
 return p
}

// lanza un rayo en el marco del coche contra las mallas visibles y devuelve la distancia en studs (o Infinity)
function caster(api){
 const tr=api.check.transform,inv=tr.clone().invert(),ray=new T.Raycaster(),targets=api.rows.filter(r=>r.o.visible&&r.role!=='Off').map(r=>r.o)
 const k=api.check.scale||1
 return (from,dir,skip)=>{
  const o=from.clone().applyMatrix4(inv),d=dir.clone().transformDirection(inv)
  ray.set(o,d);ray.far=Infinity
  const hit=ray.intersectObjects(targets,false).find(h=>!skip||!skip(h.object))
  return hit?{dist:hit.distance*k,obj:hit.object}:{dist:Infinity}
 }
}
const isGlass=o=>{const m=[o.material].flat()[0];return !!(m?.transmission||(m?.transparent&&m.opacity<.9)||/glass|window|wind/i.test(o.name))}

// Comprobación completa para una plaza. Devuelve filas {clave, texto, ok, valor}
export function check(api,cabin,place=0){
 const pose=anchors(api.check,api.index,cabin,place),cast=caster(api),rows=[],steer=new Set(api.rows.filter(r=>r.role==='Steering').map(r=>r.o))
 // suelo de la zona de pedales
 const pedal=cast(pose.seat.clone().add(V(.5,.4,-2.4)),V(0,-1,0),o=>steer.has(o))
 const p=body(pose,pedal.dist===Infinity?undefined:pose.seat.y+.4-pedal.dist)
 const add=(key,text,ok,value)=>rows.push({key,text,ok,value})
 // techo: varios puntos sobre la cabeza (techos inclinados)
 // se mide desde el pecho (siempre dentro de la cabina) hacia arriba y se resta lo que ocupa el cuerpo:
 // si se midiera desde la coronilla, un techo bajo quedaría por debajo del rayo y parecería descapotable
 let head=Infinity
 const chestY=pose.seat.y+1.2,need=R15.headTop-1.2
 // los asientos y reposacabezas no son techo: solo cuentan carrocería, cristales o piezas que empiezan arriba
 const low=new Set(api.rows.filter(r=>/^(Interior|Steering)$/.test(r.role)&&r.box.clone().applyMatrix4(api.check.transform).min.y<pose.seat.y+R15.headTop-.4).map(r=>r.o))
 for(const [dx,dz] of [[0,0],[.45,0],[-.45,0],[0,.45],[0,-.45]]){
  const from=V(p.head.x+dx,chestY,p.head.z+dz),h=cast(from,V(0,1,0),o=>steer.has(o)||low.has(o))
  head=Math.min(head,h.dist-need)
 }
 const headFree=head-R15.hair
 add('cabeza',head===Infinity?'Cabeza: no hay techo encima (descapotable)':`Cabeza y pelo: ${headFree.toFixed(2)} studs libres`,head===Infinity||headFree>=.05,headFree)
 // pies: suelo debajo y que no salgan por debajo de la carrocería
 const floorL=cast(p.ankleL.clone(),V(0,-1,0)),floorR=cast(p.ankleR.clone(),V(0,-1,0))
 const footFloor=Math.min(floorL.dist,floorR.dist)-R15.foot
 const box=api.rows.filter(r=>!/^(FL|FR|RL|RR|Brake)$/.test(r.role)&&r.role!=='Off').reduce((b,r)=>b.union(r.box.clone().applyMatrix4(api.check.transform)),new T.Box3())
 const below=box.min.y-(Math.min(p.ankleL.y,p.ankleR.y)-R15.foot)
 add('pies',footFloor===Infinity?'Pies: no hay suelo debajo':below>0?`Pies: salen ${below.toFixed(2)} studs por debajo del coche`:`Pies: ${Math.max(0,footFloor).toFixed(2)} studs sobre el suelo`,footFloor!==Infinity&&below<=0&&footFloor>-.15,Math.min(footFloor,-below))
 // rodillas contra el tablero
 const knee=Math.min(cast(p.kneeL,V(0,0,-1),o=>steer.has(o)).dist,cast(p.kneeR,V(0,0,-1),o=>steer.has(o)).dist)-.5
 add('rodillas',`Rodillas al tablero: ${knee===Infinity?'libre':knee.toFixed(2)+' studs'}`,knee>=.1,knee)
 // manos al volante
 const reach=Math.max(p.reachL,p.reachR)
 add('manos',reach>2*R15.arm?`Manos: el volante queda ${(reach-2*R15.arm).toFixed(2)} studs lejos`:'Manos sobre el volante',reach<=2*R15.arm+.35,2*R15.arm+.35-reach)
 // hombros contra puertas
 const side=Math.min(cast(p.shoulderL,V(-1,0,0)).dist,cast(p.shoulderR,V(1,0,0)).dist)-.5
 add('hombros',`Hombros a las puertas: ${side===Infinity?'libre':side.toFixed(2)+' studs'}`,side>=-.12,side+.12)
 // cámara de primera persona: delante debe ver el cristal o el exterior, no una pieza opaca pegada
 const front=cast(p.eye,V(0,-.08,-1).normalize(),o=>steer.has(o))
 const blocked=front.dist<1.2&&!isGlass(front.obj)
 add('camara',blocked?`Cámara: choca con ${front.obj.name} a ${front.dist.toFixed(2)} studs`:'Cámara de primera persona despejada',!blocked,front.dist)
 const up=cast(p.eye,V(0,1,0),o=>steer.has(o)).dist
 add('ojos',up===Infinity?'Ojos: sin techo':`Ojos al techo: ${up.toFixed(2)} studs`,up>=.45,up)
 const room=pedal.dist===Infinity?.6:pedal.dist-.4+.35 // cadera sobre el suelo
 return {pose,points:p,rows,room,ok:rows.every(r=>r.ok)}
}

// Ajuste automático: baja el asiento si la cabeza toca, lo atrasa si las rodillas tocan, lo adelanta si no
// llega al volante, y coloca la cámara a la altura real de los ojos. Límites: ±1,2 studs.
export function autoFit(api,start=[0,0,0,0],place=0){
 const c=[...start],clamp=v=>Math.max(-1.2,Math.min(1.2,Math.round(v*100)/100))
 let res=check(api,c,place)
 for(let i=0;i<24&&!res.ok;i++){
  const get=k=>res.rows.find(r=>r.key===k)
  const head=get('cabeza'),feet=get('pies'),knee=get('rodillas'),hand=get('manos')
  let moved=false
  // bajar el asiento mientras la cadera quede al menos 0,55 sobre el suelo (las piernas se estiran solas)
  if(!head.ok&&res.room>.6&&c[1]>-1.2){c[1]=clamp(c[1]-Math.min(.25,.07-head.value,res.room-.55));moved=true}
  else if(!feet.ok&&c[1]<1.2){c[1]=clamp(c[1]+.1);moved=true}
  // si aún toca, reclinar: atrasar un poco (techos que caen hacia delante)
  else if(!head.ok&&c[2]<1.2&&knee.value>.1){c[2]=clamp(c[2]+.15);moved=true}
  if(!knee.ok&&c[2]<1.2){c[2]=clamp(c[2]+Math.min(.25,.12-knee.value));moved=true}
  else if(!hand.ok&&knee.value>.25&&c[2]>-1.2){c[2]=clamp(c[2]-Math.min(.25,-hand.value+.02,knee.value-.15));moved=true}
  if(!moved)break
  res=check(api,c,place)
 }
 // cámara: a la altura de los ojos del maniquí (cabeza − 0,35), sin pasar del techo
 const eyeY=R15.headTop-R15.headR-.05,cur=res.pose.eye.y
 c[3]=clamp(c[3]+(eyeY-cur))
 res=check(api,c,place)
 return {cabin:c,res}
}

// Maniquí visible en el visor (cajas). Verde = bien, rojo = la comprobación de esa zona falla.
export function draw(api,res){
 const g=new T.Group(),inv=api.check.transform.clone().invert(),k=1/(api.check.scale||1),p=res.points,bad=Object.fromEntries(res.rows.map(r=>[r.key,!r.ok]))
 const mat=ok=>new T.MeshStandardMaterial({color:ok?'#7ad35b':'#ff4a3d',transparent:true,opacity:.55,depthWrite:false})
 const boxAt=(c,s,ok)=>{const m=new T.Mesh(new T.BoxGeometry(...s),mat(ok));m.position.copy(c);g.add(m)}
 const limb=(a,b,w,ok)=>{const m=new T.Mesh(new T.BoxGeometry(w,w,a.distanceTo(b)),mat(ok));m.position.copy(a).lerp(b,.5);m.lookAt(b);g.add(m)}
 boxAt(p.head,[1.2,1.2,1.2],!bad.cabeza);boxAt(p.head.clone().add(V(0,R15.headR+R15.hair/2,0)),[1.25,R15.hair,1.25],!bad.cabeza)
 boxAt(res.pose.seat.clone().add(V(0,1.3,.2)),[2,2,1],!bad.hombros)
 for(const s of ['L','R']){
  limb(p['hip'+s],p['knee'+s],.95,!bad.rodillas);limb(p['knee'+s],p['ankle'+s],.9,!bad.pies)
  boxAt(p['ankle'+s].clone().add(V(0,-.15,-.3)),[.9,.3,1.1],!bad.pies)
  limb(p['shoulder'+s],p['elbow'+s],.8,!bad.hombros);limb(p['elbow'+s],p['hand'+s],.75,!bad.manos)
 }
 const eye=new T.Mesh(new T.SphereGeometry(.12),new T.MeshBasicMaterial({color:bad.camara?'#ff4a3d':'#3ad1ff'}));eye.position.copy(p.eye);g.add(eye)
 // del marco del coche (studs) al mundo del visor
 g.applyMatrix4(inv);g.name='maniqui';g.userData.k=k
 return g
}
