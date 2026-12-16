// Todas las medidas se expresan en batallas. Solo se envían paneles nuevos.
import * as T from './lib/three.js'
const role=o=>o.name.replace(/_\d+$/,'')
const fixed=/^(FL|FR|RL|RR|Brake|Steering)$/
const round=x=>Math.round(x*10000)
const V=()=>new T.Vector3()
const clamp=(x,a,b)=>Math.max(a,Math.min(b,x))
export function section(car,b){
 let end=0,axle=.63
 for(const o of car.children){
  const g=o.geometry;g.computeBoundingBox()
  const d=(-o.position.z-g.boundingBox.min.z)/b
  if(/^F[LR]$/.test(role(o)))axle=Math.max(axle,d)
  else if(!fixed.test(role(o)))end=Math.max(end,d)
 }
 const cut=Math.max(axle+.014,end-.223)
 if(end-cut<.06||end>1.4)return null
 const points=[],p=V(),q=V()
 for(const o of car.children){
  if(fixed.test(role(o)))continue
  const g=o.geometry,a=g.attributes.position
  if((-o.position.z-g.boundingBox.min.z)/b<cut||(-o.position.z-g.boundingBox.max.z)/b>cut)continue
  for(let i=0;i<a.count;i+=3)for(let j=0;j<3;j++){
   p.fromBufferAttribute(a,i+j).add(o.position).divideScalar(b)
   q.fromBufferAttribute(a,i+(j+1)%3).add(o.position).divideScalar(b)
   if((p.z< -cut)===(q.z< -cut))continue
   p.lerp(q,(-cut-p.z)/(q.z-p.z))
   points.push([Math.abs(p.x),p.y])
  }
 }
 if(points.length<8)return null
 let w=0,lo=1,hi=-1
 for(const [x,y] of points){w=Math.max(w,x);lo=Math.min(lo,y);hi=Math.max(hi,y)}
 if(w<.18||w>.65||hi-lo<.12||hi-lo>.65)return null
 const top=[],bottom=[]
 for(let i=0;i<=10;i++){
  const x=w*i/10
  const near=points.filter(t=>Math.abs(t[0]-x)<w*.083)
  let h=lo,l=hi
  for(const [,y] of near){h=Math.max(h,y);l=Math.min(l,y)}
  top.push(Math.max(h,hi-(hi-lo)*(.04+.19*(i/10)**4)))
  bottom.push(Math.min(l,lo+(hi-lo)*(.02+.16*(i/10)**6)))
 }
 return {cut,end,w,lo,hi,top,bottom}
}

// Cut crossing triangles with interpolated normals, UVs and vertex colors.
export function trim(car,b,cut){
 for(const o of [...car.children]){
  if(fixed.test(role(o)))continue
  const g=o.geometry,z=-b*cut-o.position.z
  if(g.boundingBox.min.z>=z)continue
  if(g.boundingBox.max.z<=z){car.remove(o);g.dispose();continue}
  const pos=g.attributes.position,refs=[]
  for(let i=0;i<pos.count;i+=3){
   const poly=[]
   for(let j=0;j<3;j++){
    const u=i+j,v=i+(j+1)%3,a=pos.getZ(u),d=pos.getZ(v)
    if(a>=z)poly.push([u,u,0])
    if((a<z)!==(d<z))poly.push([u,v,(z-a)/(d-a)])
   }
   for(let j=2;j<poly.length;j++)refs.push(poly[0],poly[j-1],poly[j])
  }
  if(!refs.length){car.remove(o);g.dispose();continue}
  for(const [key,attr] of Object.entries(g.attributes)){
   const n=attr.itemSize,arr=new Float32Array(refs.length*n)
   let k=0
   for(const [u,v,t] of refs)for(let j=0;j<n;j++)arr[k++]=(1-t)*attr.array[u*n+j]+t*attr.array[v*n+j]
   g.setAttribute(key,new T.BufferAttribute(arr,n))
  }
  g.normalizeNormals();g.computeBoundingBox();g.computeBoundingSphere()
 }
}

