# Reforma de calles (Caleb, 2026-12-22). Uso, desde la raíz del repo:
#   python3 tools/reforma/base.py      -> relieve del mapa (out/h.npy, out/base2.png)
#   python3 tools/reforma/trazado.py   -> boceto (out/boceto.png) y src/server/MapData/Westside/Reforma.luau
# Necesita numpy y Pillow. Coordenadas: u a lo largo de la costa, v tierra adentro (studs de juego).
import os
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'out'); os.makedirs(OUT,exist_ok=True)
ROOT=os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..'))+'/'
import sys,math
import json,math,numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter

class Path:
    def __init__(s,a): s.a=a
    def contains_point(s,p):
        x,y=p; a=s.a; n=len(a); ins=False; j=n-1
        for i in range(n):
            xi,yi=a[i]; xj,yj=a[j]
            if (yi>y)!=(yj>y) and x<(xj-xi)*(y-yi)/(yj-yi+1e-9)+xi: ins=not ins
            j=i
        return ins
s=open(ROOT+'src/server/MapData/Westside/Streets.luau').read()
J=json.loads(s[s.index('[==[')+4:s.rindex(']==]')])
h=np.load(OUT+'/h.npy')
ox,oz,c=-2208.8,-2257.74,12.0
S=4/c   # px per stud *? -> 1px = 3 studs
K=c/3   # px per cell
O=np.array([-747.0,0.0]); U=np.array([0.668,0.744]); V=np.array([0.744,-0.668])
base=Image.open(OUT+'/base2.png').convert('RGB')
W,Hh=int(h.shape[1]*4),int(h.shape[0]*4)
base=base.resize((W,Hh),Image.BILINEAR)
water=[Path(np.array(w).reshape(-1,2)) for w in J['water'] if len(w)>=6]
def world(u,v): return O+u*U+v*V
def px(u,v):
    p=world(u,v); return ((p[0]-ox)/3,(p[1]-oz)/3)
def H(u,v):
    p=world(u,v); i=int((p[0]-ox)/c); k=int((p[1]-oz)/c)
    if 0<=i<h.shape[1] and 0<=k<h.shape[0]: return h[k,i]
    return None
def wet(u,v):
    p=world(u,v); hh=H(u,v)
    return hh is None or hh<0.5 or any(w.contains_point(p) for w in water)
img=base.copy()
ov=Image.new('RGBA',img.size,(0,0,0,0)); d=ImageDraw.Draw(ov)
def poly_uv(pts,**kw): d.polygon([px(*p) for p in pts],**kw)
def rect(u0,v0,u1,v1,**kw): poly_uv([(u0,v0),(u1,v0),(u1,v1),(u0,v1)],**kw)

SC=2.0
ox,oz,c=-2208.8*SC,-2257.74*SC,12.0*SC
O=np.array([-747.0*SC,0.0])
water=[Path(np.array(w).reshape(-1,2)*SC) for w in J['water'] if len(w)>=6]
PXS=3*SC
def px(u,v):
    p=world(u,v); return ((p[0]-ox)/PXS,(p[1]-oz)/PXS)
