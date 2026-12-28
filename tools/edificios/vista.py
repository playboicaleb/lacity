"""Fotos del plan de la Memoria tal cual (mismos edificios, parcelas, garajes y calle de atrás que el
juego), para enseñárselas a Caleb antes de publicar. Ejes: X = u (a lo largo de la costa),
Y = v (tierra adentro), en studs. No hay coches aparcados porque el juego aún no los pone.

Uso: python vista.py out/   (MUESTRAS=8 BAJA=1 para una prueba rápida)
"""

import json
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402
import generar as g  # noqa: E402

OUT = sys.argv[-1]
os.makedirs(OUT, exist_ok=True)
RUTA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../src/server/MapData/Westside/Memoria.luau")
txt = open(RUTA).read()
plan = json.loads(txt[txt.index("[==[") + 4 : txt.rindex("]==]")])

s = g.escena_base()
s.cycles.samples = int(os.environ.get("MUESTRAS", 32))
col = s.collection
mat = g.mat
asf = mat("asfalto", (0.10, 0.10, 0.105), 0.85, ruido=0.3)
acera = mat("acera", (0.62, 0.60, 0.56), 0.8, ruido=0.2)
cesped = mat("cesped", (0.22, 0.34, 0.12), 0.9, ruido=0.4)
arena = mat("arena", (0.86, 0.80, 0.68), 0.95, ruido=0.3)
amarillo = mat("linea_amarilla", (0.85, 0.62, 0.10), 0.6)
hormigon = mat("hormigon", (0.70, 0.69, 0.66), 0.8, ruido=0.25)
oscuro = mat("garaje_dentro", (0.07, 0.07, 0.075), 0.9)
azul = mat("cartel_p", (0.05, 0.25, 0.75), 0.4, emis=((0.1, 0.35, 1.0), 2))
mar = mat("mar", (0.03, 0.30, 0.34), 0.03)
copa = mat("copa", (0.12, 0.24, 0.07), 0.8, ruido=0.5)
tronco = mat("tronco_arbol", (0.30, 0.24, 0.18), 0.9)
rng = random.Random(5)
mm = g.Malla("escena")

U0, U1 = -3400, 2600
mm.caja(cesped, U0 - 4000, 300, U1 + 4000, 6000, -2, -0.2)
mm.caja(arena, U0 - 4000, -200, U1 + 4000, 300, -2, -0.2)
mm.caja(mar, U0 - 9000, -9000, U1 + 9000, -200, -2.5, -1.2)


def cinta(m, pts, ancho, z0, z1):
	for (ua, va), (ub, vb) in zip(pts, pts[1:]):
		d = math.hypot(ub - ua, vb - va)
		if d < 0.1:
			continue
		nx, ny = -(vb - va) / d * ancho / 2, (ub - ua) / d * ancho / 2
		mm.prisma(m, [(ua + nx, va + ny), (ub + nx, vb + ny), (ub - nx, vb - ny), (ua - nx, va - ny)], z0, z1)


# calles del mapa cercanas a la franja (Reforma x2) y la calle de atrás de la Memoria
ruta = os.path.join(os.path.dirname(RUTA), "Reforma.luau")
t2 = open(ruta).read()
ref = json.loads(t2[t2.index("[==[") + 4 : t2.rindex("]==]")])
for r in ref["roads"] + plan["calles"]:
	esc = 1 if r in plan["calles"] else 2
	p = [c * esc for c in r["p"]]
	pts = [g.uv(p[i], p[i + 1]) for i in range(0, len(p), 2)]
	if not any(U0 - 300 < u < U1 + 300 and 0 < v < 1500 for u, v in pts):
		continue
	w = r["w"] * esc
	cinta(acera, pts, w + 2 * g.ACERA, -1, 0.7)
	cinta(asf, pts, w, -1, 0.75)
	if r["k"] in ("primary", "secondary", "tertiary", "trunk"):
		cinta(amarillo, pts, 1.4, 0.75, 0.8)

marco = plan["marco"]


