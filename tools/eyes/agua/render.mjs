// Fotos del agua: dibuja out/agua.json (mallas reales del juego) con three.js en Chromium sin pantalla.
// No son los gráficos de Roblox: misma geometría, colores, transparencias y texturas; luz aproximada.
import fs from 'node:fs';
import {createRequire} from 'node:module';
import {chromium} from 'playwright';

const data = JSON.parse(fs.readFileSync('out/agua.json'));
const W = 1280, H = 720;
const browser = await chromium.launch({args:['--use-angle=swiftshader','--enable-unsafe-swiftshader']});
try {
  const page = await browser.newPage({viewport:{width:W*2,height:H}});
  page.on('pageerror', e=>console.error(e));
  page.on('console', m=>console.log('[page]', m.text()));
  await page.setContent('<style>body{margin:0}canvas{display:block}</style>');
  const three = fs.readFileSync(createRequire(import.meta.url).resolve('three'),'utf8');
  await page.addScriptTag({content:'window.THREE={};(function(exports){'+three+'\n})(THREE)'});
  const names = await page.evaluate(({d,W,H})=>{
    const T = window.THREE;
    const renderer = new T.WebGLRenderer({antialias:true,preserveDrawingBuffer:true});
    renderer.setSize(W,H);
    renderer.toneMapping = T.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.05;
    renderer.outputColorSpace = T.SRGBColorSpace;
    document.body.appendChild(renderer.domElement);
    const L = d.lighting;
    const sunDir = new T.Vector3(...L.sun).normalize();
    const sky = new T.Color('#'+L.atmoColor);

    // Cielo en degradado (también sirve de entorno para los reflejos del agua).
    function skyScene(){
      const s = new T.Scene();
      const g = new T.SphereGeometry(500,48,24);
      const c = [];
      const top = new T.Color(0x5d93c9), hor = new T.Color(0xd6e3ea).lerp(sky,0.3), bot = new T.Color(0xb9ab8f);
      const p = g.getAttribute('position');
      for(let i=0;i<p.count;i++){
        const y = p.getY(i)/500;
        const col = y>0 ? hor.clone().lerp(top, Math.pow(y,0.55)) : hor.clone().lerp(bot, Math.min(1,-y*4));
        c.push(col.r,col.g,col.b);
      }
      g.setAttribute('color', new T.Float32BufferAttribute(c,3));
      const m = new T.MeshBasicMaterial({vertexColors:true, side:T.BackSide, fog:false});
      s.add(new T.Mesh(g,m));
      const sunBall = new T.Mesh(new T.SphereGeometry(18,16,8), new T.MeshBasicMaterial({color:0xfff6dc, fog:false}));
      sunBall.position.copy(sunDir.clone().multiplyScalar(470));
      s.add(sunBall);
      return s;
    }
    const pmrem = new T.PMREMGenerator(renderer);
    const env = pmrem.fromScene(skyScene(), 0.02).texture;

    function tex(b64, size, color){
      const bin = atob(b64), arr = new Uint8Array(bin.length);
      for(let i=0;i<bin.length;i++) arr[i]=bin.charCodeAt(i);
      const t = new T.DataTexture(arr, size, size, T.RGBAFormat);
      t.wrapS = t.wrapT = T.RepeatWrapping;
      t.colorSpace = color ? T.SRGBColorSpace : T.NoColorSpace;
      t.magFilter = T.LinearFilter; t.minFilter = T.LinearMipmapLinearFilter; t.generateMipmaps = true;
      t.needsUpdate = true;
      return t;
    }
    const foamTex = tex(d.textures.foam, d.textures.foamSize, true);
    const rippleTex = tex(d.textures.ripple, d.textures.rippleSize, false);

    function meshOf(tri, mat, alphaScale){
      if(!tri || !tri.pos.length) return null;
      const g = new T.BufferGeometry();
      g.setAttribute('position', new T.Float32BufferAttribute(tri.pos,3));
      const c = new Float32Array(tri.rgba.length);
      for(let i=0;i<tri.rgba.length;i+=4){
        const col = new T.Color().setRGB(tri.rgba[i]/255, tri.rgba[i+1]/255, tri.rgba[i+2]/255, T.SRGBColorSpace);
        c[i]=col.r; c[i+1]=col.g; c[i+2]=col.b; c[i+3]=tri.rgba[i+3]/255*alphaScale;
      }
      g.setAttribute('color', new T.BufferAttribute(c,4));
      g.setAttribute('uv', new T.Float32BufferAttribute(tri.uv,2));
      g.computeVertexNormals();
      return new T.Mesh(g, mat);
    }
    const waterMat = () => new T.MeshStandardMaterial({vertexColors:true, transparent:true, roughness:0.09, metalness:0,
      normalMap:rippleTex, normalScale:new T.Vector2(0.9,0.9), envMap:env, envMapIntensity:1.0, depthWrite:false, side:T.DoubleSide});
    const foamMat = () => new T.MeshStandardMaterial({vertexColors:true, transparent:true, map:foamTex, roughness:0.6,
      envMap:env, envMapIntensity:0.4, depthWrite:false, side:T.DoubleSide});

    function base(){
      const s = new T.Scene();
      s.background = new T.Color(0xd6e3ea).lerp(sky,0.3); s.environment = env;
      // El cielo va centrado en la cámara (las coordenadas del mapa están lejos del origen).
      const dome = skyScene(); s.add(dome); s.userData.dome = dome;
      s.fog = new T.Fog(new T.Color(0xd6e3ea).lerp(sky,0.3), 160, 900);
      const sun = new T.DirectionalLight(0xfff1d6, 2.6*Math.max(0.3,L.brightness/2));
      sun.position.copy(sunDir.clone().multiplyScalar(100));
      s.add(sun, sun.target, new T.HemisphereLight(0xcfe3f2, 0xb59d78, 0.9));
      return {s, sun};
    }
    // Ruido barato para dar grano a la arena (como el material Sand).
    const grain = (x,z)=> (Math.sin(x*1.7+z*0.3)*Math.sin(z*1.3-x*0.2)+Math.sin(x*0.31+z*0.47))*0.5;

    // ----- Ciudad -----
    const city = base();
    {
      const c = d.city, G = c.ground, n = 2*G.half+1;
      const g = new T.BufferGeometry(), pos=[], col=[], idx=[];
      for(let j=0;j<n;j++) for(let i=0;i<n;i++){
        const x = G.cx+(i-G.half)*G.step, z = G.cz+(j-G.half)*G.step, y = G.heights[j][i];
        pos.push(x,y,z);
        const m = G.mats[j][i], hex = G.colors[m]||'c2b280';
        const cc = new T.Color('#'+hex).multiplyScalar(1+0.06*grain(x,z));
        col.push(cc.r,cc.g,cc.b);
        if(i&&j){const a=j*n+i; idx.push(a-n-1,a-1,a,a-n-1,a,a-n);}
      }
      g.setAttribute('position', new T.Float32BufferAttribute(pos,3));
      g.setAttribute('color', new T.Float32BufferAttribute(col,3));
      g.setIndex(idx); g.computeVertexNormals();
      city.s.add(new T.Mesh(g, new T.MeshStandardMaterial({vertexColors:true, roughness:0.95})));
      // Agua nativa de Terrain (plana, con su color y transparencia).
      const wg = new T.BufferGeometry(), wp=[], wi=[];
      for(let j=0;j<n;j++) for(let i=0;i<n;i++){
        const y = G.water[j][i];
        wp.push(G.cx+(i-G.half)*G.step, y===false?-50:y, G.cz+(j-G.half)*G.step);
        if(i&&j){const a=j*n+i; const q=[G.water[j-1][i-1],G.water[j-1][i],G.water[j][i-1],G.water[j][i]];
          if(q.every(v=>v!==false)) wi.push(a-n-1,a-1,a,a-n-1,a,a-n);}
      }
      wg.setAttribute('position', new T.Float32BufferAttribute(wp,3)); wg.setIndex(wi); wg.computeVertexNormals();
      city.s.add(new T.Mesh(wg, new T.MeshStandardMaterial({color:new T.Color('#'+c.native.color), transparent:true,
        opacity:1-c.native.transparency*0.6, roughness:0.15, envMap:env, depthWrite:false})));
      // Mar lejano (agua nativa más allá de la rejilla).
      const far = new T.Mesh(new T.PlaneGeometry(4000,4000).rotateX(-Math.PI/2), new T.MeshStandardMaterial({color:new T.Color('#'+c.native.color), roughness:0.15, envMap:env}));
      far.position.set(c.shore[0]+c.normal[0]*2200, -0.05, c.shore[1]+c.normal[1]*2200);
      city.s.add(far);
      for(const [tri,mat,a,order] of [[c.ocean,waterMat(),0.8,1],[c.coast,foamMat(),0.92,2],[c.splash,foamMat(),0.92,3]]){
        const m = meshOf(tri,mat,a); if(m){m.renderOrder=order; city.s.add(m);}
      }
    }
    // ----- Water Lab -----
    const lab = base();
    {
      const c = d.lab, Y = c.level;
      const sand = z => Math.min(15, (z-200)*Math.tan(0.1) + 7/Math.cos(0.1) - 7);
      const g = new T.BufferGeometry(), pos=[], col=[], idx=[];
      const nx = 120, nz = 160, x0 = c.shore[0]-240, z0 = 40;
      for(let j=0;j<=nz;j++) for(let i=0;i<=nx;i++){
        const x=x0+i*4, z=z0+j*2.5;
        pos.push(x, Y+sand(z), z);
        let cc = new T.Color(0xd8bf97);
        if(z>=197 && z<218){ const k=(z-197)/1.5; const a=1-(0.23+0.77*Math.min(1,Math.max(0,(k-2)/11))); cc.lerp(new T.Color(0x927e62),a); }
        cc.multiplyScalar(1+0.06*grain(x,z));
        col.push(cc.r,cc.g,cc.b);
        if(i&&j){const a=j*(nx+1)+i; idx.push(a-nx-2,a-1,a,a-nx-2,a,a-nx-1);}
      }
      g.setAttribute('position', new T.Float32BufferAttribute(pos,3));
      g.setAttribute('color', new T.Float32BufferAttribute(col,3));
      g.setIndex(idx); g.computeVertexNormals();
      lab.s.add(new T.Mesh(g, new T.MeshStandardMaterial({vertexColors:true, roughness:0.95})));
      const native = new T.Mesh(new T.PlaneGeometry(4000,4000).rotateX(-Math.PI/2), new T.MeshStandardMaterial({color:new T.Color('#'+d.city.native.color), roughness:0.15, envMap:env, transparent:true, opacity:0.85}));
      native.position.set(0, Y-0.02, -1800+199.65);
      lab.s.add(native);
      for(const [tri,mat,a,order] of [[c.ocean,waterMat(),0.8,1],[c.coast,foamMat(),0.92,2]]){
        const m = meshOf(tri,mat,a); if(m){m.renderOrder=order; lab.s.add(m);}
      }
    }
    function ground(which, x, z){
      if(which==='lab') return d.lab.level + Math.min(15,(z-200)*Math.tan(0.1)+7/Math.cos(0.1)-7);
      const G=d.city.ground, i=Math.round((x-G.cx)/G.step)+G.half, j=Math.round((z-G.cz)/G.step)+G.half;
      const row=G.heights[Math.max(0,Math.min(2*G.half,j))]; return Math.max(0,row?row[Math.max(0,Math.min(2*G.half,i))]:0);
    }
    function camera(which, view){
      const c = which==='lab'?d.lab:d.city, [sx,sz]=c.shore, [nx,nz]=c.normal, tx=-nz, tz=nx;
      const lvl = which==='lab'?d.lab.level:0;
      const V = {
        jugador:{from:[-14,0,6],to:[40,25,0]},
        orilla:{from:[-7,-34,4],to:[6,20,0]},
        aerea:{from:[-45,0,55],to:[25,0,0]},
      }[view];
      const fx=sx+nx*V.from[0]+tx*V.from[1], fz=sz+nz*V.from[0]+tz*V.from[1];
      const cam=new T.PerspectiveCamera(70,W/H,0.2,3000);
      cam.position.set(fx, ground(which,fx,fz)+V.from[2], fz);
      cam.lookAt(sx+nx*V.to[0]+tx*V.to[1], lvl+V.to[2], sz+nz*V.to[0]+tz*V.to[1]);
      return cam;
    }
    const out = {};
    const both = document.createElement('canvas'); both.width=W*2; both.height=H;
    const ctx = both.getContext('2d');
    for(const view of ['jugador','orilla','aerea']){
      for(const [i,which] of ['city','lab'].entries()){
        const sc = which==='lab'?lab.s:city.s, cam = camera(which,view);
        sc.userData.dome.position.copy(cam.position);
        renderer.render(sc, cam);
        ctx.drawImage(renderer.domElement, i*W, 0);
        out[(which==='lab'?'lab-':'ciudad-')+view] = renderer.domElement.toDataURL().split(',')[1];
      }
      ctx.fillStyle='rgba(0,0,0,.55)'; ctx.fillRect(0,0,W*2,44);
      ctx.fillStyle='#fff'; ctx.font='26px sans-serif';
      ctx.fillText('Ciudad (mallas del juego)', 18, 31); ctx.fillText('Water Lab (mallas del juego)', W+18, 31);
      out['comparar-'+view] = both.toDataURL().split(',')[1];
    }
    return out;
  }, {d:data, W, H});
  fs.mkdirSync('out/fotos', {recursive:true});
  for(const [name,b64] of Object.entries(names)) fs.writeFileSync('out/fotos/'+name+'.png', Buffer.from(b64,'base64'));
  console.log(Object.keys(names).length, 'fotos');
} finally {
  await browser.close();
}
