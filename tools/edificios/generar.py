"""Edificios de la playa (residencial frente al mar) hechos con Blender sin pantalla (bpy).

Uso:  python generar.py --fotos out/   (renders de prueba)
      python generar.py --glb out/     (un .glb por edificio, para subir por Open Cloud)

Todas las medidas en STUDS, según la norma de escala de docs/sistemas/edificios.md:
avatar R15 = 5,5 studs, 1 m = 3,5 studs, planta = 12 studs, planta baja = 16.
Cada edificio sale de un arquetipo + una semilla: nunca hay dos iguales.
"""

import math
import random
import sys

import bpy
import bmesh
from mathutils import Vector

# --- Norma de escala (no cambiar sin Caleb: docs/sistemas/edificios.md) ---
# 2026-12-28 (Caleb: "todo se ve pequeño", "ni caben los carros"): los edificios pasan a la escala
# de los coches del juego (geometry.wheelbase = batalla real x 4,8). Antes 3,5 studs/m.
M = 4.8  # studs por metro
PLANTA = 15.0  # suelo a suelo (~3,1 m)
PB = 22.0  # planta baja (vestíbulo, locales)
FORJADO = 1.5  # grosor de losa
BARANDA = 5.0  # altura de baranda (~1,05 m)
PUERTA_ALTO, PUERTA_ANCHO = 10.5, 6.0
AVATAR = 5.5
# Tamaño: base y alturas respecto a los números de los arquetipos (pensados a 3,5 studs/m)
HUELLA = 2.05
ALTURA = 1.25
CON_PISCINA = False  # piscina solo en 1 de cada 4 (Caleb): la pone quien llama, con el entrable


def entrable(indice: int, semilla: int) -> bool:
	"""Fórmula de interiores: 1 de cada 4 por grupos de 4 seguidos (estratificado).

	En cada grupo de 4 edificios vecinos exactamente uno es entrable; cuál depende
	de la semilla del barrio, así nunca quedan 3 entrables juntos ni 7 cerrados.
	"""
	grupo = indice // 4
	return indice % 4 == random.Random(semilla * 7919 + grupo).randrange(4)


# ---------------------------------------------------------------- materiales
EXPORTAR = False  # True en --glb: materiales que el exportador glTF entiende (sin nodos procedurales)


def imagen(nombre, w, h, pix):
	"""Crea una imagen de Blender a partir de una lista plana RGBA (0..1), empaquetada en el .glb."""
	img = bpy.data.images.new(nombre, w, h, alpha=True)
	img.pixels = pix
	img.pack()
	return img


def mat_textura(nombre, img, rough_img=None, metal=0.0, rough=0.6, alfa=False):
	m = bpy.data.materials.new(nombre)
	m.use_nodes = True
	nt = m.node_tree
	b = nt.nodes["Principled BSDF"]
	t = nt.nodes.new("ShaderNodeTexImage")
	t.image = img
	nt.links.new(t.outputs["Color"], b.inputs["Base Color"])
	if alfa:
		nt.links.new(t.outputs["Alpha"], b.inputs["Alpha"])
		m.surface_render_method = "BLENDED"
	if rough_img:
		r = nt.nodes.new("ShaderNodeTexImage")
		r.image = rough_img
		r.image.colorspace_settings.name = "Non-Color"
		sep = nt.nodes.new("ShaderNodeSeparateColor")
		nt.links.new(r.outputs["Color"], sep.inputs["Color"])
		nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
		nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
	else:
		b.inputs["Roughness"].default_value = rough
		b.inputs["Metallic"].default_value = metal
	return m


def mat(nombre, color, rough=0.6, metal=0.0, transm=0.0, ruido=0.0, emis=None):
	m = bpy.data.materials.get(nombre)
	if m:
		return m
	if EXPORTAR:
		# Roblox no aplica el color base de glTF sin textura (sale gris): todo lleva una textura
		# de 4x4 de su color. El vidrio de baranda, con alfa (Roblox no tiene transmisión).
		a = 0.35 if transm else 1.0
		return mat_textura(nombre, imagen(nombre, 4, 4, [*color, a] * 16), alfa=bool(transm), rough=rough, metal=metal)
	m = bpy.data.materials.new(nombre)
	m.use_nodes = True
	nt = m.node_tree
	b = nt.nodes["Principled BSDF"]
	b.inputs["Base Color"].default_value = (*color, 1)
	b.inputs["Roughness"].default_value = rough
	b.inputs["Metallic"].default_value = metal
	if transm:
		b.inputs["Transmission Weight"].default_value = transm
		b.inputs["IOR"].default_value = 1.45
	if emis:
		b.inputs["Emission Color"].default_value = (*emis[0], 1)
		b.inputs["Emission Strength"].default_value = emis[1]
	if ruido:
		# variación suave de color (manchas de intemperie del estuco)
		tc = nt.nodes.new("ShaderNodeTexCoord")
		n = nt.nodes.new("ShaderNodeTexNoise")
		n.inputs["Scale"].default_value = 0.04
		n.inputs["Detail"].default_value = 6
		nt.links.new(tc.outputs["Object"], n.inputs["Vector"])
		mix = nt.nodes.new("ShaderNodeMix")
		mix.data_type = "RGBA"
		mix.inputs["Factor"].default_value = ruido
		mix.inputs["A"].default_value = (*color, 1)
		mix.inputs["B"].default_value = (color[0] * 0.82, color[1] * 0.8, color[2] * 0.76, 1)
		nt.links.new(n.outputs["Fac"], mix.inputs["Factor"])
		nt.links.new(mix.outputs["Result"], b.inputs["Base Color"])
		rugo(nt, b, tc)
	return m


def rugo(nt, b, tc, fuerza=0.18):
	"""Relieve fino de estuco / hormigón (grano de ~0,3 studs) + manchas de agua verticales."""
	g = nt.nodes.new("ShaderNodeTexNoise")
	g.inputs["Scale"].default_value = 3.0
	g.inputs["Detail"].default_value = 10
	nt.links.new(tc.outputs["Object"], g.inputs["Vector"])
	bump = nt.nodes.new("ShaderNodeBump")
	bump.inputs["Strength"].default_value = fuerza
	bump.inputs["Distance"].default_value = 0.05
	nt.links.new(g.outputs["Fac"], bump.inputs["Height"])
	nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])


def fachada_png(nombre, pared, cristal, bahia, alto_ventana, sillar, ancho_ventana, px=16):
	"""Una bahía x una planta, repetible: pared, marco de aluminio, parteluz y cristal."""
	w, h = max(8, round(bahia * px)), round(PLANTA * px)
	col, rm = [], []
	x0, x1 = (bahia - ancho_ventana) / 2, (bahia + ancho_ventana) / 2
	for j in range(h):
		v = (j + 0.5) / px
		for i in range(w):
			u = (i + 0.5) / px
			hueco = x0 < u < x1 and sillar < v < sillar + alto_ventana
			vid = x0 + 0.35 < u < x1 - 0.35 and sillar + 0.35 < v < sillar + alto_ventana - 0.35 and abs(u - bahia / 2) > 0.15
			if vid:
				col += [*cristal, 1]
				rm += [0, 0.05, 0.6, 1]
			elif hueco:
				col += [0.16, 0.16, 0.17, 1]
				rm += [0, 0.35, 0.8, 1]
			else:
				col += [*pared, 1]
				rm += [0, 0.75, 0, 1]
	return imagen(nombre, w, h, col), imagen(nombre + "_rm", w, h, rm)