def garaje(e):
	"""Como MemoriaService.buildGarage: forjados, antepechos, lamas, boca y cartel P."""
	gg = e["garaje"]
	u0, v0, u1, v1 = gg["uv"]
	H, L = gg["alto"], gg["niveles"]
	lam = mat(f"lama{len(e['id']) % 5}", [(0.81, 0.79, 0.75), (0.59, 0.44, 0.31), (0.24, 0.24, 0.26), (0.38, 0.50, 0.32), (0.89, 0.87, 0.84)][len(e["id"]) % 5], 0.6)
	mm.caja(oscuro, u0 + 1, v0 + 1, u1 - 1, v1 - 1, 0, 0.4)
	boca_v = v1 if gg["boca"] > 0 else v0
	mu = u0 + 6 + 14
	for k in range(L + 1):
		z = k * H
		mm.caja(hormigon, u0, v0, u1, v1, z - 1.2, z)
		if k < L:
			mm.caja(oscuro, u0 + 2, v0 + 2, u1 - 2, v1 - 2, z, z + 0.3)
		for a, b in ((v0, v0 + 1), (v1 - 1, v1)):
			if k == 0 and (a == boca_v or b == boca_v):
				mm.caja(hormigon, u0, a, mu - 14, b, z, z + 3.2)
				mm.caja(hormigon, mu + 14, a, u1, b, z, z + 3.2)
			else:
				mm.caja(hormigon, u0, a, u1, b, z, z + 3.2)
		mm.caja(hormigon, u0, v0, u0 + 1, v1, z, z + 3.2)
		mm.caja(hormigon, u1 - 1, v0, u1, v1, z, z + 3.2)
		if k == L:
			break
		uu = u0 + 4
		while uu < u1 - 4:
			if not (k == 0 and abs(uu - mu) < 16):
				for vv in (v0 - 0.8, v1):
					mm.caja(lam, uu, vv, uu + 1.2, vv + 0.8, z + 3.2, z + H - 1.2)
			uu += 8
		vv = v0 + 4
		while vv < v1 - 4:
			for uu in (u0 - 0.8, u1):
				mm.caja(lam, uu, vv, uu + 0.8, vv + 1.2, z + 3.2, z + H - 1.2)
			vv += 8
	mm.caja(azul, mu - 5, boca_v - 0.3 + (1.5 if gg["boca"] > 0 else -1.5), mu + 5, boca_v + 0.3 + (1.5 if gg["boca"] > 0 else -1.5), H - 1, H + 7)
	a0, a1 = gg["acceso"]
	mm.caja(asf, mu - 14, min(a0, a1), mu + 14, max(a0, a1), -1, 0.78)
	return mu, boca_v


def arbol(u, v, h):
	r = h * 0.38
	mm.caja(tronco, u - 1, v - 1, u + 1, v + 1, 0, h * 0.75)
	for k in range(4):
		a = k * 1.7 + rng.random()
		bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r * rng.uniform(0.55, 0.8), location=(u + math.cos(a) * r * 0.45, v + math.sin(a) * r * 0.45, h * 0.75 + r * rng.uniform(0.1, 0.5)))
		o = bpy.context.active_object
		o.scale.z = 0.75
		o.data.materials.append(copa)


info = {}
for e in plan["edificios"]:
	sobre = 0
	if e.get("garaje"):
		info[e["id"]] = garaje(e)
		sobre = e.get("sobre", 0)
	if e["arquetipo"] == "garaje_publico":
		continue
	g.CON_PISCINA = e.get("piscina", False)
	m, _ = g.crear_edificio(g.TODOS[e["arquetipo"]], e["id"], e["semilla"], e["entrable"], e.get("jardin", False))
	cu, cv = g.uv(*e["p"])
	objs = m.crear(col)
	for x in getattr(m, "extras", []):
		objs += x.crear(col)
	for o in objs:
		o.location = (cu, cv, sobre)
	info.setdefault(e["id"], (cu, cv))
for mk in plan["marcas"]:
	u, v = g.uv(*mk["p"])
	if not (U0 < u < U1):
		continue
	if mk["t"] == "arbol":
		arbol(u, v, mk["h"])
	elif mk["t"] == "palmera" and mk.get("lote"):
		g.palmera(col, u, v, rng)
mm.crear(col)

# jugador y coche para la escala (Urus a 4,8 studs/m)
pod = next(e for e in plan["edificios"] if e.get("parking") == "podio")
pil = next(e for e in plan["edificios"] if e.get("parking") == "pilares")
jar = next(e for e in plan["edificios"] if e.get("jardin"))
mu, bv = info[pod["id"]]
g.avatar(col, mu + 22, g.CALLE_V - 30)
pu = (pil["lote"][0] + pil["lote"][2]) / 2
ju = (jar["lote"][0] + jar["lote"][2]) / 2
tomas = [
	("aerea", (pod["lote"][2] + 700, -500, 900), ((pod["lote"][0] + pod["lote"][2]) / 2, 700, 60), 30),
	("calle", (mu - 200, g.CALLE_V - 6, 8), (mu + 300, g.CALLE_V + 10, 40), 20),
	("podio", (mu + 10, g.CALLE_V + 20, 10), (mu, pod["lote"][3] - 30, 18), 22),
	("pilares", (pu + 30, g.CALLE_V - 22, 9), (pu, g.FILA_BARRIO[0] + 40, 14), 22),
	("jardin", (ju + 200, 330, 150), (ju, 600, 60), 26),
]
baja = os.environ.get("BAJA")
s.render.resolution_x, s.render.resolution_y = (640, 360) if baja else (1600, 900)
for nombre, loc, mira, lente in tomas:
	s.camera = g.cam(s, nombre, loc, mira, lente)
	s.render.filepath = f"{OUT}/{nombre}.png"
	bpy.ops.render.render(write_still=True)
