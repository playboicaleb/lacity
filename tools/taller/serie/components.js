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
 return ops.map(({path,color,finish})=>{
  const matches=rows.filter(r=>r.path===path)
  if(matches.length!==1||!path||ids.has(path))throw Error('Ruta ausente o ambigua: '+path)
  ids.add(path)
  const m=matches[0].o.material
  if(Array.isArray(m)||!m.isMeshStandardMaterial||m.userData.paint||m.transparent||m.alphaTest||m.transmission)
   throw Error('Separa esta pieza opaca en Blender o usa Pintura: '+path)
  if(!Object.hasOwn(finishes,finish)||!/^#[0-9a-f]{6}$/i.test(color))throw Error('Acabado o color inválido')
  return {path,color,finish}
 })
}
export function coat(base,{color,finish}){
 const m=base.clone()
 m.color.set(color);m.map=m.roughnessMap=m.metalnessMap=null
 ;[m.roughness,m.metalness]=finishes[finish]
 return m
}
