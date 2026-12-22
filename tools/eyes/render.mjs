// Desde la raíz del repo. Sin red ni acceso a Open Cloud durante el render.
import fs from 'node:fs';
import {createRequire} from 'node:module';
import {chromium} from 'playwright';

const data = JSON.parse(fs.readFileSync('out/scene.json'));
const browser = await chromium.launch({args:['--use-angle=swiftshader','--enable-unsafe-swiftshader']});
try {
  const page = await browser.newPage({viewport:{width:1280,height:720}});
  page.on('pageerror', e=>console.error(e));
  await page.setContent('<style>body{margin:0}canvas{display:block}</style>');
  const three = fs.readFileSync(createRequire(import.meta.url).resolve('three'),'utf8');
  await page.addScriptTag({content:'window.THREE={};(function(exports){'+three+'\n})(THREE)'});
  await page.evaluate(d=>{
    const T = window.THREE;
    const scene = new T.Scene();
    const renderer = new T.WebGLRenderer({antialias:true,preserveDrawingBuffer:true});
    renderer.setSize(1280,720);
    document.body.appendChild(renderer.domElement);
    scene.background = new T.Color(0xb8d9ee);
    const sun = new T.DirectionalLight(0xfff4db,2);
    sun.position.set(0.5,1,0.3);
    scene.add(sun,new T.HemisphereLight(0xffffff,0x998877,1.75));
    const wedge = new T.BufferGeometry();
    // Extremo alto en +Z. Las piezas de carretera se apoyan de costado.
    wedge.setAttribute('position',new T.Float32BufferAttribute([
      -0.5,-0.5,-0.5, -0.5,-0.5,0.5, -0.5,0.5,0.5,
       0.5,-0.5,-0.5, 0.5,-0.5,0.5, 0.5,0.5,0.5],3));
    wedge.setIndex([0,2,1, 3,4,5, 0,1,4,0,4,3, 1,2,5,1,5,4, 0,3,5,0,5,2]);
    const shapes = {WedgePart:wedge.toNonIndexed(),Block:new T.BoxGeometry(),
      Ball:new T.SphereGeometry(.5,12,8),Cylinder:new T.CylinderGeometry(.5,.5,1,16).rotateZ(Math.PI/2)};
    shapes.WedgePart.computeVertexNormals();
    // color medio de las texturas propias (docs/sistemas/mapa-calles.md, asfalto realista)
    const TEXTURE_MEAN={'LaCity Asphalt Worn':[134,129,126],'LaCity Asphalt Fresh':[120,120,120]};
    const groups=new Map();
    for(const part of d.parts){
      if(part[8]>=1) continue;
      const shape=Object.hasOwn(shapes,part[2])?part[2]:'Block';
      const key=shape+':'+part[8];
      if(!groups.has(key)) groups.set(key,{shape,parts:[]});
      groups.get(key).parts.push(part);
    }
    for (const {shape,parts} of groups.values()){
      const opacity=1-parts[0][8];
      const mat=new T.MeshLambertMaterial({opacity,transparent:opacity<1,side:T.DoubleSide});
      const batch=new T.InstancedMesh(shapes[shape],mat,parts.length);
      parts.forEach(([, , ,c,s,color],i)=>{
        const [x,y,z,a,b,f,g,h,j,k,l,m]=c;
        const matrix=new T.Matrix4().set(a,b,f,x,g,h,j,y,k,l,m,z,0,0,0,1);
        batch.setMatrixAt(i,matrix.scale(new T.Vector3(...s)));
        // en Roblox el Color de la pieza tiñe (multiplica) la textura de su MaterialVariant
        const tint=TEXTURE_MEAN[parts[i][7]];
        const col=new T.Color('#'+color);
        if(tint){
          const h=parseInt(color,16);
          col.setRGB((h>>16&255)*tint[0]/65025,(h>>8&255)*tint[1]/65025,(h&255)*tint[2]/65025,T.SRGBColorSpace);
        }
        batch.setColorAt(i,col);
      });
      scene.add(batch);
    }
    const geo=new T.BufferGeometry(),pos=[],colors=[],indices=[];
    const n=d.terrain.length;
    for(let j=0;j<n;j++)for(let i=0;i<n;i++){
      const code=d.terrain[j][i],y=Math.floor(code/2)/10;
      pos.push(d.x-d.size/2+i*4,y,d.z-d.size/2+j*4);
      colors.push(...new T.Color(code&1?0x448eb1:y<6?0xe2d2aa:0x9faf76).toArray());
      if(i&&j && [d.terrain[j-1][i-1],d.terrain[j-1][i],d.terrain[j][i-1],code].every(v=>v!==false)){
        const a=j*n+i;
        indices.push(a-n-1,a-1,a,a-n-1,a,a-n);
      }
    }
    geo.setAttribute('position',new T.Float32BufferAttribute(pos,3));
    geo.setAttribute('color',new T.Float32BufferAttribute(colors,3));
    geo.setIndex(indices);
    geo.computeVertexNormals();
    scene.add(new T.Mesh(geo,new T.MeshLambertMaterial({vertexColors:true})));
    const markers = new T.Group();
    const red=new T.MeshBasicMaterial({color:0xff2222,depthTest:false});
    for(const [,p] of d.issues){
      const dot=new T.Mesh(new T.SphereGeometry(d.size/220,12,8),red);
      dot.position.set(...p);
      dot.renderOrder=10;
      markers.add(dot);
    }
    scene.add(markers);
    window.draw=({from,to,plan,flag})=>{
      const h=d.size*.52,w=h*16/9;
      const camera=plan?new T.OrthographicCamera(-w,w,h,-h,.1,5000):new T.PerspectiveCamera(65,16/9,.3,4000);
      camera.position.set(...from);
      if(plan)camera.up.set(0,0,-1);
      camera.lookAt(...to);
      markers.visible=!!flag;
      renderer.render(scene,camera);
      return renderer.domElement.toDataURL().split(',')[1];
    };
  },data);
  const shots=[];
  async function shot(name,view){
    const pixels=await page.evaluate(view=>window.draw(view),view);
    fs.writeFileSync('out/'+name+'.png',Buffer.from(pixels,'base64'));
    shots.push({name,...view});
  }
  const plan={plan:true,from:[data.x,2000,data.z],to:[data.x,0,data.z]};
  await shot('planta',plan);
  await shot('alertas',{...plan,flag:true});
  for(const [i,[x,y,z]] of data.junctions.entries()){
    const dz=z>data.z?-145:145;
    await shot('cruce-'+i,{from:[x,y+145,z+dz],to:[x,y,z]});
  }
  for(const route of ['ida','A','B']){
    const csv=fs.readFileSync('docs/rutas/'+route+'.csv','utf8').trim().split(/\r?\n/).slice(1);
    const rows=csv.map(line=>line.split(','));
    let next=0;
    for(let i=0;i<rows.length-1;i++){
      const [s,x,z,,y]=rows[i];
      if(!y || +s<next || Math.max(Math.abs(x-data.x),Math.abs(z-data.z))>data.size/2)continue;
      const target=rows[Math.min(i+2,rows.length-1)];
      await shot(route+'-'+Math.round(s),{from:[+x,+y+6,+z],to:[+target[1],+(target[4]||y)+5,+target[2]]});
      next=+s+data.interval;
    }
  }
  // vistas fijas opcionales: tools/eyes/shots.json = [{name, from, to}] en coordenadas del mundo
  const shotsFile=data.layout==='reforma'?'tools/reforma/shots.json':'tools/eyes/shots.json';
  const extra=fs.existsSync(shotsFile)?JSON.parse(fs.readFileSync(shotsFile,'utf8')):[];
  for(const v of extra) await shot(v.name,{from:v.from,to:v.to});
  fs.writeFileSync('out/cameras.json',JSON.stringify(shots,null,2));
  console.log(shots.length,'capturas');
} finally {
  await browser.close();
}