def mat_fachada(nombre, pared, cristal, bahia, alto_ventana, sillar, ancho_ventana):
	"""Pared con ventanas por UV (UV en studs): u = recorrido de la fachada, v = altura."""
	m = bpy.data.materials.get(nombre)
	if m:
		return m
	if EXPORTAR:
		c, rm = fachada_png(nombre, pared, cristal, bahia, alto_ventana, sillar, ancho_ventana)
		m = mat_textura(nombre, c, rm)
		m["repetir"] = (bahia, PLANTA)  # escala de UV (studs -> una bahía por una planta)
		return m
	m = bpy.data.materials.new(nombre)
	m.use_nodes = True
	nt = m.node_tree
	b = nt.nodes["Principled BSDF"]
	uv = nt.nodes.new("ShaderNodeUVMap")
	sep = nt.nodes.new("ShaderNodeSeparateXYZ")
	nt.links.new(uv.outputs["UV"], sep.inputs["Vector"])

	def fract_mask(canal, periodo, ini, fin):
		d = nt.nodes.new("ShaderNodeMath")
		d.operation = "DIVIDE"
		d.inputs[1].default_value = periodo
		nt.links.new(canal, d.inputs[0])
		f = nt.nodes.new("ShaderNodeMath")
		f.operation = "FRACT"
		nt.links.new(d.outputs[0], f.inputs[0])
		a = nt.nodes.new("ShaderNodeMath")
		a.operation = "GREATER_THAN"
		a.inputs[1].default_value = ini / periodo
		nt.links.new(f.outputs[0], a.inputs[0])
		c = nt.nodes.new("ShaderNodeMath")
		c.operation = "LESS_THAN"
		c.inputs[1].default_value = fin / periodo
		nt.links.new(f.outputs[0], c.inputs[0])
		mm = nt.nodes.new("ShaderNodeMath")
		mm.operation = "MULTIPLY"
		nt.links.new(a.outputs[0], mm.inputs[0])
		nt.links.new(c.outputs[0], mm.inputs[1])
		return mm.outputs[0]

	mu = fract_mask(sep.outputs["X"], bahia, (bahia - ancho_ventana) / 2, (bahia + ancho_ventana) / 2)
	mv = fract_mask(sep.outputs["Y"], PLANTA, sillar, sillar + alto_ventana)
	marco = 0.35
	mu2 = fract_mask(sep.outputs["X"], bahia, (bahia - ancho_ventana) / 2 + marco, (bahia + ancho_ventana) / 2 - marco)
	mv2 = fract_mask(sep.outputs["Y"], PLANTA, sillar + marco, sillar + alto_ventana - marco)
	# parteluz central
	pl = fract_mask(sep.outputs["X"], bahia, bahia / 2 - 0.15, bahia / 2 + 0.15)
	hueco = nt.nodes.new("ShaderNodeMath")
	hueco.operation = "MULTIPLY"
	nt.links.new(mu, hueco.inputs[0])
	nt.links.new(mv, hueco.inputs[1])
	vid = nt.nodes.new("ShaderNodeMath")
	vid.operation = "MULTIPLY"
	nt.links.new(mu2, vid.inputs[0])
	nt.links.new(mv2, vid.inputs[1])
	vid2 = nt.nodes.new("ShaderNodeMath")
	vid2.operation = "SUBTRACT"
	vid2.use_clamp = True
	nt.links.new(vid.outputs[0], vid2.inputs[0])
	nt.links.new(pl, vid2.inputs[1])
	w = vid2  # cristal
	marcos = nt.nodes.new("ShaderNodeMath")
	marcos.operation = "SUBTRACT"
	marcos.use_clamp = True
	nt.links.new(hueco.outputs[0], marcos.inputs[0])
	nt.links.new(vid2.outputs[0], marcos.inputs[1])
	# cristal con "habitación" detrás: algunas ventanas con luz cálida, otras con cortina
	n = nt.nodes.new("ShaderNodeTexNoise")
	n.inputs["Scale"].default_value = 0.9
	snap = nt.nodes.new("ShaderNodeVectorMath")
	snap.operation = "SNAP"
	snap.inputs[1].default_value = (bahia, PLANTA, 1)
	nt.links.new(uv.outputs["UV"], snap.inputs[0])
	nt.links.new(snap.outputs[0], n.inputs["Vector"])
	ramp = nt.nodes.new("ShaderNodeValToRGB")
	ramp.color_ramp.elements[0].color = (*cristal, 1)
	ramp.color_ramp.elements[1].position = 0.62
	ramp.color_ramp.elements[1].color = (0.30, 0.24, 0.17, 1)
	nt.links.new(n.outputs["Fac"], ramp.inputs["Fac"])
	col = nt.nodes.new("ShaderNodeMix")
	col.data_type = "RGBA"
	col.inputs["A"].default_value = (*pared, 1)
	nt.links.new(w.outputs[0], col.inputs["Factor"])
	nt.links.new(ramp.outputs["Color"], col.inputs["B"])
	col2 = nt.nodes.new("ShaderNodeMix")
	col2.data_type = "RGBA"
	col2.inputs["B"].default_value = (0.16, 0.16, 0.17, 1)  # marco de aluminio oscuro
	nt.links.new(marcos.outputs[0], col2.inputs["Factor"])
	nt.links.new(col.outputs["Result"], col2.inputs["A"])
	nt.links.new(col2.outputs["Result"], b.inputs["Base Color"])
	tc = nt.nodes.new("ShaderNodeTexCoord")
	rugo(nt, b, tc, 0.12)
	rough = nt.nodes.new("ShaderNodeMapRange")
	rough.inputs["To Min"].default_value = 0.75
	rough.inputs["To Max"].default_value = 0.05
	nt.links.new(w.outputs[0], rough.inputs["Value"])
	nt.links.new(rough.outputs["Result"], b.inputs["Roughness"])
	met = nt.nodes.new("ShaderNodeMath")
	met.operation = "MULTIPLY"
	met.inputs[1].default_value = 0.6
	nt.links.new(w.outputs[0], met.inputs[0])
	nt.links.new(met.outputs[0], b.inputs["Metallic"])
	return m


# ------------------------------------------------------------------ geometría
class Malla:
	"""Acumula prismas por material y crea un objeto por material."""

	def __init__(self, nombre):
		self.nombre = nombre
		self.partes = {}

	def bm(self, m):
		if m.name not in self.partes:
			self.partes[m.name] = (bmesh.new(), m)
		return self.partes[m.name][0]

	def prisma(self, m, contorno, z0, z1, tapas=True, uv_v0=0.0):
		"""Extruye un contorno 2D (lista de (x, y), antihorario) entre z0 y z1."""
		b = self.bm(m)
		uvl = b.loops.layers.uv.verify()
		n = len(contorno)
		ab = [b.verts.new((x, y, z0)) for x, y in contorno]
		ar = [b.verts.new((x, y, z1)) for x, y in contorno]
		dist = [0.0]
		for i in range(1, n + 1):
			p, q = contorno[i - 1], contorno[i % n]
			dist.append(dist[-1] + math.hypot(q[0] - p[0], q[1] - p[1]))
		for i in range(n):
			j = (i + 1) % n
			f = b.faces.new((ab[i], ab[j], ar[j], ar[i]))
			for lp, (u, v) in zip(f.loops, ((dist[i], z0), (dist[i + 1], z0), (dist[i + 1], z1), (dist[i], z1))):
				lp[uvl].uv = (u, v - uv_v0)
		if tapas:
			f = b.faces.new(list(reversed(ab)))
			g = b.faces.new(ar)
			for cara in (f, g):
				for lp in cara.loops:
					lp[uvl].uv = (lp.vert.co.x, lp.vert.co.y)

	def caja(self, m, x0, y0, x1, y1, z0, z1):
		self.prisma(m, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1)

	def anillo(self, m, contorno, z0, z1, grosor):
		"""Pared fina (baranda) siguiendo un contorno cerrado."""
		c = Vector((sum(p[0] for p in contorno) / len(contorno), sum(p[1] for p in contorno) / len(contorno)))
		interior = []
		for x, y in contorno:
			d = Vector((x, y)) - c
			ln = d.length or 1
			interior.append(tuple(c + d * ((ln - grosor) / ln)))
		b = self.bm(m)
		n = len(contorno)
		capas = []
		for pts, z in ((contorno, z0), (contorno, z1), (interior, z1), (interior, z0)):
			capas.append([b.verts.new((x, y, z)) for x, y in pts])
		for k in range(4):
			a1, a2 = capas[k], capas[(k + 1) % 4]
			for i in range(n):
				j = (i + 1) % n
				b.faces.new((a1[i], a1[j], a2[j], a2[i]))

	def crear(self, coleccion):
		objs = []
		for nombre_mat, (b, m) in self.partes.items():
			me = bpy.data.meshes.new(f"{self.nombre}_{nombre_mat}")
			bmesh.ops.recalc_face_normals(b, faces=b.faces)
			b.to_mesh(me)
			b.free()
			me.materials.append(m)
			o = bpy.data.objects.new(me.name, me)
			coleccion.objects.link(o)
			objs.append(o)
		return objs


def rect_redondo(w, d, r, seg=6):
	r = min(r, w / 2 - 0.01, d / 2 - 0.01)
	pts = []
	for cx, cy, a0 in ((w / 2 - r, d / 2 - r, 0), (-w / 2 + r, d / 2 - r, 90), (-w / 2 + r, -d / 2 + r, 180), (w / 2 - r, -d / 2 + r, 270)):
		for k in range(seg + 1):
			a = math.radians(a0 + 90 * k / seg)
			pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
	return pts


def elipse(a, b, n=56, f=None):
	pts = []
	for k in range(n):
		t = 2 * math.pi * k / n
		e = f(t) if f else 0
		pts.append(((a + e) * math.cos(t), (b + e) * math.sin(t)))
	return pts


# -------------------------------------------------------------- arquetipos
PALETAS = [
	# pared, pared2 (acento), cristal
	((0.86, 0.85, 0.82), (0.80, 0.78, 0.74), (0.10, 0.20, 0.26)),
	((0.88, 0.84, 0.76), (0.72, 0.62, 0.50), (0.12, 0.18, 0.22)),
	((0.84, 0.86, 0.87), (0.85, 0.66, 0.66), (0.08, 0.22, 0.32)),
	((0.90, 0.88, 0.84), (0.55, 0.70, 0.74), (0.10, 0.17, 0.20)),
	((0.82, 0.78, 0.70), (0.90, 0.88, 0.84), (0.14, 0.18, 0.20)),
]


def comunes(ns, rng):
	pal = PALETAS[rng.randrange(len(PALETAS))]
	return {
		"pal": pal,
		"losa": mat(f"{ns}_losa", pal[0], 0.55, ruido=0.25),
		"acento": mat(f"{ns}_acento", pal[1], 0.6, ruido=0.2),
		"vidrio": mat(f"{ns}_vidrio", pal[2], 0.04, 0.85),
		"baranda": mat("baranda_vidrio", (0.55, 0.68, 0.70), 0.05, 0.0, transm=0.9),
		"metal": mat("metal_oscuro", (0.12, 0.12, 0.13), 0.35, 0.9),
		"lobby": mat("lobby_luz", (0.35, 0.30, 0.24), 0.05, 0.3, emis=((1.0, 0.82, 0.6), 0.25)),
	}


