import * as T from './lib/three.js'

const vec=()=>new T.Vector3()
const round=x=>Math.round(x*100)/100
const xyz=p=>p.toArray().map(round)
const role=o=>o.name.replace(/_\d+$/,'')
const bounds=items=>items.reduce((box,o)=>box.expandByObject(o),new T.Box3())
const maps=['map','normalMap','roughnessMap','metalnessMap','aoMap','emissiveMap']
function material(m){
 const textures={}
 for(const key of maps){
  const t=m[key]
  if(!t)continue
  textures[key]=[t.name?.split(/[/\\]/).pop()?.slice(0,64)||key,t.image?.width,t.image?.height]
 }
 return {name:m.name?.slice(0,80),color:m.color?.getHexString(),metal:round(m.metalness||0),rough:round(m.roughness||0),opacity:round(m.opacity),paint:!!m.userData.paint,textures}
}
// The manifest is optional. Units and axes match the actual exported car.
export function measure(car,key){
 car.updateMatrixWorld(true)
 const box=bounds(car.children),size=box.getSize(vec()),materials=[],ids=new Map()
 const sections=Array.from({length:13},()=>new T.Box3())
 const parts=car.children.map(o=>{
  const m=o.material,p=o.geometry.attributes.position,pt=vec()
  if(!ids.has(m)){ids.set(m,materials.length);materials.push(material(m))}
  const b=new T.Box3().setFromObject(o)
  const samples=[]
  for(let j=0;j<p.count;j++){
   pt.fromBufferAttribute(p,j).applyMatrix4(o.matrixWorld)
   const i=Math.min(12,Math.max(0,Math.floor(13*(pt.z-box.min.z)/(size.z||1))))
   sections[i].expandByPoint(pt)
  }
  // Sparse triangles retain actual geometry instead of a bounding box alone.
  const stride=Math.ceil(p.count/12)*3
  for(let j=0;j+2<p.count;j+=stride){
   for(let k=0;k<3;k++)samples.push(xyz(pt.fromBufferAttribute(p,j+k).applyMatrix4(o.matrixWorld)))
  }
  return {part:o.name,material:ids.get(m),min:xyz(b.min),max:xyz(b.max),triangles:p.count/3,samples}
 })
 return {key,axes:'studs X derecha Y arriba Z atrás. Origen entre ejes. Cada 3 muestras forman un triángulo.',size:xyz(size),
  sections:sections.map(b=>b.isEmpty()?null:[round(b.getCenter(vec()).z),round(b.getSize(vec()).x),round(b.min.y),round(b.max.y)]),
  materials,parts}
}
export function sheet(api,car,key,lines){
 const info=measure(car,key),renderer=api.renderer,canvas=document.createElement('canvas')
 canvas.width=1800;canvas.height=2260
 const ctx=canvas.getContext('2d')
 ctx.fillStyle='#141b1d';ctx.fillRect(0,0,1800,2260)
 function label(x,y,s,size=25,color='#eff4ec',max=1720){
  ctx.font='600 '+size+'px system-ui';ctx.fillStyle=color;ctx.fillText(s,x,y,max)
 }
 label(36,57,'LACITY   /   '+key+'   ·   MODELO ORIGINAL',36,'#ceff89')
 label(36,99,'Ancho × alto × largo   '+info.size.join(' × ')+' studs     /     '+info.parts.length+' piezas     /     '+info.materials.length+' materiales')
 const scene=new T.Scene()
 scene.environment=api.scene.environment
 scene.background=new T.Color('#dce1df')
 scene.add(car)
 for(const o of api.scene.children)if(o.isLight)scene.add(o.clone())
 const cam=new T.OrthographicCamera(),oldSize=renderer.getSize(new T.Vector2()),oldRatio=renderer.getPixelRatio()
 const views=[
  ['Frente',[0,.05,-1]],['Trasera',[0,.05,1]],
  ['Perfil izquierdo',[-1,.03,0]],['Perfil derecho',[1,.03,0]],
  ['Tres cuartos',[-.78,.42,-1]],['Superior',[0,1,0]],
  ['Cabina y volante',[.26,.5,1],/^(Interior|Steering)$/],
  ['Motor y escape',[.6,1,.55],/^(Engine|Exhaust)$/]
 ]
 const w=856,h=364
 try{
  renderer.setPixelRatio(1);renderer.setSize(w,h,false)
  for(const [i,[title,dir,filter]] of views.entries()){
   const x=30+i%2*884,y=120+Math.floor(i/2)*414
   for(const o of car.children)o.visible=!filter||filter.test(role(o))
   const visible=car.children.filter(o=>o.visible)
   label(x,y+30,title,24,'#caff85')
   if(!visible.length||i===7&&!visible.some(o=>role(o)==='Engine')){
    label(x+24,y+210,i===7?'Sin motor identificado':'Sin piezas identificadas',28,'#b6c2c4');continue
   }
   const b=bounds(visible),center=b.getCenter(vec()),radius=b.getSize(vec()).length()||1
   cam.up.set(0,dir[1]===1&&dir[2]===0?0:1,dir[1]===1&&dir[2]===0?1:0)
   cam.position.copy(center).addScaledVector(vec().fromArray(dir).normalize(),radius*2)
   cam.lookAt(center);cam.updateMatrixWorld(true)
   const frame=b.clone().applyMatrix4(cam.matrixWorldInverse).getSize(vec())
   const half=.54*Math.max(frame.y,frame.x*h/w)
   cam.left=-half*w/h;cam.right=-cam.left;cam.top=half;cam.bottom=-half;cam.near=.001;cam.far=radius*4
   if(i===6){
    const wheel=visible.find(o=>o.name==='Steering_1')
    if(wheel){
     const dash=wheel.position.clone()
     dash.x*=.24
     const width=info.size[0]*.75
     cam.up.set(0,1,0)
     cam.position.copy(dash).add(new T.Vector3(0,width*.13,width))
     cam.lookAt(dash);cam.left=-width/2;cam.right=width/2
     cam.top=width*h/(2*w);cam.bottom=-cam.top
     cam.near=width*.84;cam.far=width*1.5
    }
   }
   cam.updateProjectionMatrix();renderer.render(scene,cam)
   ctx.drawImage(renderer.domElement,x,y+40,w,h)
  }
 }finally{
  scene.remove(car);renderer.setPixelRatio(oldRatio);renderer.setSize(oldSize.x,oldSize.y,false);api.render()
 }
 const palette=info.materials.filter(m=>m.color).slice(0,25)
 palette.forEach((m,i)=>{ctx.fillStyle='#'+m.color;ctx.fillRect(30+69*i,1788,64,22)})
 label(32,1847,'Secciones de frente a cola · anchos en studs   '+info.sections.map(s=>s?.[1]??'–').join(' / '),23)
 lines.forEach((s,i)=>label(32,1894+i*42,s,26,i===1?'#ceff89':'#f1f4ef'))
 return {info,canvas}
}
