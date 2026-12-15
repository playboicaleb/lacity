import {mergeGeometries} from './lib/BufferGeometryUtils.js'
import * as T from './lib/three.js'
import {OrbitControls} from './lib/OrbitControls.js'
import {GLTFExporter} from './lib/GLTFExporter.js'
import {RoundedBoxGeometry} from './lib/RoundedBoxGeometry.js'
import {RoomEnvironment} from './lib/RoomEnvironment.js'
const $=s=>document.getElementById(s),canvas=document.querySelector('canvas'),pi=Math.PI
const presets=[
 ['V10 · Compacto','Motor central · puertas laterales · doble escape',16,8,4.55,9.6,2,1.24,-3.45,-.72,2.2,4.5,2.39,0],
 ['V12 · Ancho','Motor central · puertas de tijera · salida central',17.6,8.5,4.52,10.5,2,1.32,-4.1,-1.05,2.1,5.2,2.42,0],
]
let doors=false,idx=0,color=2,options=[0,0,0,0],car,parts,view=0,eye,steering,front=[],explode=false,crash=0
const palette=['#126665','#b72b1b','#f5ab2b','#eae6d9','#4d6e9b','#282931']
const renderer=new T.WebGLRenderer({canvas,antialias:true,preserveDrawingBuffer:true})
renderer.setPixelRatio(Math.min(devicePixelRatio,matchMedia("(pointer:coarse)").matches?1.5:2));renderer.toneMapping=T.ACESFilmicToneMapping;renderer.toneMappingExposure=1.13
const scene=new T.Scene(),camera=new T.PerspectiveCamera(33,1,.045,350),ctrl=new OrbitControls(camera,canvas)
scene.environment=new T.PMREMGenerator(renderer).fromScene(new RoomEnvironment(),.04).texture
scene.background=new T.Color('#d9dbd6');scene.fog=new T.FogExp2(0xd9dbd6,.012)
const sun=new T.DirectionalLight(0xfff5de,2.5);sun.position.set(-6,12,-5);scene.add(sun,new T.HemisphereLight(0xe5f4ff,0xffddbc,1.1))
let floor=new T.Mesh(new T.PlaneGeometry(300,300),new T.MeshStandardMaterial({color:0x9b9f99,roughness:.75}));floor.rotation.x=-pi/2;floor.position.y=-.05;scene.add(floor)
let c=document.createElement('canvas');c.width=c.height=256;let ctx=c.getContext('2d'),grad=ctx.createRadialGradient(128,128,30,128,128,126);grad.addColorStop(0,'#000d');grad.addColorStop(.65,'#0007');grad.addColorStop(1,'#0000');ctx.fillStyle=grad;ctx.fillRect(0,0,256,256)
const shadow=new T.Mesh(new T.PlaneGeometry(15,29),new T.MeshBasicMaterial({map:new T.CanvasTexture(c),transparent:true,depthWrite:false}));shadow.rotation.x=-pi/2;shadow.position.y=-.015;scene.add(shadow)
function mat(color,metalness=.1,roughness=.46){return new T.MeshStandardMaterial({color,metalness,roughness,side:T.DoubleSide})}
let paint=mat(palette[color],.65,.24),black=mat(0x12161a,.28,.32),rubber=mat(0x17181b,0,.84),silver=mat(0xb4babe,.85,.23),trim=mat(0x494e53,.7,.31),hide=mat(0x995035,.02,.68),red=mat(0xe1230c),light=mat(0xe3faff),glass=mat(0x385464,.45,.16)
glass.transparent=true;glass.opacity=.31;glass.depthWrite=false;light.emissive.set(0xbedfff);red.emissive.set(0x700500)
function group(name,x=0,y=0,z=0){let a=new T.Group();a.name=name;a.position.set(x,y,z);car.add(a);parts.push(a);return a}
function mesh(g,geo,m,x=0,y=0,z=0){let a=new T.Mesh(geo,m);a.position.set(x,y,z);g.add(a);a.name=g.name+'_'+g.children.length;return a}
function box(g,m,x,y,z,w,h,l,r=.035){return mesh(g,r?new RoundedBoxGeometry(w,h,l,1,r):new T.BoxGeometry(w,h,l),m,x,y,z)}
function rod(g,m,a,b,r){let A=new T.Vector3(...a),B=new T.Vector3(...b),d=B.clone().sub(A),o=mesh(g,new T.CylinderGeometry(r,r,d.length(),10),m,...A.lerp(B,.5).toArray());o.quaternion.setFromUnitVectors(new T.Vector3(0,1,0),d.normalize());return o}
function panel(g,m,rows){let geo=new T.BufferGeometry(),v=[],ix=[],n=rows[0].length;rows.forEach((row,i)=>row.forEach((p,j)=>{v.push(...p);if(i&&j){let b=i*n+j;ix.push(b-n-1,b-1,b,b-n-1,b,b-n)}}));geo.setAttribute('position',new T.Float32BufferAttribute(v,3));geo.setIndex(ix);geo.computeVertexNormals();return mesh(g,geo,m)}
function tor(g,m,x,y,z,r,t){return mesh(g,new T.TorusGeometry(r,t,10,48),m,x,y,z)}
function build(){
 if(car){scene.remove(car);car.traverse(o=>o.geometry?.dispose())}
 car=new T.Group();car.name='LaCity';scene.add(car);parts=[];front=[];paint.color.set(palette[color]);hide.color.set([0x9d4c2b,0x272932,0xd2b789][options[3]])
 const [name,desc,L,W,H,B,N,R,F,A,C,D,Y,truck]=presets[idx],w=W/2,l=L/2,b=B/2,low=idx<4,round=idx===2||idx===3,tall=idx>=6,q=w*(idx?.705:.77),u=w*.935,base=Y-.1,seatZ=N===4?(truck?-1.5:-.5):A+1.72,seatX=w*.448,seatY=tall?1.78:low?.79:1.16
 eye=[-seatX,H-.95,seatZ+.24];shadow.scale.y=L/17
 let frame=group('Frame'),roof=group('Roof'),hood=group('Hood'),tail=group('Deck'),dash=group('Dash')
 function width(z){return w-(idx?.77:.56)*Math.pow(Math.abs(z/l),5)-.11*Math.cos(z/b*pi)}
 function belt(z){return Y+.19*Math.exp(-Math.pow((Math.abs(z)-b)/1.38,2))-(z<0?(idx?.64:.79):.1)*Math.pow(z/l,4)}
 const bottom=tall?.98:.5
 box(frame,black,0,bottom,0,W-1,.25,L-1.16,.12)
 for(let side of [-1,1]){
 const sx=side<0?'L':'R',s=side
 let sill=group('Sill'+sx),mirror=group('Mirror'+sx)
 let door;let bounds=[-l+.48,-b+R+ .18,...(N===4?[seatZ+1.36]:[]),b-R-.18,l-.48]
 for(let j=0;j<bounds.length-1;j++){
 let g=group((j===0?'FenderF':j===bounds.length-2?'FenderR':j===1?'DoorF':'DoorR')+sx),rows=[]
 for(let k=0;k<=52;k++){
 let z=bounds[j]+.013+(bounds[j+1]-bounds[j]-.026)*k/52,x=width(z),d=Math.abs(Math.abs(z)-b),y=Math.max(bottom,R+(d<R+.12?Math.sqrt((R+.12)**2-d*d):bottom-R)),h=Math.max(belt(z),y+.08)
 rows.push([[s*(x-.16),y,z],[s*(x-.025),y+(h-y)*.34,z],[s*x,y+(h-y)*.82,z],[s*(x-.13),h,z],[s*(x-.48),h+.045,z]])
 }
 panel(g,paint,rows)
 if(j>0&&j<bounds.length-2){door=g;let z=bounds[j+1]-.61;box(g,silver,s*(width(z)-.035),Y-.27,z,.08,.085,.58)}
 }
 box(sill,options[2]===1?paint:black,s*(w-.17),bottom+.035,0,.43,.21,B-R*2-.2)
 rod(sill,paint,[s*(w-.03),Y-.41,-b+R+.28],[s*(w-.03),Y-.25,b-R-.28],.038)
 {
 let g=door, x=s*(w+.055),z=b-R-.38
 let cut=idx?2.44:1.33
 panel(g,black,[[[x,.82,z-cut],[x,1.09,z-cut+.2]],[[x,.79,z-.26],[x,idx?2.33:1.99,z]],[[x,.91,z],[x,idx?2.33:1.99,z]]])
 rod(g,paint,[x,.8,z-cut],[x,idx?2.35:1.98,z],.058)
 for(let k=0;k<3;k++)rod(g,trim,[x+s*.022,.95+k*.19,z-.51],[x+s*.022,.96+k*.19,z-.15],.024)
 }
 for(let z of [-b,b]){
 let g=group((z<0?'F':'R')+sx,s*(w-.28),R,z);if(z<0)front.push(g)
 let cylinder=(m,x,r,h)=>{let o=mesh(g,new T.CylinderGeometry(r,r,h,48),m,s*x,0,0);o.rotation.z=pi/2}
 cylinder(rubber,0,R,.8);cylinder(trim,.417,R*.766,.04);cylinder(black,.45,R*.68,.03);cylinder(trim,.47,R*.54,.025)
 for(let a of [-.29,-.14,.14,.29])tor(g,rubber,a,0,0,R-.015,.027).rotation.y=pi/2
 tor(g,silver,s*.5,0,0,R*.734,.042).rotation.y=pi/2
 for(let n=0;n<18;n++){
 let t=n*pi/9;box(g,black,s*.487,.44*R*Math.cos(t),.44*R*Math.sin(t),.009,.042,.042,0)}
 let cal=group("Caliper"+(z<0?'F':'R')+sx,s*(w-.28),R,z)
 box(cal,red,s*.492,0,.46*R,.028,.65,.21,.014)
 let count=[idx?7:5,9,6][options[0]]
 for(let i=0;i<count;i++){let t=i*2*pi/count;box(g,options[0]===2?black:silver,s*.51,Math.cos(t)*R*.395,Math.sin(t)*R*.395,.092, .69*R,.15,.024).rotation.x=t+.13}
 if(idx)for(let n=0;n<count;n++){
 let t=2*pi*n/count;rod(g,trim,[s*.51,.17*Math.cos(t),.17*Math.sin(t)],[s*.51,R*.72*Math.cos(t-.25),R*.72*Math.sin(t-.25)],.049)}
 cylinder(silver,.53,.205,.09);cylinder(black,.584,.118,.026)
 }
 rod(mirror,black,[s*(u-.16),Y+.08,F+.8],[s*(w+.29),Y+.32,F+1],.085)
 box(mirror,paint,s*(w+.37),Y+.43,F+1,.8,.37,.54,.155)
 box(mirror,silver,s*(w+.37),Y+.43,F+1.27,.64,.24,.024)
 const p=[s*u,base,F],a=[s*q,H-.1,A],d=[s*q,H-.1,C],e=[s*u,base,D]
 panel(door,glass,[[p,a],[e,d]])
 for(let [i,j] of [[p,a],[a,d],[d,e],[e,p]])rod(i===e?door:roof,i===e?black:paint,i,j,.1)
 if(N===4)rod(roof,black,[s*u,base,seatZ+1.36],[s*q,H-.1,seatZ+1.36],.124)
 box(door,black,s*(u-.16),base-.65,0,.16,1.33,B-2*R-.6,.08);box(door,hide,s*(u-.28),base-.63,0,.12,.25,3.2,.06)
 }
 function lid(g,z1,z2){
 let rows=[]
 for(let i=0;i<=24;i++){let z=z1+(z2-z1)*i/24,x=width(z),y=belt(z)+.045
 rows.push([-1,-.81,-.7,0,.7,.81,1].map(f=>[f*(x-.4),y+(1-f*f)*.085+(Math.abs(f)===.7?.092:0),z]))}
 panel(g,paint,rows)
 }
 lid(hood,-l+.39,F);box(dash,black,0,Y-.1,(F+dzero())/2,W-.73,.15,Math.abs(F-dzero())+.2);function dzero(){return seatZ-2.46};if(!truck){
 let bay=group('Engine'),z=(D+l)/2-.22
 box(tail,black,0,Y,z,W-1,.15,l-D,.08)
 box(bay,trim,0,Y+.16,z,3.67,.38,2.67,.11)
 for(let s of [-1,1]){
 box(tail,paint,s*(w-.71),Y+.08,z,.84,.22,l-D,.08)
 box(bay,black,s*1.41,Y+.45,z,.88,.29,2.39,.08)
 box(bay,idx?red:silver,s*1.41,Y+.61,z,.65,.045,1.99)
 for(let n=0;n<5+idx;n++){
 let k=z+(n-(4+idx)/2)*.37
 rod(bay,silver,[s*.25,Y+.79,k],[s*.99,Y+.48,k],.126)
 }
 rod(bay,trim,[s*2.39,Y+.31,z-1.2],[s*.75,Y+.88,z+1.21],.07)
 }
 box(bay,black,0,Y+.74,z,.59,.34,2.34,.12)
 for(let i=0;i<5;i++)box(tail,black,0,Y+.21,l-.98+i*.14,W-1.72,.095,.083)
 }
 else{box(tail,rubber,0,Y-1.35,(D+l)/2,W-.6,.14,l-D);for(let s of [-1,1])box(tail,black,s*(w-.45),Y-.7,(D+l)/2,.12,1.4,l-D)}
 let roofRows=[]
 for(let i=0;i<=12;i++){let z=A+(C-A)*i/12;roofRows.push([-1,-.92,-.75,0,.75,.92,1].map(f=>[f*q,H-.1*f*f+.08*Math.sin(pi*i/12),z]))}
 panel(roof,options[2]===2?black:paint,roofRows)
 for(let [z,k] of [[F,A],[D,C]])panel(roof,glass,[[[-u,base,z],[0,base,z],[u,base,z]],[[-q,H-.1,k],[0,H,k],[q,H-.1,k]]])
 for(let end of [-1,1]){
 let nose=end<0,g=group(nose?'BumperFront':'BumperRear'),h=belt(end*(l-.47)),z=end*(l-.34),x=width(z)
 box(g,paint,0,(bottom+h)/2,z,2*x-.14,h-bottom+.14,.94,.28)
 box(g,black,0,bottom+.025,z+end*.14,x*2,.17,1.12,.07)
 box(g,black,0,bottom+.41,z+end*.48,x*1.13,.64,.09,.04)
 if(nose){
 if(!low){box(g,trim,0,h-.32,czero(),x*.82,.57,.11,.054);box(g,black,0,h-.32,czero()+end*.04,x*.79,.5,.11)
 for(let k=-1;k<=1;k++)box(g,trim,0,h-.32+k*.115,czero()+end*.102,x*.74,.035,.017,0)}
 for(let s of [-1,1]){
 box(g,black,s*x*.758,bottom+.405,z+end*.481,x*.272,.646,.095,.047)
 for(let k=-1;k<=1;k++)box(g,trim,s*x*.758,bottom+.405+.137*k,z+end*.54,x*.229,.038,.059,.01)
 }
 box(g,silver,0,h-.205,z+end*.645,.235,.078,.04)
 }
 function czero(){return z+end*.48}
 for(let i=-7;i<=7;i++)box(g,trim,i*x*.07,bottom+.36,z+end*.536,.026,.45,.045,0)
 for(let s of [-1,1]){
 let lamp=group((nose?'LampF':'LampR')+(s<0?'L':'R')),cx=s*x*.68,cz=z+end*.47
 box(lamp,black,cx,h-.26,cz,x*.53,.44,.135,.058)
 if(idx&&options[1]===0){
 for(let j=0;j<3;j++)rod(lamp,nose?light:red,[cx+s*(j-.94)*.52,h-.395,cz+end*.08],[cx+s*(j-.37)*.52,h-.123,cz+end*.08],.042)
 }else if(options[1]===1&&nose){for(let k of [-1,1])tor(lamp,light,cx+k*.34,h-.26,cz+end*.085,.151,.035)}
 else for(let k=0;k<(options[1]===2?3:2);k++)box(lamp,nose?light:red,cx,h-.16-k*.11,cz+end*.082,x*(.44-.047*k),.053,.042,.015)
 if(!nose){
 if(idx){box(g,trim,s*.34,bottom+.36,cz+.105,.69,.37,.16,.068);box(g,black,s*.34,bottom+.36,cz+.19,.6,.29,.025)}
 else for(let j of [0,1])tor(g,silver,s*(x*.68+j*.41),bottom+.25,cz+.07,.16,.046)
 for(let j of [1,2,3,4])box(g,black,s*j*.65,bottom-.045,cz-.12,.055,.34,.95)
 }
 }
 }
 if(options[2]===2&&!truck){let g=group('Wing');box(g,black,0,Y+.79,l-.96,W-.52,.14,.74);for(let s of [-1,1])box(g,trim,s*w*.52,Y+.43,l-.96,.11,.73,.38)}
 let cockpit=group('Interior')
 for(let s of [-1,1])for(let z of (N===4?[seatZ,seatZ+3.24]:[seatZ])){
 let x=s*seatX
 box(cockpit,hide,x,seatY,z,2.38,.41,2.24,.18)
 box(cockpit,hide,x,seatY+1.08,z+.99,2.31,2.26,.51,.185).rotation.x=.15
 box(cockpit,hide,x,seatY+2.49,z+1.19,1.42,.83,.53,.18)
 for(let k of [-1,1])box(cockpit,hide,x+k*.98,seatY+1.07,z+.72,.36,1.96,.62,.16).rotation.x=.15
 for(let i=0;i<6;i++)box(cockpit,black,x,seatY+.48+i*.23,z+.63+i*.035,1.49,.018,.025,0)
 }
 let dz=seatZ-2.16,dy=Y-.24
 box(dash,black,0,dy,dz-.47,W-.75,1.04,1.42,.21)
 box(dash,hide,0,dy-.29,dz+.25,W-.93,.26,.15)
 box(dash,trim,0,dy+.06,dz+.265,W-1.06,.05,.1)
 box(dash,black,0,dy+.19,dz+.38,1.69,.92,.15)
 box(dash,trim,0,dy+.19,dz+.47,1.52,.76,.025)
 for(let i=0;i<7;i++)box(dash,i===2?red:light,-.57+i*.18,dy+.15,dz+.49,.065,.07+.25*Math.abs(Math.sin(i)),.01,0)
 box(cockpit,black,0,seatY,seatZ,.91,1,3.65,.16)
 for(let s of [-1,1]){let x=-seatX+s*.43
 tor(dash,silver,x,dy+.34,dz+.31,.34,.034)
 for(let i=0;i<=10;i++){let t=i*.435-2.17;box(dash,light,x+.276*Math.sin(t),dy+.34+.276*Math.cos(t),dz+.33,.018,.057,.018,0).rotation.z=-t}
 rod(dash,red,[x,dy+.34,dz+.35],[x-.21,dy+.46,dz+.35],.018)}
 steering=group('Steering',-seatX,dy+.12,seatZ-1.44)
 tor(steering,black,0,0,0,.76,.082)
 for(let t of [0,pi,pi*1.5])rod(steering,trim,[0,0,0],[.72*Math.cos(t),.72*Math.sin(t),0],.083)
 box(steering,black,0,0,.07,.64,.47,.19,.08)
 box(steering,silver,0,0,.18,.19,.058,.018)
 parts.forEach(o=>{o.userData.home=o.position.toArray()})
 $('name').textContent=name;$('desc').textContent=desc
 $('info').textContent=N+' plazas · '+L+' × '+W+' × '+H+' studs · '+parts.length+' conjuntos'
}
function resize(){let {clientWidth:w,clientHeight:h}=canvas;renderer.setSize(w,h,false);camera.aspect=w/h;camera.updateProjectionMatrix();if(view<3)cam(view)}
function cam(i){
 view=i;ctrl.enabled=i<3;ctrl.enablePan=false;ctrl.maxPolarAngle=1.54;ctrl.minDistance=6;ctrl.maxDistance=65
 camera.fov=i<3?32:(camera.aspect<1?97:83);camera.updateProjectionMatrix()
 if(i<3){let d=1/Math.min(1.52,camera.aspect)*(camera.aspect<1.15?1.19:1.4)*presets[idx][2]/17.6;ctrl.target.set(0,2.4,0);camera.position.set(...[[-21,9,-26],[-34,5,0],[21,10,26]][i]).multiplyScalar(d);ctrl.update()}
 else{camera.position.set(...eye);if(i===4)camera.position.x+=1.08;camera.rotation.order='YXZ';camera.rotation.set(i===3?-.34:-.15,i===3?0:pi,0)}
 Array.from($('views').children).forEach((o,j)=>o.classList.toggle('active',j===i))
}
function pose(){
 let turn=+$('steer').value
 parts.forEach((o,i)=>{
 let n=o.name,[x,y,z]=o.userData.home
 o.position.set(x,y,z);o.rotation.set(0,0,0)
 if(doors && (n.startsWith('DoorF')||n.startsWith('Mirror'))){
 let specs=presets[idx],side=n.endsWith('L')?-1:1
 let hinge=new T.Vector3(side*(specs[3]/2-.13),1.8,-specs[5]/2+specs[7]+.18)
 o.rotation.set(idx?-1.12:0,side*(idx?.13:1.07),0,'YXZ')
 o.position.copy(hinge).sub(hinge.clone().applyEuler(o.rotation))
 }
 if(explode){
 let s=n.endsWith('L')?-1:n.endsWith('R')?1:0
 o.position.x+=s*(front.includes(o)||n==='RL'||n==='RR'?4.5:2.2)
 if(['Roof','Hood','Deck','Interior','Wing','Dash','Steering'].includes(n))o.position.y+=n==='Roof'?5:2.1
 if(n==='Engine')o.position.y+=4.55; if(n.includes('Bumper')||n.includes('Lamp'))o.position.z+=(n.includes('Front')||n.includes('LampF')?-1:1)*(n.includes('Lamp')?2:3.6)
 }
 if(crash && (n==='BumperFront'||n==='LampFL'||crash>1&&n==='MirrorL')){
 let t=n==='BumperFront'
 o.position.z-=t?2:3;o.position.y-=t?.48:1.5;o.position.x-=t?.55:1.1;o.rotation.y=t?.18:.32
 }
 })
 steering.rotation.z=-turn*1.05;front.forEach(o=>o.rotation.y=-turn*.47)
}
function closeDoors(){doors=false;$('door').classList.remove('active')}
$('door').onclick=()=>{doors=!doors;explode=false;crash=0;$('explode').classList.remove('active');$('crash').classList.remove('active');$('door').classList.toggle('active',doors);pose()}
function reset(){closeDoors();explode=false;crash=0;$('steer').value=0;$('explode').classList.remove('active');$('crash').classList.remove('active');pose();cam(0)}
function button(id,t,fn){let a=document.createElement('button');a.textContent=t;a.onclick=fn;$(id).append(a);return a}
;['Perspectiva','Perfil','Zaga','Cabina','Atrás'].forEach((t,i)=>button('views',t,()=>{if(i>=3&&explode)reset();cam(i)}))
presets.forEach((p,i)=>$('type').add(new Option((i+1).toString().padStart(2,'0')+'   /   '+p[0],i)))
$('type').value=idx;$('type').onchange=e=>{idx=+e.target.value;document.querySelectorAll("#colors button")[idx?1:2].click();build();reset()}
palette.forEach((v,i)=>{let a=button('colors','',()=>{color=i;paint.color.set(v);for(let b of $('colors').children)b.classList.toggle('active',a===b)});a.style.background=v;a.ariaLabel=['Petróleo','Bermellón','Ámbar','Marfil','Azul','Grafito'][i];if(i===2)a.className='active'})
;[['Llantas','Radios de serie','Turbina','Seis grafito'],['Ópticas','Firma de serie','Anillos','Triple línea'],['Carrocería','Serie','Faldón a tono','Carbono y ala'],['Tapicería','Coñac','Grafito','Arena']].forEach(([t,...items],i)=>{let l=document.createElement('label'),s=document.createElement('select');s.id='opt'+i;l.htmlFor=s.id;l.textContent=t;items.forEach((v,j)=>s.add(new Option(v,j)));$('choices').append(l,s);s.onchange=()=>{options[i]=+s.value;build();pose()}})
$('explode').onclick=()=>{closeDoors();if(view>=3)cam(0);explode=!explode;crash=0;$('crash').classList.remove('active');$('explode').classList.toggle('active',explode);pose()}
$('crash').onclick=()=>{closeDoors();if(view>=3)cam(0);explode=false;crash=(crash+1)%3;$('crash').classList.toggle('active',!!crash);$('explode').classList.remove('active');pose()}
$('reset').onclick=reset;$('steer').oninput=pose
let pointer
canvas.onpointerdown=e=>{if(view>=3){pointer=e;canvas.setPointerCapture(e.pointerId)}}
canvas.onpointermove=e=>{if(pointer&&view>=3){camera.rotation.y+=(e.clientX-pointer.clientX)*.009;camera.position.x=eye[0]+1.08*Math.max(0,-Math.cos(camera.rotation.y));camera.rotation.x=T.MathUtils.clamp(camera.rotation.x+(e.clientY-pointer.clientY)*.008,-1.15,1);pointer=e}}
canvas.onlostpointercapture=()=>pointer=null
window.glb=async()=>{
 reset()
 let out=new T.Group();out.name='LC0'+(idx+1)
 for(let g of parts){
 let map=new Map()
 for(let obj of g.children){
 obj.updateMatrix()
 let source=obj.geometry,geom=source.index?source.toNonIndexed():source.clone()
 geom.deleteAttribute('uv');geom.applyMatrix4(obj.matrix)
 if(!map.has(obj.material))map.set(obj.material,[])
 map.get(obj.material).push(geom)
 }
 let n=0
 for(let [m,geos] of [...map].sort(([a],[b])=>Number(b===glass)-Number(a===glass))){
 let geo=mergeGeometries(geos);geo.computeBoundingBox();let pos=geo.boundingBox.getCenter(new T.Vector3());geo.translate(-pos.x,-pos.y,-pos.z)
 let part=mesh(out,geo,m);part.position.copy(pos).add(g.position);part.name=(m===glass&&g.name!=='Roof'?'Glass'+g.name:g.name)+'_'+(++n)
 geos.forEach(o=>o.dispose())
 }
 }
 let bytes=await new GLTFExporter().parseAsync(out,{binary:true})
 out.children.forEach(o=>o.geometry.dispose())
 return bytes
}
$('export').onclick=async()=>{try{let a=document.createElement('a');a.href=URL.createObjectURL(new Blob([await window.glb()]));a.download='LC0'+(1+idx)+'.glb';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),30000)}catch(e){$('error').textContent=e.message}}
build();resize();reset();window.onresize=resize
function draw(){renderer.render(scene,camera)}
let dirty=true;function flag(){dirty=true}
ctrl.addEventListener('change',flag)
for(let key of ['click','input','change','pointermove','resize','wheel']) window.addEventListener(key,flag,true)
function frame(){if(dirty){draw();dirty=false}requestAnimationFrame(frame)}frame();$('fallback').hidden=true;
const aside=document.querySelector('aside')
const tabs=document.createElement('div')
tabs.id='tabs'
aside.prepend(tabs)
const tip=document.createElement('p')
tip.className='touchTip'
tip.textContent='Gira con un dedo y acerca con dos. En Cabina, desliza para mirar alrededor.'
aside.append(tip)
for(const [pane,selector] of ['#type,#desc,#info,.touchTip','aside>label:not([for]),#colors','#choices','label[for=steer],#steer'].entries()){
 for(const el of document.querySelectorAll(selector))el.dataset.pane=pane
}
function selectPane(i){
 Array.from(tabs.children).forEach((el,j)=>{el.classList.toggle('active',j===i);el.setAttribute('aria-pressed',String(i===j))})
 for(const el of aside.querySelectorAll('[data-pane]'))el.classList.toggle('shown',Number(el.dataset.pane)===i)
 aside.scrollTop=0
}
;['Carro','Color','Piezas','Volante'].forEach((name,i)=>button('tabs',name,()=>{selectPane(i);if(i===3&&view!==3){cam(3);flag()}}))
selectPane(0)
const compact=window.matchMedia('(max-width:940px), (max-height:540px) and (pointer:coarse)')
function compactText(){
 $('views').firstChild.textContent=compact.matches?'3D':'Perspectiva'
 $('explode').textContent=compact.matches?'Despiece':'Separar piezas'
 $('crash').textContent=compact.matches?'Golpe':'Probar golpe'
}
compactText()
new ResizeObserver(()=>{compactText();resize();flag()}).observe(canvas.parentElement)