def detalles(mm, rng, ancho, fondo, top):
	"""Piscina con solárium y setos delante (lado mar) y máquinas en la azotea."""
	agua = mat("piscina", (0.10, 0.55, 0.60), 0.02)
	seto = mat("seto", (0.14, 0.24, 0.08), 0.9, ruido=0.5)
	deck = mat("deck", (0.80, 0.76, 0.68), 0.7, ruido=0.3)
	ac = mat("maquinas", (0.62, 0.62, 0.60), 0.5, 0.4)
	y0 = -fondo / 2 - 12
	mm.caja(deck, -ancho / 2, y0 - 40, ancho / 2, y0, 0, 0.6)
	if rng.random() < 2 and CON_PISCINA:
		pw = min(ancho * 0.6, 50)
		mm.caja(agua, -pw / 2 + 6, y0 - 34, pw / 2 + 6, y0 - 16, 0, 0.8)
	for k in range(int(ancho // 8)):
		x = -ancho / 2 + k * 8
		if abs(x + 3.8) < 14:
			continue  # paso libre hasta la puerta
		mm.caja(seto, x, y0 - 41, x + 7.6, y0 - 38.5, 0, 3.5)
	for k in range(rng.randint(3, 7)):
		x = rng.uniform(-ancho / 5, ancho / 5)
		y = rng.uniform(-fondo / 5, fondo / 5)
		mm.caja(ac, x - 3, y - 2, x + 3, y + 2, top, top + rng.uniform(3, 6))


def planta_baja(mm, c, contorno_core, toldo_w, entr):
	"""Vestíbulo acristalado con marquesina y puerta a escala R15."""
	mm.prisma(c["vidrio"], contorno_core, 0, PB - FORJADO)
	xs = [p[0] for p in contorno_core]
	ys = [p[1] for p in contorno_core]
	y0 = min(ys)
	# marquesina y puerta en la fachada frontal (-y = mar)
	mm.caja(c["acento"], -toldo_w / 2, y0 - 9, toldo_w / 2, y0, PUERTA_ALTO + 2, PUERTA_ALTO + 3.2)
	for sx in (-toldo_w / 2 + 0.6, toldo_w / 2 - 1.2):
		mm.caja(c["metal"], sx, y0 - 8.6, sx + 0.6, y0 - 8.0, 0, PUERTA_ALTO + 2)
	for x0 in (-PUERTA_ANCHO, 0):  # doble puerta de 2 x 5 studs con marco
		mm.caja(c["metal"], x0 - 0.3, y0 - 0.4, x0 + PUERTA_ANCHO + 0.3, y0 + 0.2, PUERTA_ALTO, PUERTA_ALTO + 0.4)
		mm.caja(c["metal"], x0 - 0.3, y0 - 0.4, x0, y0 + 0.2, 0, PUERTA_ALTO)
		mm.caja(c["lobby"] if entr else c["vidrio"], x0, y0 - 0.2, x0 + PUERTA_ANCHO, y0, 0, PUERTA_ALTO)
	return min(xs), max(xs)


def torre_onda(ns, rng, entr):
	"""Torre de balcones curvos que ondulan planta a planta (referencia: torres gemelas)."""
	c = comunes(ns, rng)
	mm = Malla(ns)
	pisos = round(rng.randint(26, 38) * ALTURA)
	a, b = rng.uniform(38, 48) * HUELLA, rng.uniform(26, 32) * HUELLA
	fase = rng.uniform(0, 6.28)
	amp = rng.uniform(5, 9)
	periodo = rng.uniform(9, 16)
	core = elipse(a - 8, b - 8)
	planta_baja(mm, c, core, 30, entr)
	mm.prisma(c["losa"], elipse(a + 4, b + 4), PB - FORJADO, PB)  # podio
	for i in range(pisos):
		z = PB + i * PLANTA
		k = i / periodo * 2 * math.pi + fase
		borde = elipse(a, b, 72, lambda t, k=k: amp * (0.5 + 0.5 * math.sin(2 * t + k)) - amp * 0.4 * (z / (pisos * PLANTA)))
		mm.prisma(c["losa"], borde, z + PLANTA - FORJADO, z + PLANTA)
		mm.anillo(c["baranda"], borde, z + PLANTA, z + PLANTA + BARANDA, 0.3)
		mm.prisma(c["vidrio"], core, z, z + PLANTA - FORJADO, tapas=False)
	top = PB + pisos * PLANTA
	mm.prisma(c["losa"], elipse(a - 10, b - 10), top, top + 10)
	detalles(mm, rng, 2*a, 2*b, top + 1.5)
	return mm, top


def torre_bandas(ns, rng, entr):
	"""Torre blanca de balcones corridos con retranqueos arriba (Miami clásico)."""
	c = comunes(ns, rng)
	mm = Malla(ns)
	pisos = round(rng.randint(16, 30) * ALTURA)
	w, d = rng.uniform(70, 110) * HUELLA, rng.uniform(32, 42) * HUELLA
	vuelo = rng.uniform(4, 7)
	bahia = rng.choice([14, 16, 18])
	fach = mat_fachada(f"{ns}_fach", c["pal"][0], c["pal"][2], bahia, 7.5, 2.5, bahia * 0.7)
	planta_baja(mm, c, rect_redondo(w, d, 4), 34, entr)
	retr = rng.choice([0, 2, 3])
	for i in range(pisos):
		z = PB + i * PLANTA
		ww = w - (max(0, i - (pisos - retr)) * bahia * 2)
		mm.prisma(fach, rect_redondo(ww, d, 3), z, z + PLANTA - FORJADO, tapas=False, uv_v0=PB)
		losa = rect_redondo(ww + 2, d + vuelo * 2, 3)
		mm.prisma(c["losa"], losa, z + PLANTA - FORJADO, z + PLANTA)
		mm.anillo(c["losa"] if i % 2 == 0 or rng.random() < 0.5 else c["baranda"], losa, z + PLANTA, z + PLANTA + BARANDA, 0.5)
		# aletas verticales cada dos bahías
		for x in range(int(-ww / 2 + bahia * 2), int(ww / 2 - 1), bahia * 2):
			mm.caja(c["acento"], x - 0.6, -d / 2 - vuelo, x + 0.6, -d / 2, z, z + PLANTA - FORJADO)
	top = PB + pisos * PLANTA
	mm.caja(c["acento"], -w / 4, -d / 4, w / 4, d / 4, top, top + 18)
	detalles(mm, rng, w, d, top + 1.5)
	return mm, top


def torre_cristal(ns, rng, entr):
	"""Torre de muro cortina azul con franja de balcones en un costado."""
	c = comunes(ns, rng)
	mm = Malla(ns)
	pisos = round(rng.randint(22, 34) * ALTURA)
	w, d = rng.uniform(56, 70) * HUELLA, rng.uniform(44, 56) * HUELLA
	muro = mat_fachada(f"{ns}_muro", (0.25, 0.32, 0.36), c["pal"][2], 5, 10.4, 0.4, 4.6)
	planta_baja(mm, c, [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)], 28, entr)
	mm.prisma(muro, [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)], PB, PB + pisos * PLANTA, uv_v0=PB)
	ala = rng.uniform(26, 34)
	for i in range(pisos):
		z = PB + i * PLANTA
		losa = [(w / 2, -d / 2 - 4), (w / 2 + ala, -d / 2 - 4), (w / 2 + ala, d / 2), (w / 2, d / 2)]
		mm.prisma(c["acento"] if i % 3 else c["losa"], losa, z + PLANTA - FORJADO, z + PLANTA)
		mm.caja(c["vidrio"], w / 2, -d / 2 + 2, w / 2 + ala - 6, d / 2, z, z + PLANTA - FORJADO)
		mm.caja(c["baranda"], w / 2, -d / 2 - 4, w / 2 + ala, -d / 2 - 3.6, z + PLANTA, z + PLANTA + BARANDA)
	top = PB + pisos * PLANTA
	mm.caja(c["metal"], -w / 2 + 2, -d / 2 + 2, w / 2 - 2, d / 2 - 2, top, top + 6)
	detalles(mm, rng, w, d, top + 1.5)
	return mm, top


def hotel_deco(ns, rng, entr):
	"""Hotel de estuco blanco con retranqueos escalonados y pilastras (art déco)."""
	c = comunes(ns, rng)
	mm = Malla(ns)
	pisos = round(rng.randint(14, 22) * ALTURA)
	w, d = rng.uniform(60, 80) * HUELLA, rng.uniform(40, 50) * HUELLA
	fach = mat_fachada(f"{ns}_fach", c["pal"][0], c["pal"][2], 10, 6.5, 3.0, 5.0)
	planta_baja(mm, c, [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)], 26, entr)
	z = PB
	tramos = [(pisos - 6, 1.0), (3, 0.74), (3, 0.5)]
	for n, f in tramos:
		ww, dd = w * f, d * (0.6 + 0.4 * f)
		mm.prisma(fach, [(-ww / 2, -dd / 2), (ww / 2, -dd / 2), (ww / 2, dd / 2), (-ww / 2, dd / 2)], z, z + n * PLANTA, uv_v0=PB)
		for x in (-ww / 2, -ww / 6, ww / 6, ww / 2):
			mm.caja(c["acento"], x - 1.5, -dd / 2 - 1.2, x + 1.5, -dd / 2 + 0.5, z, z + n * PLANTA + 4)
		mm.caja(c["acento"], -ww / 2 - 1, -dd / 2 - 1, ww / 2 + 1, dd / 2 + 1, z + n * PLANTA, z + n * PLANTA + 2.5)
		z += n * PLANTA
	mm.caja(c["acento"], -4, -4, 4, 4, z, z + 30)  # aguja
	detalles(mm, rng, w, d, z)
	return mm, z + 30


def bloque_voladizos(ns, rng, entr):
	"""Bloque medio con balcones en voladizo alternos y baranda de vidrio (foto de GTA 6, derecha)."""
	c = comunes(ns, rng)
	mm = Malla(ns)
	pisos = round(rng.randint(7, 13) * ALTURA)
	w, d = rng.uniform(90, 130) * HUELLA, rng.uniform(36, 44) * HUELLA
	bahia = rng.choice([16, 18, 20])
	fach = mat_fachada(f"{ns}_fach", c["pal"][0], c["pal"][2], bahia, 9.0, 1.0, bahia * 0.8)
	planta_baja(mm, c, [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)], 30, entr)
	n_b = int(w // bahia)
	for i in range(pisos):
		z = PB + i * PLANTA
		mm.prisma(fach, [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)], z, z + PLANTA - FORJADO, tapas=False, uv_v0=PB)
		mm.caja(c["losa"], -w / 2 - 1, -d / 2 - 1, w / 2 + 1, d / 2 + 1, z + PLANTA - FORJADO, z + PLANTA)
		for k in range(n_b):
			if (k + i) % 2:
				continue
			x0 = -w / 2 + k * bahia + 1
			vu = rng.choice([7, 8, 9])
			mm.caja(c["losa"], x0, -d / 2 - vu, x0 + bahia - 2, -d / 2, z + PLANTA - FORJADO, z + PLANTA)
			mm.caja(c["baranda"], x0, -d / 2 - vu, x0 + bahia - 2, -d / 2 - vu + 0.3, z + PLANTA, z + PLANTA + BARANDA)
	top = PB + pisos * PLANTA
	mm.caja(c["losa"], -w / 2, -d / 2, w / 2, d / 2, top, top + 1.5)
	mm.caja(c["metal"], -10, -6, 10, 6, top, top + 8)
	detalles(mm, rng, w, d, top + 1.5)
	return mm, top


