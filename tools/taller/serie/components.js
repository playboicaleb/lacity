// A finish replaces the base texture only on an explicitly selected mesh.
export const finishes={
 cuero:[.62,0],satinado:[.39,.12],aluminio:[.28,.87],goma:[.8,0],lacado:[.22,.34]
}
export function candidates(r){
 const s=[r.name,...[r.o.material].flat().flatMap(m=>[m.name,...(m.userData.slots||[]),m.map?.name,m.normalMap?.name])].join(' ')
 return /bugatti|lamborghini|chiron|urus|badge|emblem|logo|insign|brand|bull|crest|pur.?sport|monogram/i.test(s)
}
export function operations(rows,ops){
 if(!Array.isArray(ops)||ops.length>128)throw Error('Se esperan hasta 128 acabados')
 const ids=new Set()
 return ops.map(({path,color,finish,rect})=>{
  const matches=rows.filter(r=>r.path===path)
  if(matches.length!==1||!path||ids.has(path))throw Error('Ruta ausente o ambigua: '+path)
  ids.add(path)
  const m=matches[0].o.material
  if(Array.isArray(m)||!m.isMeshStandardMaterial||m.userData.paint||m.userData.glass||m.transmission)
   throw Error('Separa esta pieza opaca en Blender o usa Pintura: '+path)
  if(finish==='cubrir'||finish==='sello'){
   if(!m.map?.image||!Array.isArray(rect)||rect.length!==4||rect.some(v=>!Number.isFinite(v)||v<0||v>1)||rect[2]<=rect[0]||rect[3]<=rect[1]||!/^#[0-9a-f]{6}$/i.test(color))throw Error('Selecciona un rectángulo del mapa base')
   return {path,color,finish,rect}
  }
  if(m.transparent||m.alphaTest)throw Error("Conserva la transparencia editando solo una zona del mapa")
  if(!Object.hasOwn(finishes,finish)||!/^#[0-9a-f]{6}$/i.test(color))throw Error('Acabado o color inválido')
  return {path,color,finish}
 })
}
export function coat(base,{color,finish,rect}){
 const m=base.clone()
 if(rect){
  const img=base.map.image,c=document.createElement('canvas')
  c.width=img.width;c.height=img.height
  const ctx=c.getContext('2d')
  ctx.drawImage(img,0,0)
  const [l,t,r,b]=rect.map((v,i)=>Math.round(v*(i%2?c.height:c.width)))
  ctx.fillStyle=color;ctx.fillRect(l,t,r-l,b-t)
  if(finish==='sello'){
   ctx.translate(l,t);ctx.scale(r-l,b-t);ctx.fillStyle='#eeeeee'
   for(const x of [.16,.47]){
    ctx.beginPath();ctx.moveTo(x,.8);ctx.lineTo(x+.22,.2)
    ctx.lineTo(x+.37,.2);ctx.lineTo(x+.15,.8);ctx.fill()
   }
  }
  m.map=base.map.clone()
  // Texture.clone shares its Source. Never update the imported image.
  m.map.source=new base.map.source.constructor(c)
  m.map.needsUpdate=true
  return m
 }
 m.color.set(color);m.map=m.roughnessMap=m.metalnessMap=null
 ;[m.roughness,m.metalness]=finishes[finish]
 return m
}