// Perfiles originales. El borde exterior enlaza con la sección del capó.
export function build(s,v,style=[]){
 const {cut,end,w,lo,hi,top,bottom}=s,H=hi-lo
 const out=[],length=end-cut
 const broad=v[0]/100,point=v[5]/100,tilt=v[7]/100
 const scale=.957+.016*broad,light=(style[0]??v[2])/100
 const crown=x=>.735+.028*v[4]/100-.074*x*x+.025*Math.cos(2.6*Math.PI*x)
 const floor=x=>.064+.058*x*x
 const depth=(x,y)=>cut+length*(.91+.05*point-.74*(.6*x*x+.4*x**4)-.46*(y-.39)**2+.09*tilt*(y-.5))
 const xyz=(x,y,d=0)=>[w*scale*x,lo+H*y,-depth(x,y)-d]
 function panel(k,m){
  const vertices=[],faces=[]
  out.push([k,m,vertices,faces])
  const put=p=>{vertices.push(...p.map(round));return vertices.length/3-1}
  function tri(i,j,l){
   const [a,b,c]=[i,j,l].map(n=>new T.Vector3().fromArray(vertices,n*3))
   const normal=b.sub(a).cross(c.sub(a))
   const center=new T.Vector3().fromArray(vertices,i*3)
   if(normal.dot(center.sub(new T.Vector3(0,round((lo+hi)/2),-round(cut))))<0)faces.push(i,l,j)
   else faces.push(i,j,l)
  }
  function grid(rows){
   let last
   for(const r of rows){
    const line=r.map(put)
    if(last)for(let i=1;i<line.length;i++){tri(last[i-1],last[i],line[i]);tri(last[i-1],line[i],line[i-1])}
    last=line
   }
  }
  function ribbon(sign,knots,d,steps=3){
   const cols=[]
   for(let i=1;i<knots.length;i++){
    const a=knots[i-1],b=knots[i]
    for(let j=i===1?0:1;j<=steps;j++){
     const [x,u,l]=a.map((n,k)=>n+(b[k]-n)*j/steps)
     cols.push([xyz(sign*x,u,d),xyz(sign*x,l,d)])
    }
   }
   grid(cols)
  }
  return {grid,ribbon}
 }
 const shell=panel('BumperFront','paint')
 const xs=Array.from({length:41},(_,i)=>(i-20)/20)
 const ts=[0,.16,.48,.78,1]
 const rim=(x,t,up)=>{
  const i=Math.abs(x)*10,j=Math.floor(i),ys=up?top:bottom
  const a=ys[j]+((ys[j+1]??ys[j])-ys[j])*(i-j)
  const y=up?crown(x):floor(x)
  const z=(cut-.008)*(1-t)+depth(x,y)*t
  const y0=up?Math.min(a,hi-H*(H/w>.78?.195:.33)*x**10):Math.min(a,lo+H*.08)
  const bulge=up?.008+.027*Math.exp(-((Math.abs(x)-.74)**2)/.012):-.012
  return [w*x*(1.004*(1-t)+scale*t+.009*Math.sin(t*Math.PI)),y0*(1-t)+(lo+H*y)*t+H*bulge*Math.sin(Math.PI*t),-z]
 }
 for(const up of [true,false])shell.grid(ts.map(t=>xs.map(x=>rim(x,t,up))))
 const bands=[0,.12,.34,.57,.79,1]
 for(const sign of [-1,1])shell.grid(ts.map(t=>bands.map(a=>{
  const p=rim(sign,t,false),q=rim(sign,t,true)
  const u=p.map((n,k)=>n+(q[k]-n)*a)
  u[0]+=sign*w*.012*Math.sin(a*Math.PI)*(1-t)
  u[2]+=(xyz(sign,floor(sign)*(1-a)+crown(sign)*a)[2]-((1-a)*p[2]+a*q[2]))*t
  return u
 })))
 shell.grid(bands.map(t=>xs.map(x=>xyz(x,floor(x)*(1-t)+crown(x)*t))))
 const trim=panel('BumperFront','graphite')
 trim.grid([.009,.018].map(t=>xs.map(x=>xyz(x,crown(x)-t,.001))))
 trim.grid([.024,.106].map(t=>xs.map(x=>xyz(x,t+.027*x*x,.006))))
 trim.grid([.001,.014].map(d=>xs.map(x=>xyz(x,.038+.027*x*x,d))))
 const grille=panel('Grille','dark'),fins=panel('Grille','graphite')
 const split=point<-.18,blade=!split&&point<.53
 const gap=(split?.421:blade?.33:.365)+.037*point,lip=(split?.348:blade?.49:.464)+.066*(style[2]??v[3])/100
 const span=Array.from({length:21},(_,i)=>i/10-1)
 const mouth=(u,y,d)=>xyz(u*(gap+.113*(1-y)),.117+y*(lip-.117)+.039*Math.abs(u)**4,d)
 grille.grid([0,.22,.5,.74,1].map(y=>span.map(u=>mouth(u,y,.003))))
 for(let j=-9;j<=9;j++){
  const u=j/10
  fins.grid([.025,.94].map(y=>[mouth(u-.009,y,.004),mouth(u+.009,y,.004)]))
 }
 if(!blade)for(let j=1;j<6;j++)fins.grid([j/6,j/6+.026].map(y=>span.map(u=>mouth(u,y,.005))))
 fins.grid([.963,1].map(y=>span.map(u=>mouth(u,y,.006))))
 for(const sign of [-1,1]){
  const lamp=panel(sign<0?'LampFL':'LampFR','lens'),led=panel(sign<0?'LampFL':'LampFR','led')
  const y=.57+.028*light
  if(split){
   grille.ribbon(sign,[[.004,.54,.463],[.298,.55,.428],[.52,.59,.43],[.71,.605,.545]],.004)
   lamp.ribbon(sign,[[.452,.6,.54],[.756,.621,.477],[.904,.562,.509]],.006)
   led.ribbon(sign,[[.466,.59,.564],[.736,.607,.571],[.90,.555,.53]],.009)
   led.ribbon(sign,[[.63,.54,.529],[.746,.547,.507],[.85,.545,.513]],.01)
  }else if(blade){
   lamp.ribbon(sign,[[.36,.61,.58],[.654,.643,.54],[.9,.595,.42],[.935,.58,.452]],.005)
   led.ribbon(sign,[[.384,.604,.582],[.662,.63,.599],[.91,.578,.55]],.008)
   led.ribbon(sign,[[.816,.557,.526],[.889,.565,.46],[.918,.565,.47]],.008)
  }else{
  lamp.ribbon(sign,[[.322,.604,.586],[.43,.628,.513],[.71,y+.061,y-.093],[.874,y+.055,y-.052],[.928,y+.041,y+.012]],.004)
  trim.ribbon(sign,[[.348,.603,.582],[.438,.601,.547],[.711,y+.018,y-.056],[.84,y+.029,y-.012]],.005)
  led.ribbon(sign,[[.352,.601,.593],[.456,.612,.58],[.726,y+.044,y+.012],[.872,y+.04,y+.017],[.907,y+.034,y+.03]],.006)
  for(let j=0;j<3;j++){
   const x=.565+j*.075
   led.ribbon(sign,[[x,y-.019,y-.039],[x+.045,y-.026,y-.059]],.006)
  }
  }
  const inset=.614+.026*(style[3]??v[6])/100
  grille.ribbon(sign,[[inset-.104,.137,.126],[inset,.418,.122],[.79,.444,.13],[.921,.452,.204],[.95,.391,.309]],.004)
  for(const a of [.181,.258,.335])fins.ribbon(sign,[[inset,a+.018,a],[.79,a+.041,a+.022],[.903,a+.061,a+.036]],.006)
  trim.ribbon(sign,[[.495,.123,.113],[inset-.024,.443,.389],[.798,.468,.447],[.918,.469,.454]],.006)
  trim.ribbon(sign,[[.554,.099,.046],[.848,.109,.064],[.976,.186,.129]],.012)
  const seam=Array.from({length:9},(_,i)=>i/8)
  trim.grid(seam.map(t=>[.485,.491].map(x=>{
   const p=rim(sign*(x+.093*(1-t)),t,true);p[1]+=.0012;return p
  })))
 }
 return {cut:round(cut),panels:out}
}
export function applyNose(car,b,kit,color){
 trim(car,b,kit.cut/10000)
 const palette={paint:color,graphite:0x42474e,dark:0x101217,lens:0x141923,led:0xe8fbff}
 for(const [role,finish,vertices,indices] of kit.panels){
  const geo=new T.BufferGeometry()
  geo.setAttribute('position',new T.Float32BufferAttribute(vertices.map(x=>x*b/10000),3))
  geo.setIndex(indices);geo.computeVertexNormals();geo.computeBoundingBox();geo.computeBoundingSphere()
  const mat=new T.MeshStandardMaterial({color:palette[finish],side:T.DoubleSide,roughness:.24,metalness:.48})
  if(finish==='led'){mat.emissive.setHex(0xcaf6ff);mat.emissiveIntensity=1.3}
  if(finish==='paint')mat.userData.paint=true
  const o=new T.Mesh(geo,mat)
  o.name=role+'_'+(1+Math.max(0,...car.children.filter(t=>t.name.startsWith(role+'_')).map(t=>Number(t.name.split('_').pop())||0)))
  o.userData.detail=true;o.userData.preview=true;car.add(o)
 }
}