# ------------------------------------------------ barrio playero (2026-12-28)
# Caleb: la franja es una zona de PLAYA, no una metrópolis. Torres solo en la primera fila (cada una
# en su jardín); detrás, un barrio bajo de 2 a 6 plantas, todos distintos. Origen = centro de la
# huella, fachada principal hacia -y (la calle), como las torres.
PASTEL = [
	(0.95, 0.93, 0.88),
	(0.72, 0.88, 0.82),
	(0.96, 0.80, 0.76),
	(0.98, 0.90, 0.66),
	(0.76, 0.86, 0.95),
	(0.93, 0.88, 0.80),
	(0.86, 0.92, 0.78),
]
PB_BAJO = 18.0  # planta baja del barrio (más baja que la de las torres)
PILAR_PB = 22.0  # planta baja abierta sobre pilares: caben los coches (Urus 7,9 studs de alto)


def _bajo_comun(ns, rng):
	col = PASTEL[rng.randrange(len(PASTEL))]
	return {
		"col": col,
		"pared": mat(f"{ns}_estuco", col, 0.85, ruido=0.3),
		"acento": mat(f"{ns}_acento", (col[0] * 0.8, col[1] * 0.8, col[2] * 0.85), 0.8),
		"vidrio": mat(f"{ns}_vidrio", (0.10, 0.16, 0.20), 0.05, 0.6),
		"metal": mat("metal_oscuro", (0.12, 0.12, 0.13), 0.35, 0.9),
		"plaza": mat("plaza", (0.80, 0.78, 0.74), 0.7, ruido=0.2),
		"baranda": mat("baranda_vidrio", (0.55, 0.68, 0.70), 0.05, 0.0, transm=0.9),
		"lobby": mat("lobby_luz", (0.35, 0.30, 0.24), 0.05, 0.3, emis=((1.0, 0.82, 0.6), 0.25)),
	}


def _portal(mm, c, x, y0, entr):
	"""Puerta doble a escala R15 en la fachada (y0 = cara de la calle)."""
	for x0 in (x - PUERTA_ANCHO, x):
		mm.caja(c["metal"], x0 - 0.3, y0 - 0.4, x0 + PUERTA_ANCHO + 0.3, y0 + 0.2, PUERTA_ALTO, PUERTA_ALTO + 0.4)
		mm.caja(c["lobby"] if entr else c["vidrio"], x0, y0 - 0.2, x0 + PUERTA_ANCHO, y0, 0, PUERTA_ALTO)


def artdeco_bajo(ns, rng, entr):
	"""Art déco de playa: 3-4 plantas, estuco pastel, esquinas redondas, viseras y aleta central."""
	c = _bajo_comun(ns, rng)
	mm = Malla(ns)
	w, d = rng.uniform(95, 135), rng.uniform(70, 86)
	n = rng.randint(3, 4)
	H = PB_BAJO + (n - 1) * PLANTA
	fach = mat_fachada(f"{ns}_fach", c["col"], (0.10, 0.16, 0.20), 12, 7.5, 3.5, 7)
	cont = rect_redondo(w, d, rng.uniform(6, 12), 5)
	mm.prisma(fach, cont, 0, H, uv_v0=PB_BAJO - PLANTA)
	mm.prisma(c["acento"], rect_redondo(w + 1, d + 1, 6, 5), H, H + 3)
	for k in range(n):
		z = 0 if k == 0 else PB_BAJO + (k - 1) * PLANTA
		zt = z + (PB_BAJO if k == 0 else PLANTA)
		mm.caja(c["acento"], -w / 2 + 4, -d / 2 - 3, w / 2 - 4, -d / 2, zt - 4, zt - 3)  # visera
	mm.caja(c["acento"], -4, -d / 2 - 4, 4, -d / 2, 0, H + rng.uniform(10, 18))  # aleta vertical
	mm.caja(c["acento"], -16, -d / 2 - 9, 16, -d / 2, PUERTA_ALTO + 2, PUERTA_ALTO + 3.5)  # marquesina
	mm.caja(c["plaza"], -w / 2, -d / 2 - 12, w / 2, -d / 2, 0, 0.6)  # terraza
	mm.caja(c["acento"], -w / 2, -d / 2 - 12, -10, -d / 2 - 11, 0, 3.5)
	mm.caja(c["acento"], 10, -d / 2 - 12, w / 2, -d / 2 - 11, 0, 3.5)
	_portal(mm, c, 0, -d / 2, entr)
	return mm, H + 3


def pisos_playa(ns, rng, entr, pilares=False):
	"""Bloque de pisos de 4-6 plantas: balcones corridos, alternos o solo cornisas. Con pilares
	(1 de cada 4, Caleb 2026-12-28) la planta baja queda abierta y se aparca debajo, como en LA."""
	c = _bajo_comun(ns, rng)
	mm = Malla(ns)
	w, d = rng.uniform(115, 155), rng.uniform(70, 84)
	n = rng.randint(4, 6)
	pb = PILAR_PB if pilares else PB_BAJO
	H = pb + (n - 1) * PLANTA
	bahia = rng.choice([16, 18, 20])
	fach = mat_fachada(f"{ns}_fach", c["col"], (0.10, 0.16, 0.20), bahia, 9, 3.5, bahia * 0.6)
	estilo = rng.choice(["corridos", "alternos", "cornisas"])
	z_cuerpo = pb if pilares else 0
	mm.prisma(fach, [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)], z_cuerpo, H, uv_v0=pb - PLANTA)
	mm.caja(c["acento"], -w / 2 - 1, -d / 2 - 1, w / 2 + 1, d / 2 + 1, H, H + 2.5)
	for k in range(1, n):
		z = pb + (k - 1) * PLANTA
		if estilo == "corridos":
			mm.caja(c["acento"], -w / 2 + 6, -d / 2 - 7, w / 2 - 6, -d / 2, z - FORJADO, z)
			mm.caja(c["baranda"], -w / 2 + 6, -d / 2 - 7, w / 2 - 6, -d / 2 - 6.6, z, z + BARANDA)
		elif estilo == "alternos":
			x = -w / 2 + 6 + (k % 2) * 22
			while x < w / 2 - 26:
				mm.caja(c["acento"], x, -d / 2 - 7, x + 20, -d / 2, z - FORJADO, z)
				mm.caja(c["metal"], x, -d / 2 - 7, x + 20, -d / 2 - 6.4, z, z + BARANDA)
				x += 44
		else:
			mm.caja(c["acento"], -w / 2, -d / 2 - 1.5, w / 2, -d / 2, z - 2.5, z)
	extras = []
	if pilares:
		# forjado del techo del aparcamiento y pilares sueltos (cada uno su malla: colisión exacta)
		mm.caja(mat("hormigon", (0.70, 0.69, 0.66), 0.8, ruido=0.25), -w / 2, -d / 2, w / 2, d / 2, pb - FORJADO, pb)
		mm.caja(c["plaza"], -w / 2, -d / 2, w / 2, d / 2, 0, 0.5)
		# portal y escalera cerrada en una esquina del fondo
		mm.prisma(c["pared"], [(w / 2 - 26, d / 2 - 22), (w / 2, d / 2 - 22), (w / 2, d / 2), (w / 2 - 26, d / 2)], 0, pb)
		x = -w / 2 + 1
		while x < w / 2 - 28:
			for y in (-d / 2 + 1, d / 2 - 3):
				p = Malla(f"{ns}_pilar{len(extras)}")
				p.caja(mat("pilar", (0.72, 0.71, 0.68), 0.8), x, y, x + 2, y + 2, 0, pb - FORJADO)
				extras.append(p)
			x += 26
	else:
		_portal(mm, c, rng.uniform(-w / 4, w / 4), -d / 2, entr)
		mm.caja(c["acento"], -14, -d / 2 - 7, 14, -d / 2, PUERTA_ALTO + 2, PUERTA_ALTO + 3.5)
	mm.extras = extras
	return mm, H + 2.5


def pisos_pilares(ns, rng, entr):
	return pisos_playa(ns, rng, entr, pilares=True)


def casa_playa(ns, rng, entr):
	"""Casa de 2 plantas con azotea, puerta de garaje propia y entrada para el coche."""
	c = _bajo_comun(ns, rng)
	mm = Malla(ns)
	w, d = rng.uniform(64, 84), rng.uniform(52, 64)
	fach = mat_fachada(f"{ns}_fach", c["col"], (0.10, 0.16, 0.20), 16, 8, 3, 11)
	H = PB_BAJO + PLANTA
	mm.prisma(fach, [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)], 0, H, uv_v0=PB_BAJO - PLANTA)
	mm.caja(c["acento"], -w / 2 - 2, -d / 2 - 2, w / 2 + 2, d / 2 + 2, H, H + 1.5)
	# segunda planta retranqueada con terraza en la mitad
	lado = rng.choice([-1, 1])
	gx = lado * (w / 2 - 15)
	mm.caja(mat("puerta_garaje", (0.20, 0.20, 0.21), 0.5, 0.6), gx - 12, -d / 2 - 0.4, gx + 12, -d / 2, 0, 11)
	mm.caja(c["plaza"], gx - 12, -d / 2 - 28, gx + 12, -d / 2, 0, 0.5)  # entrada del coche
	_portal(mm, c, -gx * 0.6, -d / 2, entr)
	mm.caja(c["acento"], -gx * 0.6 - 9, -d / 2 - 6, -gx * 0.6 + 9, -d / 2, PUERTA_ALTO + 1.5, PUERTA_ALTO + 2.5)
	return mm, H + 1.5


def locales_playa(ns, rng, entr):
	"""Fila de locales de 1-2 plantas con toldos de colores (surf, café, tienda)."""
	c = _bajo_comun(ns, rng)
	mm = Malla(ns)
	w, d = rng.uniform(140, 180), rng.uniform(60, 75)
	n = rng.randint(1, 2)
	H = 24 + (n - 1) * PLANTA
	fach = mat_fachada(f"{ns}_fach", c["col"], (0.20, 0.18, 0.15), 18, 13, 1, 16)
	mm.prisma(fach, [(-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)], 0, H, uv_v0=0)
	mm.caja(c["acento"], -w / 2, -d / 2, w / 2, d / 2, H, H + 4)
	toldos = [(0.75, 0.15, 0.12), (0.10, 0.35, 0.45), (0.15, 0.40, 0.20), (0.90, 0.70, 0.20)]
	x = -w / 2
	k = 0
	while x < w / 2 - 20:
		ww = rng.uniform(34, 48)
		col = toldos[rng.randrange(len(toldos))]
		mm.caja(mat(f"toldo{toldos.index(col)}", col, 0.8), x + 2, -d / 2 - 8, min(x + ww, w / 2) - 2, -d / 2, 15, 16.2)
		x += ww
		k += 1
	mm.caja(c["plaza"], -w / 2, -d / 2 - 12, w / 2, -d / 2, 0, 0.6)
	return mm, H + 4


