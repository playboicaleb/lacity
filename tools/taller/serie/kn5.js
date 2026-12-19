// Subconjunto estático del formato KN5 v5/v6. Estructura contrastada con
// https://github.com/gro-ove/actools/blob/master/AcTools/Kn5File/Kn5Writer.cs
import * as T from './lib/three.js'
import {DDSLoader} from './lib/DDSLoader.js'

function decode(bytes,max,budget){
 if(bytes.length<128||new DataView(bytes.buffer,bytes.byteOffset).getUint32(0,true)!==0x20534444)return
 const input=bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.length)
 const hdr=new DataView(input)
 const code=hdr.getUint32(84,true)
 if(code===0x32545844)hdr.setUint32(84,0x33545844,true) // DXT2 usa bloques DXT3 premultiplicados
 if(!code&&(hdr.getUint32(88,true)!==32||hdr.getUint32(92,true)!==0xff0000))return
 const d=new DDSLoader().parse(input,true)
 const level=d.mipmaps.find(m=>Math.max(m.width,m.height)<=max&&m.width>=4&&m.height>=4)||d.mipmaps.find(m=>Math.max(m.width,m.height)<=max)||d.mipmaps[d.mipmaps.length-1]
 if(!level||![T.RGB_S3TC_DXT1_Format,T.RGBA_S3TC_DXT3_Format,T.RGBA_S3TC_DXT5_Format,T.RGBAFormat].includes(d.format))return
 const {width:w,height:h,data:b}=level
 if(budget){if(w*h*4>budget.left)return;budget.left-=w*h*4}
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
 if(code===0x32545844)for(let i=0;i<pixels.length;i+=4){
  const alpha=pixels[i+3]
  if(alpha)for(let j=i;j<i+3;j++)pixels[j]*=255/alpha
 }
 return {pixels,w,h}
}
// color medio de una textura pequeña (txDetail de AC: cuero, plástico, pintura del skin)
function average(bytes){
 let d;try{d=decode(bytes,64)}catch{}
 if(!d)return raw(bytes)
 const sum=[0,0,0],n=d.w*d.h
 for(let i=0;i<n;i++)for(let k=0;k<3;k++)sum[k]+=d.pixels[i*4+k]
 return sum.map(v=>v/n/255)
}
// DDS sin comprimir que el lector de three.js no admite (p. ej. L8A8 de 16 bits): media por máscaras
function raw(bytes){
 if(bytes.length<132)return
 const v=new DataView(bytes.buffer,bytes.byteOffset,bytes.length)
 if(v.getUint32(0,true)!==0x20534444||v.getUint32(84,true))return
 const h=v.getUint32(12,true),w=v.getUint32(16,true),bits=v.getUint32(88,true),bpp=bits/8
 const masks=[92,96,100].map(o=>v.getUint32(o,true))
 if(!w||!h||![1,2,3,4].includes(bpp)||!masks[0])return
 const n=w*h,step=Math.max(1,Math.floor(n/4096)),sum=[0,0,0];let k=0
 for(let i=0;i<n;i+=step){
 const o=128+i*bpp;if(o+bpp>bytes.length)break
 let x=0;for(let j=0;j<bpp;j++)x+=bytes[o+j]*2**(8*j)
 const ch=masks.map(m=>{if(!m)return null;const shift=Math.log2(m&-m);return ((x/2**shift)%(m/2**shift+1))/(m/2**shift)})
 for(let c=0;c<3;c++)sum[c]+=ch[c]??ch[0]
 k++
 }
 return k?sum.map(t=>t/k):undefined
}
function diffuse(bytes,budget,opaque){
 const d=decode(bytes,1024,budget)
 if(!d)return
 const {pixels,w,h}=d
 // en AC el alfa de txDiffuse suele ser una máscara (brillo, mezcla del color): en piezas opacas
 // se descarta, o el lienzo (premultiplicado) borraría el color y todo saldría negro
 if(opaque)for(let i=3;i<pixels.length;i+=4)pixels[i]=255
 const canvas=document.createElement('canvas');canvas.width=w;canvas.height=h
 canvas.getContext('2d').putImageData(new ImageData(pixels,w,h),0,0)
 const tex=new T.CanvasTexture(canvas);tex.colorSpace=T.SRGBColorSpace;tex.flipY=false
 tex.wrapS=tex.wrapT=T.RepeatWrapping
 return tex
}
// extra.skin: texturas de skins/<nombre>/ del ZIP (sustituyen a las del KN5)
export function paintMaterial(name,shader='',configured=new Set()){
 const key=name.trim().toLowerCase()
 return [...configured].some(x=>x.trim().toLowerCase()===key)||
  /car[ _.-]*paint|body[ _.-]*paint|^(?:paint|extbody|body|bodywork|carrozzeria|car[ _.-]*body)(?:[ _.-]*\d+)?$/i.test(key)||/carpaint/i.test(shader)
}
// extra.paint: materiales de pintura (CarPaintMaterial de extension/ext_config.ini)
async function bitmap(bytes,budget,opaque){
 if(bytes.length<26||bytes[0]!==137||bytes[1]!==80||bytes[2]!==78||bytes[3]!==71)return
 const header=new DataView(bytes.buffer,bytes.byteOffset,bytes.byteLength)
 const w=header.getUint32(16),h=header.getUint32(20)
 if(!w||!h||w*h>16777216)return
 const k=Math.min(1,1024/Math.max(w,h),Math.sqrt(budget.left/(4*w*h)))
 const width=Math.floor(w*k),height=Math.floor(h*k)
 if(Math.min(width,height)<4)return
 const img=await createImageBitmap(new Blob([bytes],{type:'image/png'}),{resizeWidth:width,resizeHeight:height,premultiplyAlpha:'none'})
 const canvas=document.createElement('canvas');canvas.width=width;canvas.height=height
 canvas.getContext('2d').drawImage(img,0,0,width,height);img.close()
 budget.left-=width*height*4
 const tex=new T.CanvasTexture(canvas);tex.colorSpace=T.SRGBColorSpace;tex.flipY=false
 tex.wrapS=tex.wrapT=T.RepeatWrapping
 return tex
}
export async function readKN5(buffer,extra={}){
 const skin=extra.skin||new Map(),paintSet=extra.paint||new Set()
 const tex=file=>skin.get(file.toLowerCase())||textures.get(file)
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
 let paintColor
 for(let i=count(4096);i--;){
  const name=str(),shader=str(),blend=u8(),cut=u8();take(4)
  for(let j=count(1024);j--;){str();take(40)}
  const slots={}
  for(let j=count(512);j--;){let slot=str();take(4);slots[slot]=str()}
  const key=slots.txDiffuse||''
  const glass=/glass|window|windscreen|windshield/i.test(shader+' '+name)||blend===1
  const paint=!glass&&paintMaterial(name,shader,paintSet)
  const m=new T.MeshStandardMaterial({name,color:paint?0xc48b36:glass?0x1b2228:0x555961,side:T.DoubleSide,roughness:paint?.22:.57,metalness:paint?.45:.12,transparent:glass||blend>0,opacity:glass?.45:1,alphaTest:cut?.45:0})
  m.userData.slots=Object.values(slots);m.userData.paint=paint;m.userData.glass=glass
  if(key&&!glass){
   const opaque=!blend&&!cut,id=key+(opaque?'':'#alfa')
   if(!maps.has(id)){let t;try{if(tex(key))t=await bitmap(tex(key),budget,opaque)||diffuse(tex(key),budget,opaque)}catch{}maps.set(id,t);if(!t)missing++}
   if(maps.get(id)){m.map=maps.get(id);m.map.name=key;m.color.set(0xffffff)}
  }
  // ksPerPixelMultiMap: txDiffuse es la oclusión en gris y txDetail el color
  const det=slots.txDetail
  if(det&&det!==key&&/multimap/i.test(shader)&&tex(det)){
   const c=average(tex(det))
   if(c){if(paint)paintColor??=c;else m.color.setRGB(c[0],c[1],c[2],T.SRGBColorSpace)}
  }
  materials.push(m)
 }
 if(paintColor)for(const m of materials)if(m.userData.paint)m.color.setRGB(paintColor[0],paintColor[1],paintColor[2],T.SRGBColorSpace)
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
 root.userData.skinName=extra.skinName||''
 root.userData.notice='KN5 estático · '+missing+' texturas difusas sin convertir. Revisa pintura, normales y transparencias. Se excluyen las mallas con esqueleto.'
 return root
}
