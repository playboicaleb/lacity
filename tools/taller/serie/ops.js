// Operaciones por pieza · formato «lacity-diseno-2».
// La IA (o el generador local) decide QUÉ cambiar en cada pieza; este archivo lo EJECUTA en el visor y
// ac/components.py lo repite igual en la nube al publicar. Cada operación se puede deshacer sola.
import * as T from './lib/three.js'

// [rugosidad, metal, color por defecto (null = conserva / pintura del coche)]
export const PRESETS={
 pintura:[.28,.35,null],pintura2:[.3,.3,null],metal:[.32,.9,'#8a8d91'],cromo:[.06,1,'#e6e7e8'],cromo_oscuro:[.12,1,'#3a3c40'],
 aluminio:[.28,.87,'#b8bcc2'],carbono:[.3,.25,'#1b1c1e'],cuero:[.62,0,'#3b2a20'],alcantara:[.92,0,'#2b2b2d'],
 plastico:[.7,0,'#1c1d1f'],plastico_brillo:[.18,0,'#0e0f10'],goma:[.85,0,'#151515'],satinado:[.39,.12,null],lacado:[.22,.34,null]
}
export const PATTERNS=['panal','barras','malla','lamas','diamante']
export const ACTIONS={
 material:'Cambia el material y el color',tapar:'Tapa un logo dentro de la textura',ocultar:'Quita un emblema pequeño',
 rejilla:'Nueva rejilla procedural',luz:'Firma de luz con color'
}
const HEX=/^#[0-9a-f]{6}$/i
const ZONES=['frente','trasera','lateral','techo','interior','ruedas','motor']
const num=(v,a,b)=>typeof v==='number'&&Number.isFinite(v)&&v>=a&&v<=b

// zona de cada pieza en el marco del coche (X derecha, Y arriba, Z atrás; origen entre ejes)
export function zoneOf(r,check){
 if(/^(Interior|Steering)$/.test(r.role))return 'interior'
 if(/^(FL|FR|RL|RR|Brake)$/.test(r.role))return 'ruedas'
 if(/^(Engine)$/.test(r.role))return 'motor'
 if(!check?.transform)return 'lateral'
 const c=r.box.getCenter(new T.Vector3()).applyMatrix4(check.transform),half=(check.size?.z||10)/2
 if(c.z<-.55*half)return 'frente'
 if(c.z>.55*half)return 'trasera'
 if(c.y>.72*(check.size?.y||4)/2&&/^(Roof|Body|Glass)$/.test(r.role))return 'techo'
 return 'lateral'
}
export function small(r,check){
 const s=r.box.getSize(new T.Vector3()),car=check?.live?.reduce((b,x)=>b.union(x.box),new T.Box3()).getSize(new T.Vector3())
 const len=car?Math.max(car.x,car.z):Infinity
 return Math.max(s.x,s.y,s.z)<.09*len&&r.tri<6000
}
function single(r){
 const m=r.o.material
 return !Array.isArray(m)&&m?.isMeshStandardMaterial
}
// Valida una operación contra el coche abierto. Devuelve la operación limpia o lanza el motivo.
// Acepta también el formato anterior de acabados {path, finish, color, rect}.
export function normalize(rows,raw,ids,check){
 if(!raw||typeof raw!=='object')throw Error('Operación vacía')
 let op={...raw}
 if(!op.accion&&op.finish){
  op=op.finish==='cubrir'||op.finish==='sello'?{accion:'tapar',path:op.path,rect:op.rect,color:op.color,modo:op.finish==='sello'?'emblema':'color'}:{accion:'material',path:op.path,preset:op.finish,color:op.color}
 }
 const path=op.path||ids?.[op.pieza]||op.pieza
 const r=rows.filter(x=>x.path===path)
 if(r.length!==1)throw Error('Pieza desconocida: '+(op.pieza||path))
 const row=r[0],out={accion:op.accion,path,zona:ZONES.includes(op.zona)?op.zona:zoneOf(row,check),motivo:String(op.motivo||'').slice(0,160)}
 if(row.role==='Off')throw Error('La pieza está quitada: '+row.name)
 if(op.color!=null&&!HEX.test(op.color))throw Error('Color inválido en '+row.name)
 if(op.color)out.color=op.color.toLowerCase()
 const m=row.base
 switch(op.accion){
 case 'material':
  if(!Object.hasOwn(PRESETS,op.preset))throw Error('Material desconocido: '+op.preset)
  if(!single(row))throw Error(row.name+' tiene varios materiales: sepáralo en Blender')
  if(m.transparent&&!/^pintura/.test(op.preset)&&m.opacity<.98)throw Error(row.name+' es transparente: usa luz o déjalo')
  out.preset=op.preset;break
 case 'tapar':
  if(!m?.map?.image)throw Error(row.name+' no tiene textura para tapar')
  if(!Array.isArray(op.rect)||op.rect.length!==4||!op.rect.every(v=>num(v,0,1))||op.rect[2]<=op.rect[0]||op.rect[3]<=op.rect[1])throw Error('Rectángulo inválido en '+row.name)
  out.rect=op.rect.map(v=>Math.round(v*1e4)/1e4);out.modo=op.modo==='emblema'?'emblema':'color';break
 case 'ocultar':
  if(!small(row,check))throw Error(row.name+' es demasiado grande para quitarla: tapa solo el logo');break
 case 'rejilla':
  if(!single(row))throw Error(row.name+' tiene varios materiales');
  if(!PATTERNS.includes(op.patron))throw Error('Patrón de rejilla desconocido: '+op.patron)
  out.patron=op.patron;out.celdas=Math.round(num(op.celdas,4,80)?op.celdas:22);break
 case 'luz':
  if(!single(row)||m.transmission||m.opacity<.6)throw Error(row.name+' es un cristal: aplica la luz al reflector de dentro')
  out.color??='#fff4e0';out.intensidad=num(op.intensidad,0,1)?Math.round(op.intensidad*100)/100:.8;break
 default:throw Error('Acción desconocida: '+op.accion)
 }
 return out
}

