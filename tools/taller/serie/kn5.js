// Subconjunto estático del formato KN5 v5/v6. Estructura contrastada con
// https://github.com/gro-ove/actools/blob/master/AcTools/Kn5File/Kn5Writer.cs
import * as T from './lib/three.js'
import {DDSLoader} from './lib/DDSLoader.js'

function diffuse(bytes, budget){
 if(bytes.length<128||new DataView(bytes.buffer,bytes.byteOffset).getUint32(0,true)!==0x20534444)return
 const d=new DDSLoader().parse(bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.length),true)
 const level=d.mipmaps.find(m=>Math.max(m.width,m.height)<=1024)
 if(!level||![T.RGB_S3TC_DXT1_Format,T.RGBA_S3TC_DXT3_Format,T.RGBA_S3TC_DXT5_Format,T.RGBAFormat].includes(d.format))return
 const {width:w,height:h,data:b}=level
 if(w*h*4>budget.left) return
 budget.left-=w*h*4
 const pixels=new Uint8ClampedArray(w*h*4)
 const rgb=n=>[(n>>11)*255/31,((n>>5)&63)*255/63,(n&31)*255/31]
 if(d.format===T.RGBAFormat)pixels.set(b)
 else{
  const d1=d.format===T.RGB_S3TC_DXT1_Format,d3=d.format===T.RGBA_S3TC_DXT3_Format
  let k=0
  for(let y=0;y<h;y+=4)for(let x=0;x<w;x+=4){
   const p=k+(d1?0:8),a=b[p]+256*b[p+1],c=b[p+2]+256*b[p+3]
   const colors=[rgb(a),rgb(c)],half=d1&&a<=c
   for(let f of half?[.5,0]:[1/3,2/3])colors.push(colors[0].map((v,i)=>v*(1-f)+colors[1][i]*f))
   const alpha=[b[k],b[k+1]],limit=alpha[0]>alpha[1]?7:5
   if(!d1&&!d3){for(let i=1;i<limit;i++)alpha.push(((limit-i)*alpha[0]+i*alpha[1])/limit);alpha.push(0,255)}
   for(let i=0;i<16;i++){
    let X=x+i%4,Y=y+(i>>2)
    if(X>=w||Y>=h)continue
    let j=(b[p+4+(i>>2)]>>(2*(i%4)))&3,t=(Y*w+X)*4,s=k+2+Math.floor(i*3/8)
    pixels.set(colors[j],t)
    pixels[t+3]=d1?(half&&j===3?0:255):d3?((b[k+(i>>1)]>>(4*(i%2)))&15)*17:alpha[((b[s]+256*b[s+1])>>(3*i%8))&7]
   }
   k+=d1?8:16
  }
 }
 const canvas=document.createElement('canvas');canvas.width=w;canvas.height=h
 canvas.getContext('2d').putImageData(new ImageData(pixels,w,h),0,0)
 const tex=new T.CanvasTexture(canvas);tex.colorSpace=T.SRGBColorSpace;tex.flipY=false
 tex.wrapS=tex.wrapT=T.RepeatWrapping
 return tex
}
export function readKN5(buffer){
 const data=new DataView(buffer),decoder=new TextDecoder(),textures=new Map(),materials=[],maps=new Map(),budget={left:48*1024*1024}
 let pos=0,nodes=0,vertices=0,missing=0
 function take(n){if(n<0||pos+n>data.byteLength)throw Error('KN5 incompleto o con estructura no compatible.');pos+=n;return pos-n}
 const u8=()=>data.getUint8(take(1)),u32=()=>data.getUint32(take(4),true),f=()=>data.getFloat32(take(4),true)
 function count(max){let n=u32();if(n>max)throw Error('Este KN5 supera los límites móviles o no es compatible.');return n}
 function str(n=count(65536)){return decoder.decode(new Uint8Array(buffer,take(n),n))}
 if(str(6)!=='sc6969')throw Error('Se necesita un KN5 abierto, sin cifrado, o un GLB del autor.')
 const v=u32()
 if(v!==5&&v!==6)throw Error('Solo se admiten KN5 v5 y v6 sin cifrar.')
 if(v===6)take(4)
 for(let i=count(4096);i--;){take(4);let name=str(),size=u32();textures.set(name,new Uint8Array(buffer,take(size),size))}
 for(let i=count(4096);i--;){
  const name=str(),shader=str(),blend=u8(),cut=u8();take(4)
  for(let j=count(1024);j--;){str();take(40)}
  let key=''
  for(let j=count(512);j--;){let slot=str();take(4);let file=str();if(slot==='txDiffuse')key=file}
  const glass=/glass|window|windscreen/i.test(shader+' '+name),paint=/paint|carpaint/i.test(shader+' '+name)
  const m=new T.MeshStandardMaterial({name,color:paint?0xc48b36:glass?0x678494:0x555961,side:T.DoubleSide,roughness:paint?.22:.57,metalness:paint?.52:.12,transparent:glass||blend>0,opacity:glass?.32:1,alphaTest:cut?.45:0})
  if(key){
   if(!maps.has(key)){let tex;try{if(textures.has(key))tex=diffuse(textures.get(key),budget)}catch{}maps.set(key,tex);if(!tex)missing++}
   if(maps.get(key)){m.map=maps.get(key);m.color.set(0xffffff)}
  }
  materials.push(m)
 }
 function node(depth){
  if(depth>96||++nodes>18000)throw Error('Jerarquía demasiado grande.')
  const kind=u32(),name=str(),children=count(18000),active=u8()
  let obj
  if(kind===1){
   obj=new T.Group();obj.matrix.fromArray(Array.from({length:16},f));obj.matrixAutoUpdate=false
  }else if(kind===2||kind===3){
   u8();const visible=u8();u8()
   if(kind===3)for(let j=count(4096);j--;){str();take(64)}
   let n=count(1000000);vertices+=n
   if(vertices>1500000)throw Error('Demasiados vértices. Prueba un LOD más ligero.')
   const xyz=new Float32Array(n*3),normal=new Float32Array(n*3),uv=new Float32Array(n*2)
   for(let j=0;j<n;j++){
    for(let k=0;k<3;k++)xyz[j*3+k]=f()
    for(let k=0;k<3;k++)normal[j*3+k]=f()
    uv[j*2]=f();uv[j*2+1]=f();take(kind===3?44:12)
   }
   const nidx=count(6000000),indices=new Uint16Array(nidx)
   for(let k=0;k<nidx;k++){indices[k]=data.getUint16(take(2),true);if(indices[k]>=n)throw Error('Índices KN5 inválidos.')}
   const mat=materials[u32()]||new T.MeshStandardMaterial({side:T.DoubleSide})
   take(4);take(kind===2?24:8)
   const render=kind===2?u8():1,geo=new T.BufferGeometry()
   for(let [k,arr,size] of [['position',xyz,3],['normal',normal,3],['uv',uv,2]])geo.setAttribute(k,new T.BufferAttribute(arr,size))
   geo.setIndex(new T.BufferAttribute(indices,1))
   obj=new T.Mesh(geo,mat)
   obj.userData.omit=!visible||!render||kind===3
  }else throw Error('Nodo KN5 desconocido. Pide al autor una versión GLB.')
  obj.name=name;obj.userData.omit ||= !active
  for(let j=0;j<children;j++)obj.add(node(depth+1))
  return obj
 }
 const root=node(0)
 root.userData.notice='KN5 estático · '+missing+' texturas difusas sin convertir. Revisa pintura, normales y transparencias. Se excluyen las mallas con esqueleto.'
 return root
}
