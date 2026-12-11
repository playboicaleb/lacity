"""python3 atlas.py piloto > atlas.html. Solo biblioteca estándar."""
import base64
import sys
import re
from pathlib import Path

source = Path(__file__).with_name("camera.luau").read_text()
root = Path(sys.argv[1])
roads = [list(map(int, row.split(','))) for row in
         (root / 'mini.txt').read_text().strip().strip(';').split(';')]
views = [
    ('Sector', 'Avenida de aparición. Doble línea central y palmeras.'),
    ('Conductor', 'Una planta sobresale en el carril, a la izquierda del centro de la imagen.'),
    ('Cruce', 'El ramal desde las líneas blancas cambia de anchura antes del paso elevado.'),
    ('Detalle', 'Bordes angulares y transición a un tablero claro. La imagen no demuestra un hueco.'),
    ('Acceso', 'La vista oblicua confirma el cambio de contorno sobre la vía inferior.'),
]
print("""<!doctype html><html lang="es"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>LaCity · Westside</title>
<style>body{max-width:980px;margin:auto;padding:4%;background:#101b27;color:#eff6fa;font:17px/1.5 system-ui}
a,small{color:#72e3cb}svg,img{width:100%;border-radius:12px}svg{max-height:74vh;background:#17293b}
article{margin:3em 0}h1{font-size:2.6em;margin:.2em 0}nav a{margin-right:1em}</style>
<small>LACITY　/　WESTSIDE　　11 DIC 2026</small><h1>Inspección vial</h1>
<nav id="indice">""")
for name, _ in views:
    print(f'<a href="#{name}">{name}</a>')
print(f'</nav><p>Esquema MiniMap · {len(roads)} tramos · Norte ↑ · Cada celda mide 1 000 × 1 000 studs. Los círculos indican cámaras.</p>')
print('<svg viewBox="-4450 -5450 9700 10900" font-size="220" fill="white">')
for i in range(10):
    z = -5000+i*1000
    print(f'<path stroke="#567082" stroke-width="9" d="M-4000 {z}h9000 M{z+1000} -5000v10000"/>')
    print(f'<text x="-4390" y="{z+600}">{i+1}</text>')
    if i < 9:
        print(f'<text x="{z+1400}" y="-5100">{chr(65+i)}</text>')
for x,z,u,v,w in roads:
    print(f'<path stroke="#a6bed0" stroke-width="{w}" stroke-linecap="round" d="M{x} {z}L{u} {v}"/>')
for name,_ in views:
    values = re.search(name+r'\s*=\s*\{([^}]+)',source)[1]
    x,y,z,*target = map(int,values.strip().strip(',').split(','))
    print(f'<a href="#{name}"><circle cx="{x}" cy="{z}" r="55" fill="#ff805d"><title>{name}</title></circle></a>')
print('</svg><p>Datos © OpenStreetMap contributors (ODbL) · Relieve AWS Terrain Tiles / USGS. Solo C3 y C4 tienen capturas. La proyección radial varía la escala geográfica.</p>')
for name,caption in views:
    if root.resolve() != Path(__file__).with_name("piloto").resolve():
        caption = "Nueva toma pendiente de revisión visual."
    data = base64.b64encode((root / (name+'.jpg')).read_bytes()).decode()
    coords = re.search(name+r'\s*=\s*\{([^}]+)',source)[1].strip()
    print(f'<article id="{name}"><a href="#indice">↑ Índice</a><h2>{name}</h2><small>Cámara y objetivo XYZ · {coords} · 60°</small><p>{caption}</p><img alt="{name}" src="data:image/jpeg;base64,{data}"></article>')
print('</html>')