// ------------------------------------------------------------------ texturas procedurales
const rgb=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16))
export function patternPixel(p,u,v,n){
 // 1 = hueco oscuro, 0 = barra con color. Mismo cálculo en components.py.
 const x=u*n,y=v*n*.5
 if(p==='barras')return (y%1)<.62?1:0
 if(p==='lamas')return (x%1)<.7?1:0
 if(p==='malla'){const a=x%1,b=(y*2)%1;return a>.18&&b>.18?1:0}
 if(p==='diamante'){const a=Math.abs(((x+y)%1)-.5),b=Math.abs(((x-y+100)%1)-.5);return a>.08&&b>.08?1:0}
 // panal
 const yy=y*1.1547,row=Math.floor(yy),xx=x+(row%2)*.5,cx=xx%1-.5,cy=yy%1-.5
 return Math.max(Math.abs(cx)*1.1547+Math.abs(cy)*.5,Math.abs(cy))<.42?1:0
}
function patternCanvas(p,n,color){
 const S=512,c=document.createElement('canvas');c.width=c.height=S
 const ctx=c.getContext('2d'),img=ctx.createImageData(S,S),[r,g,b]=rgb(color)
 for(let j=0;j<S;j++)for(let i=0;i<S;i++){
  const hole=patternPixel(p,i/S,j/S,n),k=(j*S+i)*4
  img.data[k]=hole?10:r;img.data[k+1]=hole?10:g;img.data[k+2]=hole?11:b;img.data[k+3]=255
 }
 ctx.putImageData(img,0,0);return c
}
// UV plana: los dos lados más largos de la pieza (u = el más largo). Igual en la nube.
export function planarUV(geo){
 geo.computeBoundingBox()
 const b=geo.boundingBox,s=b.getSize(new T.Vector3()).toArray(),ax=[0,1,2].sort((i,j)=>s[j]-s[i]),p=geo.attributes.position
 const uv=new Float32Array(p.count*2),min=b.min.toArray()
 for(let i=0;i<p.count;i++){
  const v=[p.getX(i),p.getY(i),p.getZ(i)]
  uv[i*2]=(v[ax[0]]-min[ax[0]])/(s[ax[0]]||1);uv[i*2+1]=(v[ax[1]]-min[ax[1]])/(s[ax[0]]||1)
 }
 const g=geo.clone();g.setAttribute('uv',new T.BufferAttribute(uv,2));return g
}
// Relleno de logo: mezcla los colores del borde (no un parche plano). Mismo cálculo en la nube.
function fillRect(ctx,l,t,w,h){
 const C=ctx.canvas,x0=Math.max(0,l-2),y0=Math.max(0,t-2),W=Math.min(C.width,l+w+2)-x0,H=Math.min(C.height,t+h+2)-y0
 const d=ctx.getImageData(x0,y0,W,H).data,ox=l-x0,oy=t-y0,px=(x,y)=>{const k=(Math.min(H-1,Math.max(0,y))*W+Math.min(W-1,Math.max(0,x)))*4;return [d[k],d[k+1],d[k+2]]}
 const out=ctx.createImageData(w,h)
 for(let y=0;y<h;y++)for(let x=0;x<w;x++){
  const fx=(x+.5)/w,fy=(y+.5)/h,L=px(0,y+oy),R=px(W-1,y+oy),Tp=px(x+ox,0),B=px(x+ox,H-1),k=(y*w+x)*4
  for(let c=0;c<3;c++)out.data[k+c]=((L[c]*(1-fx)+R[c]*fx)+(Tp[c]*(1-fy)+B[c]*fy))/2
  out.data[k+3]=255
 }
 ctx.putImageData(out,l,t)
}
export function emblem(ctx,l,t,w,h,color){
 // emblema LaCity: anillo con dos trazos inclinados (ficticio, sin marcas reales)
 const s=Math.min(w,h),cx=l+w/2,cy=t+h/2
 ctx.save();ctx.strokeStyle=ctx.fillStyle=color||'#e8e8e8';ctx.lineWidth=Math.max(1,s*.08)
 ctx.beginPath();ctx.arc(cx,cy,s*.42,0,Math.PI*2);ctx.stroke()
 for(const dx of [-.16,.08]){ctx.beginPath();ctx.moveTo(cx+(dx-.06)*s,cy+.24*s);ctx.lineTo(cx+(dx+.1)*s,cy-.24*s);ctx.lineTo(cx+(dx+.2)*s,cy-.24*s);ctx.lineTo(cx+(dx+.04)*s,cy+.24*s);ctx.fill()}
 ctx.restore()
}

