// Ocho parámetros por extremo. Coordenadas expresadas en batallas.
export function valid(v){
 return Array.isArray(v)&&v.length===16&&v.every(n=>Number.isInteger(n)&&Math.abs(n)<=100)&&v.some(n=>Math.abs(n)>=1)
}
export function parsePlans(text,key){
 const lines=text.trim().split(/\r?\n/).filter(x=>/^LC[12]\|/.test(x.trim()))
 if(!lines.length||lines.length>3)throw Error('Pega las líneas LC2 o LC1 de la respuesta, hasta tres.')
 const plans=lines.map(line=>{
  const [version,id,name,nums,...extra]=line.trim().split('|'),values=nums?.split(',')||[]
  const numbers=values.map(Number),v=numbers.slice(0,16)
  if(values.length!==(version==='LC2'?24:16)||numbers.some(n=>!Number.isInteger(n)||Math.abs(n)>100))throw Error('Revisa la cantidad y el rango de los parámetros.')
  if(id!==key)throw Error('La respuesta es de otro montaje. Copia la solicitud de este carro.')
  if(extra.length||!name?.trim()||name.length>36||!valid(v)||!v.some(n=>Math.abs(n)>=20)||values.some(x=>! /^-?\d{1,3}$/.test(x.trim())))throw Error('Respuesta incompleta. Repite la solicitud sin cambiar el formato.')
  return version==='LC2'?{name:name.trim(),v,style:numbers.slice(16)}:{name:name.trim(),v}
 })
 if(new Set(plans.map(p=>p.v.concat(p.style||[]).join())).size!==plans.length)throw Error('Las propuestas son idénticas.')
 return plans
}
export function warp(p,b,v){
 const x=p.x/b,y=p.y/b,z=p.z/b,s=z<0?-1:1,i=z<0?0:8
 const t=Math.min(1,(Math.abs(z)-.52)/.25)
 if(t<=0)return
 const a=b*.00023*t*t*(3-2*t),u=Math.min(1,Math.abs(x)/.36),h=Math.max(-1,Math.min(1,(y-.08)*6))
 const ridge=4*u*(1-u),edge=u*u
 p.x+=a*(x/.36)*(v[i]+v[i+1]*h)
 p.y+=a*(v[i+2]*edge+v[i+3]*ridge+v[i+4]*(1-edge))
 p.z+=s*a*(v[i+5]*(1-edge)+v[i+6]*edge+v[i+7]*h)
}
export function localPlans(check,n){
 const [w,h,l]=check.size.toArray(),high=Math.min(1,h/w),long=Math.min(1,w/l)
 const targets=[[68,-38,38,-14,-42,86,-58,32,44,28,32,26,-22,-46,60,36],
 [-32,68,-54,46,26,-64,74,-28,75,-27,-32,60,44,64,-36,-53],
 [45,55,65,22,-53,50,60,-65,-34,65,54,-35,73,-41,70,52]]
 return targets.slice(0,n).map((t,i)=>({name:['Vela','Arista','Bruma'][i],v:t.map((x,j)=>Math.max(-100,Math.min(100,Math.round(x*(j%2 ? .55+long : .45+high*.7)))))}))
}
