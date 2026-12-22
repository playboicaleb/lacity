# Dibuja en planta lo que exporta Reforma.luau (y, si se pasa, la planta medida en Roblox).
#   python3 tools/reforma/vista.py [planta.json]
import json,os,sys
from PIL import Image,ImageDraw
D=os.path.dirname(os.path.abspath(__file__)); ROOT=os.path.join(D,'..','..')
s=open(os.path.join(ROOT,'src/server/MapData/Westside/Reforma.luau')).read()
J=json.loads(s[s.index('[==[')+4:s.rindex(']==]')])
ox,oz,c,S=-2208.8,-2257.74,12.0,3          # unidades de datos; base2.png = 3 px por celda
base=Image.open(os.path.join(D,'out','base2.png')).convert('RGB')
EXT=int(J['extendEast']/c*S)
img=Image.new('RGB',(base.width+EXT,base.height),(150,150,120)); img.paste(base,(0,0))
d=ImageDraw.Draw(img)
def px(x,z): return ((x-ox)/c*S,(z-oz)/c*S)
d.polygon([px(*p) for p in J['airport']],fill=(205,205,190))
for r in J['roads']:
    p=r['p']; d.line([px(p[i],p[i+1]) for i in range(0,len(p),2)],fill=(235,235,235) if r.get('b') else (60,60,64),width=max(2,int(r['w']/c*S)),joint='curve')
if len(sys.argv)>1:   # planta medida en Roblox (studs de juego = datos x 2), en rojo encima
    P=json.load(open(sys.argv[1]))
    for a in P['segs']:
        d.line([px(a[0]/2,a[1]/2),px(a[3]/2,a[4]/2)],fill=(230,40,40),width=1)
img.save(os.path.join(D,'out','vista.png')); print('ok',img.size)