// Construye el material (y la geometría) de una pieza a partir del original y sus operaciones activas.
export function build(r,ops,paint='#888888'){
 let m=r.base.clone(),geo=null,hidden=false,canvas=null,ctx=null
 const texture=()=>{
  if(canvas)return
  const img=r.base.map.image;canvas=document.createElement('canvas');canvas.width=img.width;canvas.height=img.height
  ctx=canvas.getContext('2d',{willReadFrequently:true});ctx.drawImage(img,0,0)
 }
 for(const op of ops){
  if(op.accion==='ocultar')hidden=true
  else if(op.accion==='material'){
   const [rough,metal,def]=PRESETS[op.preset]
   if(/^pintura/.test(op.preset)){m.userData={...m.userData,paint:true};m.color.set(op.color||paint)}
   else{m.userData={...m.userData,paint:false};m.color.set(op.color||def||'#'+m.color.getHexString());m.map=m.normalMap=m.aoMap=m.emissiveMap=null}
   m.roughness=rough;m.metalness=metal;m.roughnessMap=m.metalnessMap=null
   if(op.preset==='carbono'){m.map=new T.CanvasTexture(patternCanvas('diamante',40,'#2a2b2e'));m.map.colorSpace=T.SRGBColorSpace;m.color.set('#ffffff');geo??=planarUV(r.o.geometry)}
  }else if(op.accion==='tapar'){
   texture()
   const [l,t,rr,b]=op.rect.map((v,i)=>Math.round(v*(i%2?canvas.height:canvas.width)))
   // rectángulo en coordenadas de imagen desde arriba (la nube usa data[::-1], igual)
   const top=t,h=Math.max(1,b-t),w=Math.max(1,rr-l)
   fillRect(ctx,l,top,w,h)
   if(op.modo==='emblema')emblem(ctx,l,top,w,h,op.color)
   else if(op.color){ctx.fillStyle=op.color;ctx.globalAlpha=.85;ctx.fillRect(l,top,w,h);ctx.globalAlpha=1}
  }else if(op.accion==='rejilla'){
   geo=planarUV(r.o.geometry);m.map=new T.CanvasTexture(patternCanvas(op.patron,op.celdas,op.color||'#202224'));m.map.colorSpace=T.SRGBColorSpace
   m.color.set('#ffffff');m.roughness=.45;m.metalness=.6;m.roughnessMap=m.metalnessMap=null;m.normalMap=null
  }else if(op.accion==='luz'){
   m.emissive=new T.Color(op.color);m.emissiveIntensity=1.4*op.intensidad;m.color.set(op.color);m.map=null;m.roughness=.2
  }
 }
 if(canvas){m.map=r.base.map.clone();m.map.source=new r.base.map.source.constructor(canvas);m.map.needsUpdate=true}
 return {m,geo,hidden}
}