BAJOS = [artdeco_bajo, pisos_playa, casa_playa, pisos_playa, locales_playa, artdeco_bajo, casa_playa]


def extension(mm):
	xs, ys = [], []
	for b, _ in mm.partes.values():
		for vv in b.verts:
			xs.append(vv.co.x)
			ys.append(vv.co.y)
	return min(xs), max(xs), min(ys), max(ys)


def crear_edificio(arq, ns, semilla, entr, jardin=False):
	"""Arquetipo + semilla (+ plaza si va en jardín). Mismo resultado en el plan y en el .glb."""
	mm, alto = arq(ns, random.Random(semilla), entr)
	if jardin:
		x0, x1, y0, y1 = extension(mm)
		jardin_torre(mm, x0, x1, y0, y1)
	return mm, alto


def jardin_torre(mm, x0, x1, y0, y1):
	"""Plaza de acceso alrededor de la torre (foto de GTA V de Caleb: el edificio en su jardín, el
	aparcamiento no se ve). El césped y los árboles los pone el juego en la parcela."""
	pl = mat("plaza", (0.80, 0.78, 0.74), 0.7, ruido=0.2)
	cx = (x0 + x1) / 2
	mm.caja(pl, x0 - 14, y0 - 4, x1 + 14, y1 + 14, 0, 0.5)
	for k in range(3):  # escalones anchos hacia el paseo
		mm.caja(pl, cx - 26, y0 - 4 - (3 - k) * 3, cx + 26, y0 - 4 - (2 - k) * 3, -1, 0.5 - (2 - k) * 0.5)
	jard = mat("jardinera", (0.62, 0.60, 0.56), 0.8)
	for x in (x0 - 8, x1 + 8):
		mm.caja(jard, x - 5, (y0 + y1) / 2 - 10, x + 5, (y0 + y1) / 2 + 10, 0, 2.5)



