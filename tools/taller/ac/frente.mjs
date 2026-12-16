import {readFileSync} from 'node:fs'
import {build} from '../serie/frente.js'
const {spec,v}=JSON.parse(readFileSync(0,'utf8'))
const s=spec.section
const valid=(a,n)=>Array.isArray(a)&&a.length===n&&a.every(x=>Number.isInteger(x)&&Math.abs(x)<=100)
const surface=a=>Array.isArray(a)&&a.length===11&&a.every(x=>Number.isFinite(x)&&Math.abs(x)<1)
if(spec.version!==1||!valid(v,16)||!(valid(spec.style,8)||valid(spec.style,0))||
 ![s.cut,s.end,s.w,s.hi,s.lo].every(Number.isFinite)||s.cut<.63||s.end>1.4||s.end-s.cut<.06||
 s.end-s.cut>.225||s.w<.18||s.w>.65||s.hi-s.lo<.12||s.hi-s.lo>.65||!surface(s.top)||!surface(s.bottom))
 throw Error('Medidas incompatibles para reconstruir el frente')
process.stdout.write(JSON.stringify(build(s,v,spec.style)))