EXT=2700  # studs extra al este
EXTPX=int(EXT/PXS)
import random
random.seed(3)
bw,bh=img.size
col_edge=np.array(img.convert('RGB'))[:, -40:-5].reshape(-1,3).mean(0)
newimg=Image.new('RGB',(bw+EXTPX,bh),tuple(int(c) for c in col_edge))
arr=np.array(newimg).astype(np.int16)
noise=(np.random.RandomState(1).rand(bh//8+1,(bw+EXTPX)//8+1)*14-7)
noise=np.kron(noise,np.ones((8,8)))[:bh,:bw+EXTPX]
arr+=noise[...,None].astype(np.int16)
newimg=Image.fromarray(arr.clip(0,255).astype(np.uint8)); newimg.paste(img.convert('RGB'),(0,0))
# suavizar junta
strip=newimg.crop((bw-30,0,bw+30,bh)).filter(ImageFilter.GaussianBlur(10)); newimg.paste(strip,(bw-30,0))
img=newimg
ov=Image.new('RGBA',img.size,(0,0,0,0)); d=ImageDraw.Draw(ov)
_H=H
XMAX=ox+h.shape[1]*c
def H(u,v):
    r=_H(u,v)
    if r is not None: return r
    p=world(u,v)
    if XMAX<=p[0]<=XMAX+EXT and oz<=p[1]<=oz+h.shape[0]*c: return 20.0
    return None

VAR=sys.argv[1] if len(sys.argv)>1 else 'v5e'
def dseg(p,a,b):
    ax,ay=a;bx,by=b;px_,py_=p;dx,dy=bx-ax,by-ay;L=dx*dx+dy*dy or 1
    t=max(0,min(1,((px_-ax)*dx+(py_-ay)*dy)/L)); return math.hypot(ax+t*dx-px_,ay+t*dy-py_)
def dpoly(p,pts): return min(dseg(p,pts[i],pts[i+1]) for i in range(len(pts)-1))
def smooth(p,n=12,closed=False):
    out=[]; m=len(p)
    rng=range(m) if closed else range(m-1)
    for i in rng:
        g=lambda k:p[k%m] if closed else p[max(0,min(m-1,k))]
        p0,p1,p2,p3=g(i-1),g(i),g(i+1),g(i+2)
        for k in range(n):
            t=k/n;t2=t*t;t3=t2*t
            out.append(tuple(0.5*((2*p1[j])+(-p0[j]+p2[j])*t+(2*p0[j]-5*p1[j]+4*p2[j]-p3[j])*t2+(-p0[j]+3*p1[j]-3*p2[j]+p3[j])*t3) for j in range(2)))
    out.append(p[0] if closed else p[-1]); return out
def lin(a,b,n=30): return [(a[0]+(b[0]-a[0])*i/n,a[1]+(b[1]-a[1])*i/n) for i in range(n+1)]
streets=[]; blockers=[]; BLOCKS=[]; HOUSES=[]
COL={'mix':(240,175,110),'city':(95,105,125),'noche':(190,70,150),'loc':(235,150,70),'casas':(240,225,170),'edif':(150,160,190),'hotel':(110,175,170),'taller':(150,150,140)}

import random
RNG=random.Random(7)
def shade(c,k): return tuple(max(0,min(255,int(x*k))) for x in c)
def lots(u0,v0,u1,v1,col):
    base=COL[col]; W=u1-u0; Hh=v1-v0
    ground=shade(base,0.62)+(255,)
    rect(u0,v0,u1,v1,fill=ground)
    def B(a0,b0,a1,b1,k=1.0): rect(a0,b0,a1,b1,fill=shade(base,k*RNG.uniform(0.92,1.08))+(255,))
    if col=='mix':     # junto a la playa: fila de locales mirando al bulevar, pisos detrás
        dv=min(45,Hh*0.4); u=u0
        while u<u1-10:
            w=RNG.choice([18,22,26,30,40]); B(u+2,v0+3,min(u+w,u1)-2,v0+dv,1.15); u+=w
        u=u0
        while u<u1-20:
            w=RNG.uniform(45,80); B(u+5,v0+dv+10,min(u+w,u1)-5,v1-RNG.uniform(5,25),0.9); u+=w
    elif col=='edif':  # residenciales: manzana perimetral con patio interior, a veces partida
        n=1 if W<200 else RNG.choice([1,2,2])
        for i in range(n):
            a0=u0+W*i/n+(6 if i else 0); a1=u0+W*(i+1)/n-(6 if i<n-1 else 0)
            t=RNG.uniform(28,40)
            B(a0,b0:=v0,a1,v0+t); B(a0,v1-t,a1,v1); B(a0,v0+t,a0+t,v1-t); B(a1-t,v0+t,a1,v1-t)
            if RNG.random()<0.5: rect(a0+t+8,v0+t+8,a1-t-8,v1-t-8,fill=(120,165,95,255))  # patio verde
    elif col=='city':  # oficinas: 1-2 torres grandes sobre zócalo, con plaza
        if RNG.random()<0.3:   # una torre y una plaza
            pu=u0+W*RNG.uniform(0.45,0.6)
            rect(u0+6,v0+6,pu,v1-6,fill=(200,195,180,255)); B(u0+W*0.08,v0+Hh*0.2,pu-12,v1-Hh*0.2,0.85)
            B(pu+10,v0+8,u1-8,v1-8,1.1)
        else:
            m=u0+W*RNG.uniform(0.4,0.6)
            for a0,a1 in ((u0,m-6),(m+6,u1)):
                B(a0+4,v0+4,a1-4,v1-4,1.15)                   # zócalo
                g=RNG.uniform(10,22); B(a0+g,v0+g,a1-g,v1-g,0.8)  # torre
    elif col=='hotel': # hoteles: edificio grande con piscina
        B(u0+8,v0+8,u1-8,v0+Hh*0.45); rect(u0+W*0.3,v0+Hh*0.6,u0+W*0.7,v1-15,fill=(90,170,220,255))
    elif col=='casas': # casas: dos filas con patio trasero
        for va,vb in ((v0+6,v0+Hh*0.4),(v1-Hh*0.4,v1-6)):
            u=u0
            while u<u1-15:
                w=RNG.uniform(28,40); B(u+4,va,min(u+w,u1)-4,vb); u+=w
    else: B(u0,v0,u1,v1)
def cuts(x0,x1,step):
    n=max(1,round((x1-x0)/step)); w=[RNG.uniform(0.6,1.5) for _ in range(n)]; t=sum(w)
    out=[x0]; 
    for k in w: out.append(out[-1]+(x1-x0)*k/t)
    return out
def zone(u0,u1,v0,v1,su,sv,sw,col,mask=None,streetsOn=True):
    us=cuts(u0,u1,su); vs=cuts(v0,v1,sv)
    merged=set()   # (a,b): sin calle entre la celda a y a+1 de la fila b -> manzana más grande
    for b in range(len(vs)-1):
        for a in range(len(us)-2):
            if RNG.random()<0.22 and (a-1,b) not in merged: merged.add((a,b))
    cells=[]
    for b in range(len(vs)-1):
        a=0
        while a<len(us)-1:
            a2=a
            while (a2,b) in merged: a2+=1
            cells.append((us[a],us[a2+1],vs[b],vs[b+1])); a=a2+1
    for cu0,cu1,cv0,cv1 in cells:
            pu0=cu0+sw/2+8; pu1=cu1-sw/2-8; pv0=cv0+sw/2+8; pv1=cv1-sw/2-8
            cpt=((pu0+pu1)/2,(pv0+pv1)/2)
            pts=[(pu0,pv0),(pu1,pv0),(pu1,pv1),(pu0,pv1),cpt]
            if any(wet(*p) for p in pts): continue
            if mask and not all(mask(*p) for p in pts): continue
            r=min(pu1-pu0,pv1-pv0)/2
            if any(dpoly(cpt,bl)<r+w/2 for bl,w in blockers): continue
            rect(pu0-8,pv0-8,pu1+8,pv1+8,fill=(190,190,185,255)); lots(pu0,pv0,pu1,pv1,col); BLOCKS.append((pu0,pv0,pu1,pv1,col))
    if not streetsOn: return
    for a,u in enumerate(us):
        for b in range(len(vs)-1):
            if (a-1,b) in merged: continue
            seg=[(u,vs[b]+t*(vs[b+1]-vs[b])/10) for t in range(11)]
            add_masked(seg,sw,mask)
    for v in vs:
        seg=[(u0+t*(u1-u0)/40,v) for t in range(41)]
        add_masked(seg,sw,mask)
def add_masked(seg,sw,mask):
    cur=[]
    for p in seg:
        if (mask is None or mask(*p)):
            cur.append(p)
        else:
            if len(cur)>1: streets.append(('calle',cur,sw))
            cur=[]
    if len(cur)>1: streets.append(('calle',cur,sw))
def serp(u0,v0,u1,v1,n,amp): return [(u0+(u1-u0)*i/80+amp*math.sin(i/80*math.pi*n), v0+(v1-v0)*i/80) for i in range(81)]
def common_hills():
    hs=[]
    for k,u in enumerate(range(-2700,-1449,250)): hs.append(serp(u+300,300,u-200,2300,6+k%3,90))
    for k,v in enumerate(range(2300,3500,230)): hs.append([(u,v+55*math.sin(u/170+k)) for u in range(-1300,1001,25)])
    for u in range(-1150,1000,380): hs.append(serp(u,2250,u+120,3500,4,60))
    hs.append(serp(2900,300,3300,1000,3,80)); return hs
spur=None
auto=smooth([(p[0]*2,p[1]*2) for p in [(-2400,1300),(-1700,1850),(-900,2200),(0,2250),(650,2120),(1000,1750),(1250,1440),(1900,1420),(2250,1150),(2330,700),(2300,300)]])
bridge=[(4600,600),(5800,600)]
coast=[(-5200+t*490,400) for t in range(20)]+[(4300,400),(4600,600)]
# --- bahía detrás de la franja de playa ---
LC=(2300,2330); LA,LB=1250,330
def lake_pt(t,k=1.0):
    r=1+0.12*math.sin(3*t)+0.08*math.sin(5*t+1)+0.05*math.sin(9*t+2)
    return (LC[0]+LA*r*k*math.cos(t), LC[1]+LB*r*k*math.sin(t))
bay=[lake_pt(i/120*2*math.pi) for i in range(120)]
chan=smooth([(3300,2450),(3800,2250),(4300,1900),(4650,1500),(4850,1150)],10)
def buf(pl,w):
    L_=[];R_=[]
    for i,p in enumerate(pl):
        q=pl[min(i+1,len(pl)-1)]; o=pl[max(i-1,0)]; du,dv=q[0]-o[0],q[1]-o[1]; n=math.hypot(du,dv) or 1
        L_.append((p[0]-dv/n*w,p[1]+du/n*w)); R_.append((p[0]+dv/n*w,p[1]-du/n*w))
    return L_+R_[::-1]
chanP=buf(chan,70)
for poly in []:
    water.append(Path(np.array([tuple(world(*p)) for p in poly])))
isl=[]
def inIsl(u,v): return any(((u-c[0])/a_)**2+((v-c[1])/b_)**2<1 for c,a_,b_ in isl)
_wet=wet
def wet(u,v): return False if inIsl(u,v) else _wet(u,v)
for poly in []:
    d.polygon([px(*p) for p in poly],fill=(75,135,165,255))

for (cu_,cv_),a_,b_ in isl:
    d.polygon([px(cu_+a_*math.cos(t/40*2*math.pi)*(1+0.1*math.sin(3*t/40*6.28)),cv_+b_*math.sin(t/40*2*math.pi)) for t in range(40)],fill=(200,190,140,255))
    d.polygon([px(cu_+(a_-30)*math.cos(t/40*2*math.pi),cv_+(b_-30)*math.sin(t/40*2*math.pi)) for t in range(40)],fill=(130,165,95,255))
gran=lin((-3300,1880),(4300,1880),80); media=lin((-3300,2780),(4600,2780),80); alta=lin((-1250,3600),(4450,3600),90)
# 2026-12-27: sin la Y del final; la avenida de playa sigue recta y entra en la marina,
# y una transversal en T la une al bulevar
ocean=lin((-3300,1000),(4300,1000),60)+smooth([(4300,1000),(4550,1150),(4850,1330)])[1:]
blockers+=[(auto,110),(coast,100),(gran,120),(media,100),(alta,100),(ocean,70)]
caus=[]
for u in (1500,3100): q=lin((u,1880),(u,2780),20); streets.append(('avenida',q,90)); blockers.append((q,90))
for u,v1 in ((-3300,2780),(-1250,3600),(-2300,2780)): q=lin((u,400),(u,v1),60); streets.append(('avenida',q,90)); blockers.append((q,90))
for u in (300,1500,3100,3800): q=lin((u,400),(u,1880),20); streets.append(('avenida',q,90)); blockers.append((q,90)); q=lin((u,2780),(u,3600),30); streets.append(('avenida',q,90)); blockers.append((q,90))
q=smooth([(-3700,400),(-3900,1500),(-3700,2400),(-3300,2780)]); streets.append(('avenida',q,80)); blockers.append((q,80))
q=smooth([(-3300,2780),(-2600,3000),(-2000,3150),(-1400,3350),(-900,3600)]); streets.append(('avenida',q,80)); blockers.append((q,80))
specials=[]
title='Propuesta v5c · manzanas con sentido, sin calles sueltas'
CLUB=[(450,780),(-2250,2300)]
for cu_,cv_ in CLUB: blockers.append(([(cu_-400,cv_),(cu_+400,cv_)],470))
blockers.append(([(1080,1440),(1620,1440)],740))
zone(-3000,2500,620,1000,150,190,30,'mix')
zone(-3000,3700,1060,1820,250,190,44,'edif',lambda u,v: not (1020<u<1680 and 1040<v<1840))
zone(-3000,3700,1950,2700,250,190,44,'city')
zone(2500,4300,620,1000,150,190,30,'casas')
zone(-400,1500,2860,3500,300,215,44,'city'); zone(2300,3650,2860,3500,300,215,44,'hotel')
zone(-2300,-400,3700,4500,320,260,44,'edif'); zone(-100,1600,3700,4500,320,260,44,'edif')
specials.append(((1050,1060,1650,1820),(110,170,90)))   # parque central
for cu_,cv_ in CLUB:
    pass
specials.append(((-1100,2860,-500,3500),(230,80,80)))     # mall
# mejoras 2026-12-22: avenida transversal en las manzanas grandes, subida a las colinas,
# entrada a la marina y continuación del bulevar tras el puente
for u,v0,v1 in ((-500,400,1880),):
    q=lin((u,v0),(u,v1),30); streets.append(('avenida',q,80)); blockers.append((q,80))
streets.append(('avenida',smooth([(-4300,400),(-4250,1100),(-4000,1900),(-3700,2450),(-3300,2780)]),70))
q=lin((4300,400),(4300,1000),20); streets.append(('avenida',q,80)); blockers.append((q,80))
streets.append(('bulevar',smooth([(5800,600),(6300,700),(6900,900)]),90))
streets+=[('bulevar',coast,100),('avenida',gran,120),('avenida',media,100),('avenida',alta,100),('avenida',ocean,70)]
extra_round=[(1500+130*math.cos(a/24*2*math.pi),2780+130*math.sin(a/24*2*math.pi)) for a in range(25)]
def common_hills():
    hs=[]
    for k,u in enumerate(range(-5600,-2899,420)): hs.append(serp(u+500,700,u-400,4600,6+k%3,150))
    hs.append(serp(5800,600,6600,2000,3,140))
    for (cu_,cv_),a,b in isl: hs.append([(cu_+(a-70)*math.cos(t/30*2*math.pi),cv_+(b-60)*math.sin(t/30*2*math.pi)) for t in range(31)])
    return hs
L=[(-600,700,'LA CITY · locales y pisos junto a la playa'),(-1700,1500,'LA CITY · edificios residenciales'),(-1300,2330,'LA CITY · oficinas y torres'),
   (450,300,'CLUB 1'),(-2250,2650,'CLUB 2'),(1350,1600,'PARQUE'),(-800,3180,'MALL'),(550,3180,'OFICINAS'),(3150,3180,'HOTELES / CONCESIONARIO'),
   (3400,810,'CASAS 1 · PLAYA'),(-3500,1000,'CASAS 2 · COLINAS'),(-300,5600,'futura expansión: más ciudad (después)'),
   (4200,5900,'AEROPUERTO (zona nueva del mapa)'),(5300,1500,'MARINA'),(-1350,4100,'EDIFICIOS (meseta)'),(2500,4600,'campo libre')]
LS=[(1600,-900,'A  BULEVAR COSTERO · recta de 8.900 studs (~1 min 30 s)'),(-3600,1960,'B  GRAN AVENIDA · 7.500'),(-3700,2860,'G  AVENIDA MEDIA · 7.600'),(4300,3050,'C  AUTOPISTA ELEVADA'),(2500,4250,'3 accesos al aeropuerto'),(5200,740,'D  PUENTE DE LA MARINA')]
def common_hills():
    hs=[]
    for k,u in enumerate(range(-5600,-2899,420)): hs.append(serp(u+500,700,u-400,4600,6+k%3,150))
    hs.append(serp(5800,600,6600,2000,3,140)); return hs
hills=common_hills()
for p in hills:
    for i in range(0,len(p)-1,2):
        u,v=p[i]; u2,v2=p[i+1]; du,dv=u2-u,v2-v; Lh=math.hypot(du,dv) or 1
        for side in (-1,1):
            q=(u-dv/Lh*side*42, v+du/Lh*side*42)
            if not wet(*q) and not any(dpoly(q,bl)<w/2+20 for bl,w in blockers[:4]) : (rect(q[0]-12,q[1]-12,q[0]+12,q[1]+12,fill=(235,225,205,255),outline=(150,90,70,255)), HOUSES.append(q))
    streets.append(('colina',p,26))
for (u0,v0,u1,v1),col in specials:
    rect(u0,v0,u1,v1,fill=(190,190,185,255)); rect(u0+18,v0+18,u1-18,v1-18,fill=col+(255,))
def segs(pts):
    out=[];cur=[]
    for p in pts:
        if H(*p) is not None: cur.append(p)
        else:
            if len(cur)>1: out.append(cur)
            cur=[]
    if len(cur)>1: out.append(cur)
    return out
def line(pts,w,col,clip=True):
    for sg in (segs(pts) if clip else [pts]):
        d.line([px(*p) for p in sg],fill=col,width=max(1,int(w/PXS)),joint='curve')
order={'colina':0,'calle':1,'avenida':2,'bulevar':3}

def _near(p,j):
    k,q,w=streets[j]
    return dpoly(p,q)<w/2+12
def prune():
    for _ in range(3):
        new=[]
        for i,(k,q,w) in enumerate(streets):
            if k!='calle': new.append((k,q,w)); continue
            others=[j for j in range(len(streets)) if j!=i]
            hit=[any(dpoly(p,streets[j][1])<w/2+streets[j][2]/2+4 for j in others) for p in q]
            if not any(hit): continue
            a=hit.index(True); b=len(q)-1-hit[::-1].index(True)
            if b-a>=1: new.append((k,q[a:b+1],w))
        streets[:]=new
prune()
for kind,pts,w in sorted(streets,key=lambda s:order[s[0]]):
    line(pts,w+10,(200,200,195,255)); line(pts,w,(58,58,62,255))
for kind,pts,w in streets:
    if kind in('avenida','bulevar'): line(pts,8,(230,200,60,255))
# glorieta / plaza
d.polygon([px(*p) for p in extra_round],fill=(58,58,62,255)); 
inner=[((p[0]-extra_round[0][0]*0)+0,p[1]) for p in extra_round]
cxu=sum(p[0] for p in extra_round[:-1])/(len(extra_round)-1); cxv=sum(p[1] for p in extra_round[:-1])/(len(extra_round)-1)
d.polygon([px(cxu+(p[0]-cxu)*0.55,cxv+(p[1]-cxv)*0.55) for p in extra_round],fill=(120,170,90,255))
img=Image.alpha_composite(img.convert('RGBA'),ov)
sh=Image.new('RGBA',img.size,(0,0,0,0)); ds=ImageDraw.Draw(sh)
spur=smooth([(2000,3500),(2400,4100),(2900,4600),(3400,4900)])
ap2=smooth([(4300,1880),(4600,2700),(4400,3700),(4200,4500),(4000,4950)])
ap3=smooth([(1600,3600),(2100,4300),(2600,4800),(3000,5050),(3300,5100)])
for P in [auto,bridge,spur]+caus: ds.line([(x+10,y+12) for x,y in [px(*p) for p in P]],fill=(0,0,0,110),width=34,joint='curve')
sh=sh.filter(ImageFilter.GaussianBlur(5)); img=Image.alpha_composite(img,sh)
ov=Image.new('RGBA',img.size,(0,0,0,0)); d=ImageDraw.Draw(ov)
line(auto,100,(230,230,228,255)); line(auto,86,(80,80,86,255)); line(auto,4,(255,255,255,255))
line(spur,90,(230,230,228,255),False); line(spur,76,(80,80,86,255),False); line(spur,4,(255,255,255,255),False)
for q in (ap2,ap3): line(q,80,(200,200,195,255),False); line(q,68,(58,58,62,255),False); line(q,6,(230,200,60,255),False)
for cw in caus: line(cw,90,(235,235,232,255),False); line(cw,74,(85,85,90,255),False); line(cw,4,(255,255,255,255),False)
line(bridge,100,(235,235,232,255),False); line(bridge,84,(85,85,90,255),False); line(bridge,4,(255,255,255,255),False)
for u in (4900,5400):
    x,y=px(u,600); d.rectangle((x-10,y-26,x+10,y+26),fill=(240,240,240,255),outline=(60,60,60,255))
    for k in range(-3,4):
        x2,y2=px(u+k*90,600); d.line([(x,y),(x2,y2)],fill=(250,250,250,200),width=2)
for cu_,cv_ in CLUB:
    rect(cu_-400,cv_-235,cu_+400,cv_+235,fill=(250,250,250,255))
    rect(cu_-390,cv_-225,cu_+390,cv_+225,fill=(225,210,170,255))
    rect(cu_-170,cv_-120,cu_+170,cv_+120,fill=(190,60,160,255))
    rect(cu_+200,cv_-200,cu_+370,cv_+200,fill=(120,120,124,255))
    for k in range(5): rect(cu_-370,cv_-200+k*82,cu_-220,cv_-200+k*82+55,fill=(235,150,70,255))
rect(2900,4850,5500,6800,fill=(205,205,180,255))
for vv in (5500,6250):
    rect(3150,vv,5300,vv+150,fill=(70,70,72,255))
    for u in range(3250,5200,120): rect(u,vv+72,u+60,vv+78,fill=(255,255,255,255))
    rect(3150,vv-120,5300,vv-80,fill=(95,95,98,255))
    for u in (3400,4200,5000): rect(u,vv-80,u+30,vv,fill=(95,95,98,255))
rect(3000,4950,4300,5200,fill=(185,195,210,255)); rect(3000,5200,4500,5330,fill=(150,150,155,255))
rect(4500,4950,5300,5250,fill=(120,120,124,255))
rect(-1520,-320,-1320,120,fill=(150,110,70,255))
line([(-3900,240),(4300,240)],16,(225,205,160,255))
img=Image.alpha_composite(img,ov)
d=ImageDraw.Draw(img)
F=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',26); Fs=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',20)
def label(u,v,t,f=F,col=(255,255,255)):
    x,y=px(u,v); bb=d.textbbox((x,y),t,font=f,anchor='mm')
    sh=0
    if bb[2]>img.size[0]-4: sh=img.size[0]-4-bb[2]
    if bb[0]<4: sh=4-bb[0]
    bb=(bb[0]+sh,bb[1],bb[2]+sh,bb[3])
    d.rounded_rectangle((bb[0]-6,bb[1]-4,bb[2]+6,bb[3]+4),6,fill=(20,20,25,200)); d.text((x+sh,y),t,font=f,fill=col,anchor='mm')
for u,v,t in L: label(u,v,t)
for u,v,t in LS: label(u,v,t,Fs,(255,225,90))
label(-1420,-460,'Muelle')
x0,y0=40,img.size[1]-70; d.rectangle((x0-10,y0-34,x0+1000/PXS+10,y0+16),fill=(20,20,25,200)); d.line((x0,y0,x0+1000/PXS,y0),fill=(255,255,255),width=5); d.text((x0,y0-30),'1.000 studs',font=Fs,fill=(255,255,255))
bb=d.textbbox((0,0),title,font=F); d.rectangle((0,0,img.size[0],bb[3]+20),fill=(20,20,25,220)); d.text((img.size[0]//2,(bb[3]+20)//2),title,font=F,fill=(255,255,255),anchor='mm')
img.convert('RGB').save(OUT+'/boceto.png'); print('ok',VAR)

# ---------- exportar a datos del juego (unidades de datos = studs de juego / 2) ----------
def W2(p):
    w=world(*p); return [round(float(w[0])/2,1), round(float(w[1])/2,1)]
KIND={'calle':('secondary',22),'avenida':('primary',40),'bulevar':('trunk',45),'colina':('residential',14)}
roads=[]
RC,RR=(1500,2780),220   # glorieta del centro: las avenidas terminan en el anillo
def cutring(pts):
    out=[];cur=[]
    for p in pts:
        if math.hypot(p[0]-RC[0],p[1]-RC[1])<RR:
            if cur:
                q=cur[-1]; d=math.hypot(q[0]-RC[0],q[1]-RC[1]) or 1
                cur.append((RC[0]+(q[0]-RC[0])*RR/d,RC[1]+(q[1]-RC[1])*RR/d))
                if len(cur)>1: out.append(cur)
            cur=[]
        else:
            if not cur and out is not None and len(out)+len(cur)>=0 and p is not pts[0]:
                d=math.hypot(p[0]-RC[0],p[1]-RC[1]) or 1
                cur.append((RC[0]+(p[0]-RC[0])*RR/d,RC[1]+(p[1]-RC[1])*RR/d))
            cur.append(p)
    if len(cur)>1: out.append(cur)
    return out
def addroad(k,w,pts,clip=True,b=False,extra=None,ring=True):
    if ring and not b:
        parts=cutring(pts)
        if len(parts)!=1 or len(parts[0])!=len(pts):
            for q in parts: addroad(k,w,q,clip,b,extra,False)
            return
    for sg in (segs(pts) if clip else [pts]):
        if len(sg)<2: continue
        q=[sg[0]]
        for p in sg[1:]:
            if math.hypot(p[0]-q[-1][0],p[1]-q[-1][1])>=40 or p is sg[-1]: q.append(p)
        flat=[c for p in q for c in W2(p)]
        r={'k':k,'w':w,'p':flat}
        if b: r['b']=True
        if extra: r.update(extra)
        roads.append(r)
# Caleb (2026-12-22): solo las carreteras grandes; dentro de cada manzana grande, terreno
# (sin calles de barrio ni parcelas). SOLO_GRANDES=0 exporta también lo de dentro.
SOLO=os.environ.get('SOLO_GRANDES','1')=='1'
for kind,pts,w in streets:
    if SOLO and kind in ('calle','colina'): continue
    k,ww=KIND[kind]
    if kind=='avenida' and w>=110: ww=50
    if kind=='calle': ww=max(16,round(w/2))
    addroad(k,ww,pts)
# autopista elevada (28 studs sobre el suelo) sin cruces a nivel; rampas al aeropuerto y a la avenida alta
addroad('motorway',40,auto,b=True,extra={'e':14})
addroad('motorway_link',24,spur,False,b=True,extra={'ramp':'a'})
addroad('motorway_link',20,smooth([(700,4372),(720,4000),(700,3600)]),False,b=True,extra={'ramp':'a'})
for q in (ap2,ap3): addroad('primary',34,q,False)
addroad('trunk',45,bridge,False,True)
for cw in caus: addroad('primary',40,cw,False,True)
addroad('primary',36,[(RC[0]+RR*math.cos(a/36*2*math.pi),RC[1]+RR*math.sin(a/36*2*math.pi)) for a in range(37)],ring=False)
ROT=math.degrees(math.atan2(U[1],U[0]))
plots=[]
def addplot(u0,v0,u1,v1,h,use):
    c=W2(((u0+u1)/2,(v0+v1)/2)); plots.append([c[0],c[1],round((u1-u0)/2,1),round((v1-v0)/2,1),round(ROT,2),h,use])
HUSE={'mix':'locales','edif':'residencial','city':'oficinas','hotel':'hotel','casas':'casas'}
HH={'mix':30,'edif':60,'city':120,'hotel':70,'casas':18}
if not SOLO:
  for u0,v0,u1,v1,col in BLOCKS: addplot(u0,v0,u1,v1,HH[col],HUSE[col])
  for q in HOUSES: addplot(q[0]-12,q[1]-12,q[0]+12,q[1]+12,16,'casas')
if not SOLO:
  for (u0,v0,u1,v1),col in specials: addplot(u0,v0,u1,v1,20,'parque' if col[1]>150 else 'mall')
if not SOLO:
  for cu_,cv_ in CLUB: addplot(cu_-400,cv_-235,cu_+400,cv_+235,30,'club')
pois=[{'id':'centro','label':'Centro','p':W2((1350,1440))},{'id':'paseo','label':'Paseo de la playa','p':W2((-600,560))},
      {'id':'muelle','label':'Muelle','p':W2((-1420,-100))},{'id':'marina','label':'Marina','p':W2((5300,1500))},{'id':'aeropuerto','label':'Aeropuerto','p':W2((4000,5500))}]
apt=[W2(p) for p in [(2900,4850),(5500,4850),(5500,6800),(2900,6800)]]
out={'layout':'reforma-v5e','roads':roads,'plots':plots,'pois':pois,'airport':apt,'extendEast':EXT/2}
# 2026-12-27 (Caleb): sin el lago junto a la avenida de playa ni el canal junto a la marina.
# De las aguas de OSM solo queda la dársena de la marina (la que llega al mar); el canal se
# rellena con el relieve de alrededor ('fill'). 'flat': zonas de edificios casi llanas
# (rectángulos u0,v0,u1,v1 en el marco u/v; unidades de datos).
WATER_KEEP=[1]
WATER_FILL=[2]
osmw=j_water=json.loads(open(ROOT+'src/server/MapData/Westside/Streets.luau').read().split('[==[')[1].split(']==]')[0])['water']
out['water']=[osmw[i] for i in WATER_KEEP]
out['fill']=[osmw[i] for i in WATER_FILL]
out['frame']={'o':[float(O[0])/2,float(O[1])/2],'u':[float(U[0]),float(U[1])],'v':[float(V[0]),float(V[1])]}
out['flat']=[[u0/2,v0/2,u1/2,v1/2] for u0,v0,u1,v1 in ((-3300,550,4500,3650),(-2400,3650,1800,4500))]
out['attribution']='Trazado propio (boceto v5e, tools/reforma). Relieve: ver TerrainInfo'
txt=json.dumps(out,separators=(',',':'))
open(ROOT+'src/server/MapData/Westside/Reforma.luau','w').write("-- Generado por tools/reforma/trazado.py. No editar a mano.\n-- Trazado nuevo de calles y manzanas (prueba solo dev, Caleb 2026-12-22).\nreturn [==["+txt+"]==]\n")
print('roads',len(roads),'plots',len(plots))