def interior(ns, pisos, pb=None):
	"""Interior de un edificio entrable (norma de Caleb, 2026-12-27): NO todas las habitaciones.

	- Vestíbulo con mostrador en la planta baja.
	- Núcleo de escalera (peldaño 1 stud, 12 por planta, dos tramos con rellano) y ascensor
	  que suben a TODAS las plantas, con un rellano en cada una.
	- Un piso con un par de habitaciones (salón + dormitorio) en 2 plantas: la mitad y la última.
	- Azotea accesible.
	El resto de plantas solo tiene rellano: las puertas de los pisos están cerradas.
	"""
	PB = pb or globals()["PB"]  # noqa: N806 (planta baja del edificio: torres 22, barrio 18)
	mi = Malla(ns + "_int")
	suelo = mat("int_suelo", (0.55, 0.42, 0.30), 0.5, ruido=0.3)
	pared = mat("int_pared", (0.78, 0.70, 0.58), 0.8)
	piedra = mat("int_piedra", (0.42, 0.40, 0.38), 0.3, ruido=0.3)
	forjado = mat("int_forjado", (0.60, 0.58, 0.55), 0.7)
	lampara = mat("int_luz", (1, 0.9, 0.75), 0.5, emis=((1.0, 0.86, 0.66), 6))
	planta = mat("int_planta", (0.12, 0.30, 0.10), 0.8)
	mueble = mat("int_mueble", (0.25, 0.27, 0.30), 0.6)
	tela = mat("int_tela", (0.70, 0.62, 0.50), 0.9)
	boton = mat("int_boton", (0.2, 0.6, 1.0), 0.3, emis=((0.2, 0.6, 1.0), 4))
	# vestíbulo: suelo de piedra y mostrador
	mi.caja(piedra, -26, -16, 26, 12, 0.3, 0.6)
	mi.caja(mueble, -6, -6, 6, -3, 0.3, 3.6)
	# núcleo: x -10..10, y -7..7. Escalera en x -10..0, ascensor x 3..10
	tramo = 6
	for i in range(pisos + 1):
		z = 0 if i == 0 else PB + (i - 1) * PLANTA
		alto = PB if i == 0 else PLANTA
		if i < pisos:
			h = alto / (tramo * 2)
			for k in range(tramo):  # primer tramo sube hacia +y
				mi.caja(piedra, -10, -5 + k * 1.6, -5, -5 + (k + 1) * 1.6, z + k * h, z + (k + 1) * h)
			mi.caja(piedra, -10, 4.6, 0, 7, z + tramo * h - 0.6, z + tramo * h)  # rellano intermedio
			for k in range(tramo):  # segundo tramo baja hacia -y
				mi.caja(piedra, -5, 4.6 - (k + 1) * 1.6, 0, 4.6 - k * 1.6, z + (tramo + k) * h, z + (tramo + k + 1) * h)
		# forjado de cada planta con hueco de escalera (se camina por toda la planta)
		if i > 0:
			mi.caja(forjado, -27, -15, -10, 15, z - FORJADO, z)
			mi.caja(forjado, 0, -15, 27, 15, z - FORJADO, z)
			mi.caja(forjado, -10, -15, 0, -5, z - FORJADO, z)
			mi.caja(forjado, -10, 7, 0, 15, z - FORJADO, z)
		mi.caja(lampara, -4, -10, 4, -9, z + alto - FORJADO - 0.3, z + alto - FORJADO)
		mi.caja(mueble, -0.3, -5, 0, 4.6, z, z + alto)  # pasamanos/muro de escalera
		# rellano de planta delante del núcleo y del ascensor
		mi.caja(piedra, -10, -12, 10, -5, z, z + 0.3)
		mi.caja(boton, 2.2, -5.2, 2.8, -4.9, z + 4, z + 4.6)
	top = PB + (pisos - 1) * PLANTA + PLANTA
	# pozo del ascensor y paredes del núcleo
	mi.caja(pared, 2, -5, 2.6, 7, 0, top)
	mi.caja(pared, -10, 7, 10, 7.6, 0, top)
	mi.caja(pared, 10, -5, 10.6, 7.6, 0, top)
	mi.caja(mueble, 3, -4, 9.6, 6.6, 0, 0.3)  # cabina
	mi.caja(piedra, -10.6, -12, 10.6, 7.6, top, top + 0.4)  # salida a la azotea
	# pisos COMPRABLES: un par de huecos reservados para interiores que se compran en el juego
	mi.comprables = []
	for p in sorted({max(1, pisos // 2), pisos - 1}):
		z = PB + (p - 1) * PLANTA
		mi.comprables.append({"planta": p, "z": z, "caja": [-27, -10, 27, 9.5], "alto": PLANTA - FORJADO})
		zt = z + PLANTA - FORJADO
		mi.caja(suelo, -27, -10, -10.6, 9, z, z + 0.35)
		mi.caja(suelo, 10.6, -10, 27, 9, z, z + 0.35)
		for x0, x1 in ((-27, -10.6), (10.6, 27)):
			mi.caja(pared, x0, 9, x1, 9.5, z, zt)  # fondo
			xa, xb = (x0, x0 + 0.5) if x0 < 0 else (x1 - 0.5, x1)
			mi.caja(pared, xa, -10, xb, 9, z, zt)  # lateral
			# tabique con puerta hacia el rellano (puerta 5 x 8,5)
			xi = x1 if x0 < 0 else x0
			mi.caja(pared, min(xi, xi + (-0.5 if x0 < 0 else 0.5)), -10, max(xi, xi + (-0.5 if x0 < 0 else 0.5)), -5, z, zt)
			mi.caja(pared, min(xi, xi + (-0.5 if x0 < 0 else 0.5)), 0, max(xi, xi + (-0.5 if x0 < 0 else 0.5)), 9, z, zt)
			mi.caja(pared, min(xi, xi + (-0.5 if x0 < 0 else 0.5)), -5, max(xi, xi + (-0.5 if x0 < 0 else 0.5)), 0, z + PUERTA_ALTO, zt)
		# salón (izquierda): sofá y mesa; dormitorio (derecha): cama
		mi.caja(tela, -25, 4, -14, 7.5, z + 0.35, z + 2.6)
		mi.caja(mueble, -22, -2, -16, 1, z + 0.35, z + 1.8)
		mi.caja(tela, 15, 1, 24, 8.5, z + 0.35, z + 2.2)
		mi.caja(pared, 15, 8.5, 24, 9, z + 2.2, z + 5)
		mi.caja(mueble, -26, -9, -24.5, 1, z + 0.35, z + 6)  # mueble de TV
		mi.caja(tela, -24, -6, -17, 3, z + 0.35, z + 0.45)  # alfombra
		mi.caja(planta, -14, 6, -12, 8, z + 0.35, z + 5)
		mi.caja(mueble, 24.5, -9, 26.5, -3, z + 0.35, z + 7)  # armario
		mi.caja(lampara, -20, -2, -18, 0, zt - 0.4, zt)
		mi.caja(lampara, 18, 2, 20, 4, zt - 0.4, zt)
	return mi


ARQUETIPOS = [torre_onda, torre_bandas, torre_cristal, hotel_deco, bloque_voladizos]
TODOS = {f.__name__: f for f in ARQUETIPOS + BAJOS + [pisos_pilares]}


# ---------------------------------------------------------------- escena
def palmera(col, x, y, rng):
	alto = rng.uniform(32, 48)  # ~9-14 m
	tronco = mat("tronco", (0.36, 0.30, 0.24), 0.9, ruido=0.4)
	hoja = mat("hoja", (0.16, 0.30, 0.10), 0.6)
	inc = rng.uniform(-4, 4), rng.uniform(-4, 4)
	cu = bpy.data.curves.new("tr", "CURVE")
	cu.dimensions = "3D"
	cu.bevel_depth = 0.9
	sp = cu.splines.new("BEZIER")
	sp.bezier_points.add(1)
	sp.bezier_points[0].co = (x, y, 0)
	sp.bezier_points[1].co = (x + inc[0], y + inc[1], alto)
	for p in sp.bezier_points:
		p.handle_left_type = p.handle_right_type = "AUTO"
	o = bpy.data.objects.new("tronco", cu)
	o.data.materials.append(tronco)
	col.objects.link(o)
	mm = Malla("palma")
	top = Vector((x + inc[0], y + inc[1], alto))
	b = mm.bm(hoja)
	for k in range(13):
		a = 2 * math.pi * k / 13 + rng.uniform(-0.2, 0.2)
		ln = rng.uniform(14, 19)
		prev = None
		for s in range(9):
			t = s / 8
			r = ln * t
			p = top + Vector((math.cos(a) * r, math.sin(a) * r, 3 * t - 9 * t * t))
			ancho = 2.2 * math.sin(math.pi * min(1, t * 1.15 + 0.05))
			lado = Vector((-math.sin(a), math.cos(a), 0)) * ancho
			v = (b.verts.new(p - lado), b.verts.new(p + Vector((0, 0, 0.6)) ), b.verts.new(p + lado))
			if prev:
				b.faces.new((prev[0], v[0], v[1], prev[1]))
				b.faces.new((prev[1], v[1], v[2], prev[2]))
			prev = v
	mm.crear(col)


def avatar(col, x, y):
	"""Maniquí R15 de 5,5 studs para comparar la escala en las fotos."""
	m = mat("avatar", (0.9, 0.35, 0.1), 0.5)
	mm = Malla("r15")
	mm.caja(m, x - 1, y - 0.5, x + 1, y + 0.5, 0, 2.6)  # piernas
	mm.caja(m, x - 1, y - 0.5, x + 1, y + 0.5, 2.6, 4.6)  # torso
	mm.caja(m, x - 0.6, y - 0.6, x + 0.6, y + 0.6, 4.4, 5.5)  # cabeza
	mm.crear(col)


def escena_base():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	import addon_utils

	addon_utils.enable("cycles")
	s = bpy.context.scene
	s.render.engine = "CYCLES"
	s.cycles.samples = int(__import__("os").environ.get("MUESTRAS", 32))
	s.cycles.use_denoising = True
	s.view_settings.view_transform = "AgX"
	s.view_settings.look = "AgX - Medium High Contrast"
	s.view_settings.exposure = -0.75
	w = bpy.data.worlds.new("cielo")
	s.world = w
	w.use_nodes = True
	sky = w.node_tree.nodes.new("ShaderNodeTexSky")
	sky.sky_type = "MULTIPLE_SCATTERING"
	sky.sun_elevation = math.radians(24)
	sky.sun_rotation = math.radians(158)
	w.node_tree.links.new(sky.outputs[0], w.node_tree.nodes["Background"].inputs[0])
	w.node_tree.nodes["Background"].inputs[1].default_value = 0.12
	sol = bpy.data.lights.new("sol", "SUN")
	sol.energy = 3.6
	sol.angle = math.radians(0.6)
	sol.color = (1.0, 0.86, 0.70)
	o = bpy.data.objects.new("sol", sol)
	o.rotation_euler = (math.radians(62), 0, math.radians(68))
	s.collection.objects.link(o)
	return s


def suelo(col):
	arena = mat("arena", (0.86, 0.80, 0.68), 0.95, ruido=0.3)
	cesped = mat("cesped", (0.22, 0.32, 0.12), 0.9, ruido=0.4)
	asf = mat("asfalto", (0.12, 0.12, 0.12), 0.85, ruido=0.3)
	acera = mat("acera", (0.62, 0.60, 0.56), 0.8, ruido=0.2)
	mar = mat("mar", (0.03, 0.30, 0.34), 0.03, 0.0)
	if not mar.get("olas"):
		mar["olas"] = 1
		nt = mar.node_tree
		tc = nt.nodes.new("ShaderNodeTexCoord")
		wv = nt.nodes.new("ShaderNodeTexWave")
		wv.inputs["Scale"].default_value = 0.02
		wv.inputs["Distortion"].default_value = 6
		nt.links.new(tc.outputs["Object"], wv.inputs["Vector"])
		bump = nt.nodes.new("ShaderNodeBump")
		bump.inputs["Strength"].default_value = 0.25
		nt.links.new(wv.outputs["Fac"], bump.inputs["Height"])
		nt.links.new(bump.outputs["Normal"], nt.nodes["Principled BSDF"].inputs["Normal"])
	linea_am = mat("linea_amarilla", (0.85, 0.62, 0.10), 0.6)
	linea_bl = mat("linea_blanca", (0.85, 0.85, 0.82), 0.6)
	mm = Malla("suelo")
	mm.caja(mar, -9000, -9000, 9000, -520, -1.5, -1)
	mm.caja(arena, -3000, -520, 3000, -150, -1, 0)
	mm.caja(cesped, -3000, -150, 3000, -95, -1, 0.2)
	mm.caja(acera, -3000, -95, 3000, -80, -1, 0.5)
	mm.caja(asf, -3000, -80, 3000, -40, -1, 0.1)
	mm.caja(linea_am, -3000, -60.6, 3000, -60.2, 0.1, 0.13)
	mm.caja(linea_am, -3000, -59.8, 3000, -59.4, 0.1, 0.13)
	for x in range(-3000, 3000, 30):
		for y in (-70, -50):
			mm.caja(linea_bl, x, y - 0.2, x + 12, y + 0.2, 0.1, 0.13)
	mm.caja(acera, -3000, -40, 3000, -25, -1, 0.5)
	mm.caja(cesped, -9000, -25, 9000, 9000, -1, 0.3)
	mm.crear(col)


def barrio(semilla, n, col, fondo=0.0, con_interior=True):
	"""Fila de edificios frente al mar: cada uno arquetipo + semilla distinta."""
	rng = random.Random(semilla)
	x = -n * 75
	info = []
	orden = []
	while len(orden) < n:
		orden += rng.sample(ARQUETIPOS, len(ARQUETIPOS))
	for i in range(n):
		arq = orden[i]
		e = entrable(i, semilla)
		global CON_PISCINA
		CON_PISCINA = e
		mm, alto = arq(f"s{semilla}e{i}", random.Random(semilla * 100 + i), e)
		objs = mm.crear(col)
		comprables = []
		if e and con_interior:
			mi = interior(f"s{semilla}e{i}", round((alto - PB) / PLANTA) - (3 if arq is hotel_deco else 0))
			comprables = mi.comprables
			objs += [o for o in mi.crear(col)]
			for o in objs[-12:]:
				if "_int_" in o.name:
					o["interior"] = True
		ancho = max(max(v.co.x for v in o.data.vertices) - min(v.co.x for v in o.data.vertices) for o in objs)
		x += ancho / 2 + rng.uniform(22, 40)
		y = rng.uniform(20, 50) + fondo
		giro = rng.uniform(-0.08, 0.08)
		for o in objs:
			o.location = (x, y, 0)
			o.rotation_euler.z = giro
		info.append({"i": i, "arquetipo": arq.__name__, "alto": round(alto), "pisos": round((alto - PB) / PLANTA), "entrable": e, "x": round(x), "y": round(y), "comprables": comprables})
		x += ancho / 2
	for k in range(int(n * 6) if not fondo else 0):
		palmera(col, rng.uniform(-n * 75, x), rng.uniform(-140, -100) if k % 2 else rng.uniform(-22, 10), rng)
	if not fondo:
		# matas de palmeras y arbustos en la franja de dunas (como en las fotos de referencia)
		arb = mat("arbusto", (0.10, 0.22, 0.06), 0.85, ruido=0.6)
		for k in range(int(n * 5)):
			cx = rng.uniform(-n * 75, x)
			cy = rng.uniform(-200, -150)
			for j in range(rng.randint(2, 4)):
				palmera(col, cx + rng.uniform(-14, 14), cy + rng.uniform(-10, 10), rng)
			for j in range(rng.randint(4, 8)):
				bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=rng.uniform(4, 9), location=(cx + rng.uniform(-22, 22), cy + rng.uniform(-14, 14), 1))
				o = bpy.context.active_object
				o.scale.z = rng.uniform(0.45, 0.7)
				o.data.materials.append(arb)
	return info, x


def cam(s, nombre, loc, mira, lente=28):
	c = bpy.data.cameras.new(nombre)
	c.lens = lente
	c.clip_end = 20000
	o = bpy.data.objects.new(nombre, c)
	s.collection.objects.link(o)
	o.location = loc
	d = Vector(mira) - Vector(loc)
	o.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
	return o


# ------------------------------------------------- exportar a .glb para Roblox
MAX_TRIS = 18000  # Roblox: <= 20k triángulos por malla


def exportar(ids, out):
	"""Un .glb por edificio del plan (Memoria.luau): mismo arquetipo y semilla que en el mapa.
	Ejes: el exportador pasa Blender (x, y, z) a glTF (x, z, -y): +Z del modelo mira al mar,
	igual que la marca de la Memoria. 1 unidad = 1 stud."""
	import json
	import os

	global EXPORTAR, CON_PISCINA
	EXPORTAR = True
	ruta = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../src/server/MapData/Westside/Memoria.luau")
	txt = open(ruta).read()
	plan_ = json.loads(txt[txt.index("[==[") + 4 : txt.rindex("]==]")])
	por_id = {e["id"]: e for e in plan_["edificios"]}
	os.makedirs(out, exist_ok=True)
	for ed_id in ids:
		e = por_id[ed_id]
		bpy.ops.wm.read_factory_settings(use_empty=True)
		col = bpy.context.scene.collection
		CON_PISCINA = e.get("piscina", False)
		mm, _ = crear_edificio(TODOS[e["arquetipo"]], ed_id, e["semilla"], e["entrable"], e.get("jardin", False))
		objs = trocear(mm, col)
		for x in getattr(mm, "extras", []):
			objs += trocear(x, col)
		if e["entrable"]:
			mi = interior(ed_id, e["pisos"], PB_BAJO if e.get("bajo") else None)
			for o in trocear(mi, col):
				o.name = "Interior_" + o.name
				objs.append(o)
		tris = 0
		for o in objs:
			me = o.data
			m = me.materials[0]
			if "repetir" in m:
				bu, bv = m["repetir"]
				for d in me.uv_layers[0].data:
					d.uv = (d.uv[0] / bu, d.uv[1] / bv)
			me.calc_loop_triangles()
			tris += len(me.loop_triangles)
		f = os.path.join(out, f"{ed_id}.glb")
		bpy.ops.export_scene.gltf(filepath=f, export_format="GLB", export_yup=True, export_apply=True)
		print(f"glb {ed_id} {e['arquetipo']} piezas={len(objs)} tris={tris} {os.path.getsize(f) // 1024} KB")


def trocear(mm, col):
	"""Crea los objetos y parte los que pasan de MAX_TRIS en tramos de altura."""
	objs = []
	for o in mm.crear(col):
		o.data.calc_loop_triangles()
		n = len(o.data.loop_triangles)
		if n <= MAX_TRIS:
			objs.append(o)
			continue
		zs = [v.co.z for v in o.data.vertices]
		partes = n // MAX_TRIS + 1
		z0, z1 = min(zs), max(zs)
		for k in range(partes):
			a, b = z0 + (z1 - z0) * k / partes, z0 + (z1 - z0) * (k + 1) / partes
			c = o.copy()
			c.data = o.data.copy()
			col.objects.link(c)
			bm = bmesh.new()
			bm.from_mesh(c.data)
			fuera = [f for f in bm.faces if not (a <= f.calc_center_median().z < b)]
			bmesh.ops.delete(bm, geom=fuera, context="FACES")
			bm.to_mesh(c.data)
			bm.free()
			c.name = f"{o.name}_{k + 1}"
			objs.append(c)
		bpy.data.objects.remove(o)
	return objs


# ------------------------------------------------- plan del mapa + Memoria
# Marco u/v de la reforma (tools/reforma/trazado.py): u a lo largo de la costa, v tierra adentro,
# en studs del juego. Bulevar costero en v=400 (100 de ancho), avenida de playa en v=1000.
O_UV, U_UV, V_UV = (-1494.0, 0.0), (0.668, 0.744), (0.744, -0.668)
# tramos libres de la franja: a 110 studs o más del eje de cada avenida transversal (calzada de 80 +
# acera y césped: si no, la huella pisa la acera, que va más baja, y el edificio queda colgando)
TRAMOS = [(-3189, -2410), (-2190, -1360), (-1140, -610), (-390, 0), (900, 1390), (1610, 2450)]
# Barrio playero (Caleb, 2026-12-28): primera fila = torres en su jardín frente al mar; calle de
# atrás completa (2 carriles, líneas, aceras, farolas); segunda fila = barrio bajo de 2-6 plantas.
AVENIDAS_U = [-3299, -2300, -1250, -500, 300, 1500, 3099]
CLUB_U = (50, 850)  # el club corta la franja: ahí la calle de atrás acaba en fondo de saco
FILA_MAR = (480, 730)  # v de las parcelas de la primera fila (del paseo del bulevar a la calle)
CALLE_V, CALLE_W = 765, 50  # eje y calzada de la calle de atrás (+ acera de 8 a cada lado)
FILA_BARRIO = (800, 934)  # v de las parcelas del barrio (de la calle de atrás a la avenida de playa)
HUECO = 12  # entre parcelas
ACERA = 8  # MapService.SIDEWALK
MARGEN_CALLE = 4  # NORMA (Caleb, 2026-12-28): "la calle se respeta siempre"
# Garaje del podio (1 de cada 4 torres, nunca la entrable): plantas a la escala de los coches
POD_NIV, POD_H = 3, 16.0  # ~3,3 m de suelo a suelo: el Urus (7,9 studs) cabe de sobra
GAR_PUB_NIV = 2  # garaje público pequeño del barrio


def uv(x, z):
	dx, dz = x - O_UV[0], z - O_UV[1]
	return dx * U_UV[0] + dz * U_UV[1], dx * V_UV[0] + dz * V_UV[1]


def calles_reforma():
	"""Calles del mapa (Reforma.luau, x MAP_SCALE) como puntos (u, v, semiancho+acera) cada 4 studs."""
	import json
	import os

	ruta = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../src/server/MapData/Westside/Reforma.luau")
	txt = open(ruta).read()
	data = json.loads(txt[txt.index("[==[") + 4 : txt.rindex("]==]")])
	pts = []
	for r in data["roads"]:
		p = [c * 2 for c in r["p"]]
		hw = r["w"] * 2 / 2 + ACERA + MARGEN_CALLE
		for i in range(0, len(p) - 2, 2):
			x0, z0, x1, z1 = p[i], p[i + 1], p[i + 2], p[i + 3]
			n = max(1, int(math.hypot(x1 - x0, z1 - z0) / 4))
			for k in range(n + 1):
				t = k / n
				u, v = uv(x0 + (x1 - x0) * t, z0 + (z1 - z0) * t)
				pts.append((u, v, hw))
	return pts


def pisa_calle(lote, calles):
	"""¿La parcela (u0, v0, u1, v1) toca una calzada o su acera? Devuelve cuánto se mete (0 = nada)."""
	u0, v0, u1, v1 = lote
	peor = 0.0
	for u, v, hw in calles:
		du = max(u0 - u, 0, u - u1)
		dv = max(v0 - v, 0, v - v1)
		if du > hw or dv > hw:
			continue
		peor = max(peor, hw - math.hypot(du, dv))
	return peor


def mundo(u, v):
	return [round(O_UV[0] + u * U_UV[0] + v * V_UV[0], 1), round(O_UV[1] + u * U_UV[1] + v * V_UV[1], 1)]


def medidas(mm):
	xs, ys = [], []
	for b, _ in mm.partes.values():
		for vv in b.verts:
			xs.append(vv.co.x)
			ys.append(vv.co.y)
		b.free()
	return max(xs) - min(xs), max(ys) - min(ys), (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2, min(ys)


def plan(out):
	"""Coloca los edificios en la franja de la playa y apunta en la MEMORIA todo lo que aún no está
	listo: edificios, árboles, palmeras y arbustos. El juego crea marcas invisibles con esto
	(MemoriaService) y pone en ellas los modelos ya subidos."""
	import json

	escena_base()
	calles_ref = calles_reforma()
	edificios, marcas = [], []
	quitados = []

	def colocar(semilla, arqs, v_lote, ancho_min, extra_w, bajo):
		rng = random.Random(semilla)
		orden, idx, puestos = [], 0, []
		for a, b in TRAMOS:
			u = a + rng.uniform(4, 14)
			ini = len(puestos)
			while True:
				if len(orden) <= idx:
					orden += list(arqs) if bajo else rng.sample(arqs, len(arqs))
				arq = orden[idx]
				mm, alto = crear_edificio(arq, "plan", semilla * 100 + idx, False, jardin=not bajo)
				ancho, fondo, cx, cy, ymin = medidas(mm)
				lote_w = max(ancho + extra_w, ancho_min)
				if u + lote_w > b:
					break
				lote = [round(u), v_lote[0], round(u + lote_w), v_lote[1]]
				falta = pisa_calle(lote, calles_ref)
				if falta > 0:
					# NORMA (Caleb, 2026-12-28): la calle se respeta siempre. Se corre la parcela.
					quitados.append((semilla, round(u), round(falta, 1)))
					u += 40
					continue
				puestos.append({"idx": idx, "arq": arq, "alto": alto, "lote": lote})
				idx += 1
				u += lote_w + HUECO
			# el sobrante del tramo se reparte entre los huecos (sin parcelas apiñadas a un lado)
			tramo = puestos[ini:]
			if tramo:
				sobra = b - tramo[-1]["lote"][2]
				for k, t in enumerate(tramo):
					d = round(sobra * (k + 0.5) / len(tramo))
					prueba = [t["lote"][0] + d, t["lote"][1], t["lote"][2] + d, t["lote"][3]]
					if pisa_calle(prueba, calles_ref) == 0:
						t["lote"] = prueba
		return puestos

	torres = colocar(27, ARQUETIPOS, FILA_MAR, 220, 50, False)
	barrio = colocar(28, BAJOS, FILA_BARRIO, 0, 12, True)

	def grupos(lista):
		for g in range(0, len(lista), 4):
			yield lista[g : g + 4]

	# NORMAS (Caleb): 1 de cada 4 entrable, el de mejor ubicación (el más alto, mejores vistas);
	# en esta zona 1 de cada 4 con parking a la vista, y NUNCA el entrable (2026-12-28).
	for gr in grupos(torres):
		mejor = max(gr, key=lambda t: t["alto"])
		for t in gr:
			t["entrable"] = t is mejor
			t["parking"] = None
		cand = [t for t in gr if t is not mejor and t["arq"] is not hotel_deco]
		if cand:
			min(cand, key=lambda t: t["alto"])["parking"] = "podio"
	for gr in grupos(barrio):
		for t in gr:
			t["entrable"] = False
			t["parking"] = None
		ent = [t for t in gr if t["arq"] in (artdeco_bajo, pisos_playa)]
		if ent:
			max(ent, key=lambda t: t["alto"])["entrable"] = True
		cand = [t for t in gr if t["arq"] is pisos_playa and not t["entrable"]]
		if cand:
			cand[0]["parking"] = "pilares"
			cand[0]["arq"] = pisos_pilares
		else:
			libres = [t for t in gr if not t["entrable"]]
			if libres:
				libres[-1]["parking"] = "garaje"

	def apuntar(t, semilla, frente_v, bajo):
		arq, idx = t["arq"], t["idx"]
		ed_id = f"F{semilla}-{idx:02d}"
		u0, v0, u1, v1 = t["lote"]
		rng = random.Random(semilla * 100 + idx)
		if t["parking"] == "garaje":
			# garaje público pequeño del barrio, solo piezas (MemoriaService): sin modelo
			edificios.append({
				"id": ed_id, "arquetipo": "garaje_publico", "semilla": semilla * 100 + idx, "bajo": True,
				"entrable": False, "comprables": [], "lote": t["lote"], "pad": t["lote"], "parking": "garaje",
				"garaje": {"uv": [u0 + 2, v0 + 2, u1 - 2, v1 - 2], "niveles": GAR_PUB_NIV, "alto": POD_H, "boca": -1, "acceso": [v0 + 2, CALLE_V + CALLE_W / 2]},
			})
			return
		jardin = not bajo and t["parking"] is None
		mm, alto = crear_edificio(arq, "plan", semilla * 100 + idx, False, jardin=jardin)
		ancho, fondo, cx, cy, ymin = medidas(mm)
		cu = (u0 + u1) / 2 - cx
		cv = frente_v - ymin
		pb = PB_BAJO if bajo else PB
		pisos = max(1, round((alto - pb) / PLANTA) - (3 if arq is hotel_deco else 0))  # plantas sobre la baja
		e = t["entrable"]
		ed = {
			"id": ed_id,
			"arquetipo": arq.__name__,
			"semilla": semilla * 100 + idx,
			"p": mundo(cu, cv),
			"o": [round(cx, 1), round(cy, 1)],
			"giro": 0,
			"tam": [round(ancho), round(alto), round(fondo)],
			"pisos": pisos,
			"entrable": e,
			"comprables": sorted({max(1, pisos // 2), pisos - 1}) if e else [],
			"uv": [round(cu + cx - ancho / 2), round(cv + cy - fondo / 2), round(cu + cx + ancho / 2), round(cv + cy + fondo / 2)],
			"piscina": e and not bajo,
			"jardin": jardin,
			"bajo": bajo,
			"parking": t["parking"],
			"lote": t["lote"],
			"pad": t["lote"],
		}
		if t["parking"] == "podio":
			ed["garaje"] = {"uv": [u0 + 2, v0 + 2, u1 - 2, v1 - 2], "niveles": POD_NIV, "alto": POD_H, "boca": 1, "acceso": [v1 - 2, CALLE_V - CALLE_W / 2]}
			ed["sobre"] = POD_NIV * POD_H  # la torre va encima del podio
		edificios.append(ed)
		# árboles grandes en el césped de la parcela (lejos del edificio) y palmeras en la entrada
		if jardin:
			bx0, by0, bx1, by1 = ed["uv"]
			n, intentos = 0, 0
			while n < 7 and intentos < 80:
				intentos += 1
				uu, vv = rng.uniform(u0 + 12, u1 - 12), rng.uniform(v0 + 12, v1 - 12)
				if bx0 - 20 < uu < bx1 + 20 and by0 - 20 < vv < by1 + 20:
					continue
				marcas.append({"t": "arbol", "p": mundo(uu, vv), "h": round(rng.uniform(34, 52)), "r": round(rng.uniform(0, 6.28), 2), "lote": 1})
				n += 1
		if not bajo or arq is casa_playa:
			for du in (-24, 24):
				vp = frente_v - 8 if not bajo else frente_v - 2
				marcas.append({"t": "palmera", "p": mundo((u0 + u1) / 2 + du, vp), "h": round(rng.uniform(36, 52)), "r": round(rng.uniform(0, 6.28), 2), "lote": 1})

	for t in torres:
		apuntar(t, 27, FILA_MAR[0] + 10, False)
	for t in barrio:
		apuntar(t, 28, FILA_BARRIO[0] + 6, True)
	# calle de atrás de avenida transversal a avenida transversal (fondo de saco junto al club)
	calles, plazas = [], []
	tramos_calle = []
	for a, b in zip(AVENIDAS_U, AVENIDAS_U[1:]):
		if b <= CLUB_U[0] or a >= CLUB_U[1]:
			tramos_calle.append((a, b))
		else:
			if a < CLUB_U[0]:
				tramos_calle.append((a, CLUB_U[0] - 20))
			if b > CLUB_U[1]:
				tramos_calle.append((CLUB_U[1] + 20, b))
	for a, b in tramos_calle:
		calles.append({"k": "tertiary", "w": CALLE_W, "p": mundo(a, CALLE_V) + mundo(b, CALLE_V)})
	n_p = sum(1 for e in edificios if e.get("parking"))
	n_e = sum(1 for e in edificios if e["entrable"])
	assert not any(e.get("parking") and e["entrable"] for e in edificios), "parking en un entrable"
	print(f"torres {len(torres)}, barrio {len(barrio)}, con parking {n_p}, entrables {n_e}, parcelas corridas por la calle: {len(quitados)}")
	# hilera de palmeras en la acera del bulevar (lado ciudad) y matas en las dunas (lado playa)
	rng = random.Random(99)
	for a, b in TRAMOS + [(50, 850)]:
		u = a
		while u < b:
			marcas.append({"t": "palmera", "p": mundo(u, 462), "h": round(rng.uniform(34, 46)), "r": round(rng.uniform(0, 6.28), 2)})
			u += rng.uniform(32, 46)
	for k in range(70):
		cu, cv = rng.uniform(-3000, 2500), rng.uniform(250, 320)
		for j in range(rng.randint(2, 4)):
			marcas.append({"t": "palmera", "p": mundo(cu + rng.uniform(-14, 14), cv + rng.uniform(-10, 10)), "h": round(rng.uniform(30, 46)), "r": round(rng.uniform(0, 6.28), 2)})
		for j in range(rng.randint(4, 8)):
			marcas.append({"t": "arbusto", "p": mundo(cu + rng.uniform(-22, 22), cv + rng.uniform(-14, 14)), "s": round(rng.uniform(8, 18))})
	datos = {"version": 1, "fuente": "tools/edificios/generar.py", "marco": {"o": O_UV, "u": U_UV, "v": V_UV}, "edificios": edificios, "marcas": marcas, "calles": calles, "plazas": plazas}
	txt = json.dumps(datos, separators=(",", ":"))
	open(out, "w").write(
		"-- Generado por tools/edificios/generar.py --plan. No editar a mano.\n"
		"-- MEMORIA (Caleb, 2026-12-27): dónde irá lo que aún no está listo (edificios de la playa,\n"
		"-- palmeras, arbustos). MemoriaService crea marcas invisibles con esto.\n"
		f"return [==[{txt}]==]\n"
	)
	n_e = sum(1 for x in edificios if x["entrable"])
	print(f"plan: {len(edificios)} edificios ({n_e} entrables), {len(marcas)} marcas -> {out}")


def main():
	args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
	out = args[1] if len(args) > 1 else "out"
	if args and args[0] == "--plan":
		return plan(out)
	if args and args[0] == "--glb":
		return exportar(args[2:], out)
	s = escena_base()
	col = s.collection
	suelo(col)
	info, xfin = barrio(27, 10, col)
	barrio(28, 10, col, fondo=330, con_interior=False)
	barrio(29, 11, col, fondo=650, con_interior=False)
	import json
	import os

	os.makedirs(out, exist_ok=True)
	json.dump(info, open(f"{out}/edificios.json", "w"), indent=1)
	for r in info:
		print(r)
	if args and args[0] == "--glb":
		return
	ent = next(r for r in info if r["entrable"])
	avatar(col, ent["x"] + 2, 4)
	avatar(col, ent["x"] - 7, ent["y"] - 8)
	zp0 = PB + (max(1, (ent["pisos"] - (3 if ent["arquetipo"] == "hotel_deco" else 0)) // 2) - 1) * PLANTA
	for dx, dy in ((-20, -4), (5, -8)):
		mm = Malla("av")
		mm.caja(mat("avatar", (0.9, 0.35, 0.1), 0.5), ent["x"] + dx - 1, ent["y"] + dy - 0.5, ent["x"] + dx + 1, ent["y"] + dy + 0.5, zp0 + 0.35, zp0 + 0.35 + 4.6)
		mm.caja(mat("avatar", (0.9, 0.35, 0.1), 0.5), ent["x"] + dx - 0.6, ent["y"] + dy - 0.6, ent["x"] + dx + 0.6, ent["y"] + dy + 0.6, zp0 + 4.75, zp0 + 5.85)
		mm.crear(col)
	xm = (-10 * 75 + xfin) / 2
	tomas = [
		("playa", (xm - 120, -560, 170), (xm - 40, 40, 120), 26),
		("aerea", (xm + 500, -1100, 650), (xm, 40, 120), 32),
		("calle", (ent["x"] - 40, -60, 6), (ent["x"] + 2, 10, 10), 22),
	]
	s.render.resolution_x, s.render.resolution_y = (640, 360) if __import__("os").environ.get("BAJA") else (1600, 900)
	for nombre, loc, mira, lente in tomas:
		s.camera = cam(s, nombre, loc, mira, lente)
		s.render.filepath = f"{out}/{nombre}.png"
		bpy.ops.render.render(write_still=True)
	# radiografía del edificio entrable: sin fachada, solo vestíbulo, escalera, rellanos y pisos
	# corte en sección: se quita la mitad delantera de la fachada para ver dentro
	bpy.ops.mesh.primitive_cube_add(size=1, location=(ent["x"], ent["y"] - 500, 400))
	corte = bpy.context.active_object
	corte.scale = (400, 1000, 900)
	corte.hide_render = True
	for o in list(bpy.data.objects):
		if o.name.startswith(f"s27e{ent['i']}_") and not o.get("interior") and o.type == "MESH":
			md = o.modifiers.new("corte", "BOOLEAN")
			md.operation = "DIFFERENCE"
			md.object = corte
			md.solver = "MANIFOLD" if "MANIFOLD" in md.bl_rna.properties["solver"].enum_items.keys() else "EXACT"
	pisos = ent["pisos"] - (3 if ent["arquetipo"] == "hotel_deco" else 0)
	zp = PB + (max(1, pisos // 2) - 1) * PLANTA
	for nombre, loc, mira in (
		("interior-escalera", (ent["x"] - 26, ent["y"] - 55, 30), (ent["x"] - 4, ent["y"], 16)),
		("interior-piso", (ent["x"] + 4, ent["y"] - 62, zp + 20), (ent["x"] - 4, ent["y"], zp + 3)),
	):
		s.camera = cam(s, nombre, loc, mira, 24)
		s.render.filepath = f"{out}/{nombre}.png"
		bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
	main()
