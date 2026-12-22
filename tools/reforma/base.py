# Reforma de calles (Caleb, 2026-12-22). Uso, desde la raíz del repo:
#   python3 tools/reforma/base.py      -> relieve del mapa (out/h.npy, out/base2.png)
#   python3 tools/reforma/trazado.py   -> boceto (out/boceto.png) y src/server/MapData/Westside/Reforma.luau
# Necesita numpy y Pillow. Coordenadas: u a lo largo de la costa, v tierra adentro (studs de juego).
import os
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'out'); os.makedirs(OUT,exist_ok=True)
ROOT=os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..'))+'/'
import json,numpy as np,re,sys
base=ROOT+'src/server/MapData/Westside/'
s=open(base+'TerrainInfo.luau').read(); info=json.loads(s[s.index('[==[')+4:s.rindex(']==]')])
A=info['alphabet']; idx={c:i for i,c in enumerate(A)}
data=''
for p in (1,2):
    t=open(base+f'Heights_{p}.luau').read(); data+=t[t.index('"')+1:t.rindex('"')]
nx,nz=info['nx'],info['nz']
codes=np.array([idx[data[i]]*64+idx[data[i+1]] for i in range(0,len(data),2)],dtype=float)
print(len(codes),nx*nz)
h=codes[:nx*nz].reshape(nz,nx)*info['quantum']+info['offset']
np.save(OUT+'/h.npy',h); print(info['originX'],info['originZ'],h.min(),h.max(),np.percentile(h,[5,50,95]))

import json,numpy as np
from PIL import Image,ImageDraw
h=np.load(OUT+'/h.npy'); nz,nx=h.shape
S=3  # px per cell -> 1px=4 studs
ox,oz,cell=-2208.8,-2257.74,12.0
# hillshade
gy,gx=np.gradient(h,cell)
az,alt=np.radians(315),np.radians(40)
slope=np.arctan(np.hypot(gx,gy)*1.0); aspect=np.arctan2(-gx,gy)
hs=np.sin(alt)*np.cos(slope)+np.cos(alt)*np.sin(slope)*np.cos(az-aspect)
hs=np.clip(hs,0,1)
land=h>0.5
t=np.clip(h/200,0,1)
c0=np.array([214,200,160]);c1=np.array([150,160,110]);c2=np.array([120,105,85])
col=np.where(t[...,None]<0.4,c0+(c1-c0)*(t[...,None]/0.4),c1+(c2-c1)*((t[...,None]-0.4)/0.6))
col=col*(0.55+0.6*hs[...,None])
sea=np.array([70,130,170])*(0.85+0.15*np.clip(-h/30,0,1))[...,None]
img=np.where(land[...,None],col,sea).clip(0,255).astype(np.uint8)
im=Image.fromarray(img).resize((nx*S,nz*S),Image.BILINEAR)
im.save(OUT+'/base.png')
def px(x,z): return ((x-ox)/cell*S,(z-oz)/cell*S)
s=open(ROOT+'src/server/MapData/Westside/Streets.luau').read()
j=json.loads(s[s.index('[==[')+4:s.rindex(']==]')])
im2=im.copy(); d=ImageDraw.Draw(im2)
for r in j['roads']:
    p=r['p']; pts=[px(p[i],p[i+1]) for i in range(0,len(p),2)]
    colr=(230,60,60) if 'motorway' in r['k'] else (255,255,255) if r['k'] in('primary','trunk') else (40,40,40)
    d.line(pts,fill=colr,width=2)
for q in j['pois']:
    x,y=px(*q['p']); d.ellipse((x-6,y-6,x+6,y+6),fill=(255,200,0)); d.text((x+8,y-6),q['label'],fill=(0,0,0))
# grid labels every 500 studs
for v in range(-2000,2300,500):
    x,_=px(v,oz); d.text((x,2),str(v),fill=(0,0,0)); _,y=px(ox,v); d.text((2,y),str(v),fill=(0,0,0))
im2.save(OUT+'/actual.png')
print(im.size)

import json,numpy as np
from PIL import Image,ImageDraw
s=open(ROOT+'src/server/MapData/Westside/Streets.luau').read()
j=json.loads(s[s.index('[==[')+4:s.rindex(']==]')])
ox,oz,c,S=-2208.8,-2257.74,12.0,3
O=np.array([-747.0,0.0]); U=np.array([0.668,0.744]); V=np.array([0.744,-0.668])
im=Image.open(OUT+'/base.png'); d=ImageDraw.Draw(im)
def px(x,z): return ((x-ox)/c*S,(z-oz)/c*S)
for w in j['water']:
    pts=[px(w[i],w[i+1]) for i in range(0,len(w),2)]
    if len(pts)>2: d.polygon(pts,fill=(70,130,170))
im.save(OUT+'/base2.png')
h=np.load(OUT+'/h.npy')
# print uv grid of heights
def H(u,v):
    p=O+u*U+v*V; i=int((p[0]-ox)/c); k=int((p[1]-oz)/c)
    if 0<=i<h.shape[1] and 0<=k<h.shape[0]: return h[k,i]
    return None
print('v\\u '+' '.join('%5d'%u for u in range(-2000,2801,250)))
for v in range(0,3001,200):
    print('%4d '%v+' '.join(('%5.0f'%H(u,v)) if H(u,v) is not None else '    .' for u in range(-2000,2801,250)))
for w in j['water']:
    a=np.array(w).reshape(-1,2); print(len(a), a.mean(0).round(), np.ptp(a,0).round())
