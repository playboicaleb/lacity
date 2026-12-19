import * as T from './lib/three.js'
const palette={LampFL:0xe0faff,LampFR:0xe0faff,LampRL:0xee2330,LampRR:0xee2330,
 Grille:0x42494d,BumperFront:0x212427,BumperRear:0x212427,Interior:0x96b6b7,Engine:0x58626a}
const role=o=>o.name.replace(/_\d+$/,'')
const vector=()=>new T.Vector3()
const bounds=a=>a.reduce((b,o)=>b.expandByObject(o),new T.Box3())
// Intersect the actual part. Never bridge a discontinuity or invent missing supports.
export function trace(car,base,style){
 car.updateMatrixWorld(true)
 const results=[],ray=new T.Raycaster()
 const select=k=>car.children.filter(o=>role(o)===k)
 function stripe(k,value,level,half,top=false){
  if(!value)return
  const lamp=k.startsWith('Lamp'),front=k.startsWith('LampF')||k==='BumperFront'||k==='Grille'
  const parts=car.children.filter(o=>{
   const r=role(o)
   if(lamp?!r.startsWith('Lamp'):r!==k)return false
   if(lamp||k.startsWith('Bumper')||k==='Grille'){
    if(o.position.z*(front?-1:1)<base*.43)return false
    if(lamp&&o.position.x*(k.endsWith('L')?-1:1)<-base*.03)return false
   }
   return true
  })
  if(!parts.length)return
  const b=bounds(parts),size=b.getSize(vector()),c=b.getCenter(vector())
  const rear=/^LampR|BumperRear|Interior/.test(k)
  const normal=top?new T.Vector3(0,1,0):new T.Vector3(0,0,rear?1:-1)
  const dir=normal.clone().negate(),width=Math.min(half*size.x,.36*base)
  if(width<.012*base)return
  if(lamp&&Math.abs(c.x)<size.x*.45){
   c.x=(k.endsWith('L')?-1:1)*Math.max(Math.abs(b.min.x),Math.abs(b.max.x))*.74
  }
  const span=lamp?Math.min(width,.066*base):width
  const h=Math.min(.0045,.0018+Math.abs(value)*.000023)
  let points=[]
  const flush=()=>{
   if(points.length>=5)results.push([k,Math.round(h*10000),points])
   points=[]
  }
  const wheel=select('Steering')[0]
  for(let j=0;j<=20;j++){
   const u=j/10-1,start=c.clone()
   start.x+=u*span
   const sweep=(k.startsWith('Lamp')?u*Math.sign(c.x):Math.abs(u)-.5)*value/100
   if(top)start.z+=size.z*(level+.17*sweep)
   else start.y+=size.y*(level+.23*sweep)
   if(k==='Interior'){
    if(!wheel)return
    start.y=wheel.position.y+base*(.018+.01*sweep)
    start.z=wheel.position.z+.01*base
   }else start.addScaledVector(normal,base*2)
   ray.set(start,dir)
   const hit=ray.intersectObjects(parts,false)[0]
   if(!hit||(k==='Interior'&&hit.distance>base*.22)){flush();continue}
   const p=hit.point.addScaledVector(normal,base*(h+.0007)).multiplyScalar(10000/base).toArray().map(Math.round)
   if(p.some(n=>Math.abs(n)>16000)){flush();continue}
   if(points.length&&Math.hypot(...p.map((n,i)=>n-points.at(-1)[i]))>Math.max(200,span/base*1800))flush()
   points.push(p)
  }
  flush()
 }
 for(const side of ['L','R']){
  stripe('LampF'+side,style[0],.04,.39)
  stripe('LampR'+side,style[1],.02,.4)
 }
 stripe('Grille',style[2],-.07,.4)
 stripe('BumperFront',style[3],-.25,.39)
 stripe('BumperRear',style[4],-.24,.39)
 stripe('Interior',style[5],0,.17)
 stripe('Engine',style[6],-.15,.31,true)
 stripe('Engine',style[7],.15,.31,true)
 return results.slice(0,16)
}
export function addDetails(car,base,lines){
 for(const [k,h,points] of lines){
  const path=new T.CatmullRomCurve3(points.map(p=>vector().fromArray(p).multiplyScalar(base/10000)))
  const geo=new T.TubeGeometry(path,points.length-1,base*h/10000,6,false)
  const mat=new T.MeshStandardMaterial({color:palette[k],metalness:.42,roughness:.32})
  if(k.startsWith('Lamp')){mat.emissive.setHex(palette[k]);mat.emissiveIntensity=.46}
  const part=new T.Mesh(geo,mat)
  part.name=k+'_'+(car.children.filter(o=>role(o)===k).length+1)
  part.userData.preview=true;part.userData.detail=true;car.add(part)
 }
}

// Reuse the fitted surfaces. Raycast only the requested family of accents in
// profile coordinates, excluding earlier accents and the R15 guide.
const families=['LampF','LampR','Grille','BumperFront','BumperRear','Interior']
export function replaceAccent(car,base,index,value){
 const family=families[index]
 if(!family||!Number.isInteger(value)||Math.abs(value)>100)throw Error('Detalle fuera de rango')
 if(car.userData.nose&&[0,2,3].includes(index))throw Error('El frente experimental controla este detalle. Elige Conservar frente.')
 const stage=new T.Group()
 for(const part of car.children){
  if(!part.isMesh||part.userData.detail)continue
  if(role(part).startsWith(family)||(family==='Interior'&&role(part)==='Steering')){
   const copy=new T.Mesh(part.geometry,part.material)
   copy.position.copy(part.position);copy.quaternion.copy(part.quaternion);copy.name=part.name
   stage.add(copy)
  }
 }
 const style=Array(8).fill(0);style[index]=value
 const lines=trace(stage,base,style)
 if(value&&!lines.length)throw Error('No hay superficie continua. Se conserva la pieza anterior.')
 const next=[...(car.userData.lines||[]).filter(([k])=>!k.startsWith(family)),...lines]
 if(next.length>16)throw Error('Demasiados segmentos. Reduce otro detalle primero.')
 for(const part of [...car.children]){
  if(part.userData.detail&&role(part).startsWith(family)){
   car.remove(part);part.geometry.dispose();part.material.dispose()
  }
 }
 addDetails(car,base,lines);car.userData.lines=next
 return lines.length
}
