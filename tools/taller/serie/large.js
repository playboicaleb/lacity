// Leer el directorio central y solo los miembros elegidos desde File/Blob.
const MB=1048576
export function checkSize(size,zip=false){
 const limit=zip?1024:384
 if(size>limit*MB)throw Error('Máximo '+limit+' MB para '+(zip?'el ZIP.':'el modelo. Prueba un LOD más ligero.'))
}
const crcTable=Uint32Array.from({length:256},(_,i)=>{
 for(let b=0;b<8;b++)i=i&1?0xedb88320^(i>>>1):i>>>1
 return i
})
export async function openZip(file){
 checkSize(file.size,true)
 const bad=()=>{throw Error('ZIP dañado o incompatible. Usa un ZIP normal sin contraseña.')}
 async function view(start,len){
  if(start<0||start+len>file.size)bad()
  return new DataView(await file.slice(start,start+len).arrayBuffer())
 }
 const len=Math.min(65557,file.size),tail=await view(file.size-len,len)
 let p=len-22
 while(p>=0&&(tail.getUint32(p,true)!==0x06054b50||p+22+tail.getUint16(p+20,true)!==len))p--
 if(p<0||tail.getUint32(p+4,true))bad()
 const count=tail.getUint16(p+10,true),size=tail.getUint32(p+12,true),offset=tail.getUint32(p+16,true)
 if(size>16*MB||count>40000||offset+size>file.size-len+p)bad()
 const dir=await view(offset,size),entries=new Map(),models=[],skins=new Set(),decoder=new TextDecoder()
 const u=i=>dir.getUint32(i,true),s=i=>dir.getUint16(i,true)
 p=0
 for(let i=0;i<count;i++){
  if(p+46>size||u(p)!==0x02014b50)bad()
  const end=p+46+s(p+28)+s(p+30)+s(p+32)
  if(end>size)bad()
  const name=decoder.decode(new Uint8Array(dir.buffer,p+46,s(p+28)))
  const e={name,size:u(p+24),compressed:u(p+20),start:u(p+42),method:s(p+10),crc:u(p+16),flags:s(p+8)}
  p=end
  if(name.startsWith('__MACOSX/')||name.endsWith('/'))continue
  if(entries.has(name))bad()
  entries.set(name,e)
  if(/\.(kn5|glb|obj)$/i.test(name))models.push(e)
  const sk=('/'+name).match(/\/skins\/([^/]+)\/[^/]+\.dds$/i)
  if(sk){e.skin=sk[1];skins.add(e.skin)}
 }
 if(!models.length)throw Error('El ZIP debe contener GLB, OBJ o KN5.')
 models.sort((a,b)=>b.size-a.size)
 async function extract(e){
  const h=await view(e.start,30)
  if(h.getUint32(0,true)!==0x04034b50||(e.flags&1)||![0,8].includes(e.method))bad()
  const start=e.start+30+h.getUint16(26,true)+h.getUint16(28,true)
  if(start+e.compressed>offset)bad()
  const blob=file.slice(start,start+e.compressed)
  let stream=blob.stream()
  if(e.method===8)stream=stream.pipeThrough(new DecompressionStream('deflate-raw'))
  const reader=stream.getReader(),out=new Uint8Array(e.size)
  let pos=0,crc=-1
  for(;;){
   const {done,value}=await reader.read()
   if(done)break
   if(pos+value.length>out.length){await reader.cancel();bad()}
   out.set(value,pos);pos+=value.length
   for(let i=0;i<value.length;i++)crc=crcTable[(crc^value[i])&255]^(crc>>>8)
  }
  if(pos!==out.length||(~crc>>>0)!==e.crc)bad()
  return out
 }
 const colors=[...skins].sort()
 return {models,skins:colors,async read(name,choice){
  const model=models.find(e=>e.name===name)
  if(!model)bad()
  checkSize(model.size)
  const chosen=skins.has(choice)?choice:colors[0],skin=new Map(),paint=new Set()
  let ui=null,total=0
  for(const e of entries.values()){
   const isSkin=e.skin&&e.skin===chosen
   if(!isSkin&&!/(^|\/)(ui\/ui_car\.json|extension\/ext_config\.ini)$/i.test(e.name))continue
   total+=e.size
   if(total>128*MB||(!isSkin&&e.size>4*MB))throw Error('Texturas o ficha demasiado grandes. Prueba otra pintura.')
   const bytes=await extract(e)
   if(isSkin)skin.set(e.name.split('/').pop().toLowerCase(),bytes)
   else if(/\.json$/i.test(e.name)){try{ui=JSON.parse(decoder.decode(bytes).replace(/[\u0000-\u001f]+/g,' '))}catch{}}
   else for(const m of decoder.decode(bytes).matchAll(/^\s*CarPaintMaterial\s*=\s*([^;\r\n]+)/gmi))m[1].split(',').map(x=>x.trim()).filter(Boolean).forEach(x=>paint.add(x))
  }
  const out=(await extract(model)).buffer
  out.extra={skin,paint,ui,skinName:chosen||'',skins:colors}
  return out
 }}
}
