#!/usr/bin/env python3
"""Fotos de prueba de los modelos de calle (Blender/Cycles por pip: `pip install bpy`).

Monta un tramo de avenida a la escala del juego (Profiles.avenida: carriles de 12 studs, mediana 10,
bordillo 0,8, acera 22) con las texturas de tools/calles/texturas.py y saca dos vistas por modelo:
  <modelo>-calle.jpg   cámara de persecución detrás del coche
  <modelo>-detalle.jpg a ras de suelo junto al bordillo

Uso: python3 tools/calles/render.py <carpeta_texturas> <carpeta_fotos> [modelo ...]
Variables: MUESTRAS (24), ANCHO (800), ALTO (450).
"""

import math
import os
import sys
from pathlib import Path

import bpy

TEX = Path(sys.argv[1])
OUT = Path(sys.argv[2])
ONLY = sys.argv[3:]

# modelo -> (asfalto, studs por tesela, pintura, acera, extras)
MODELOS = {
    "nuevo": ("asfalto_nuevo", 12, "pintura_nueva", "acera", {}),
    "gastado": ("asfalto_gastado", 12, "pintura_gastada", "acera_gastada", {"brea": True, "parches": True}),
    "costero": ("asfalto_costero", 12, "pintura_gastada", "acera", {"arena": True}),
    "hormigon": ("hormigon_losa", 12, "pintura_nueva", "acera", {}),
}

LANE, MEDIAN, BIKE, GUTTER, CURB, WALK = 12, 10, 7, 2.2, 0.8, 22
Y0, Y1 = -80, 700
WHITE = (0.86, 0.86, 0.83)
YELLOW = (0.86, 0.60, 0.12)
GREEN = (0.07, 0.30, 0.13)


def escena():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    import addon_utils

    addon_utils.enable("cycles")
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.samples = int(os.environ.get("MUESTRAS", 24))
    s.cycles.use_denoising = True
    s.render.resolution_x = int(os.environ.get("ANCHO", 800))
    s.render.resolution_y = int(os.environ.get("ALTO", 450))
    s.render.image_settings.file_format = "JPEG"
    s.render.image_settings.quality = 90
    s.view_settings.view_transform = "AgX"
    s.view_settings.look = "AgX - Medium High Contrast"
    s.view_settings.exposure = -1.1
    w = bpy.data.worlds.new("cielo")
    s.world = w
    w.use_nodes = True
    sky = w.node_tree.nodes.new("ShaderNodeTexSky")
    sky.sky_type = "MULTIPLE_SCATTERING"
    sky.sun_elevation = math.radians(38)
    sky.sun_rotation = math.radians(150)
    w.node_tree.links.new(sky.outputs[0], w.node_tree.nodes["Background"].inputs[0])
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.12
    sol = bpy.data.lights.new("sol", "SUN")
    sol.energy = 3.8
    sol.angle = math.radians(0.6)
    sol.color = (1.0, 0.88, 0.74)
    o = bpy.data.objects.new("sol", sol)
    o.rotation_euler = (math.radians(52), 0, math.radians(140))
    s.collection.objects.link(o)
    return s


def imagen(nombre, color):
    img = bpy.data.images.load(str(TEX / f"lacity_{nombre}.png"), check_existing=True)
    if not color:
        img.colorspace_settings.name = "Non-Color"
    return img


def mat_pbr(clave, tex, tile, tinte=(1, 1, 1), fuerza=1.0):
    """Material con color/normal/rugosidad en coordenadas del mundo (como una MaterialVariant)."""
    m = bpy.data.materials.get(clave)
    if m:
        return m
    m = bpy.data.materials.new(clave)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1 / tile, 1 / tile, 1 / tile)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])

    def tx(sufijo, color):
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = imagen(f"{tex}_{sufijo}", color)
        n.interpolation = "Cubic"
        nt.links.new(mp.outputs["Vector"], n.inputs["Vector"])
        return n

    c = tx("color", True)
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1
    nt.links.new(c.outputs["Color"], mul.inputs["A"])
    mul.inputs["B"].default_value = (*tinte, 1)
    nt.links.new(mul.outputs["Result"], bsdf.inputs["Base Color"])
    r = tx("rough", False)
    nt.links.new(r.outputs["Color"], bsdf.inputs["Roughness"])
    nrm = tx("normal", False)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = fuerza
    nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def mat_liso(clave, color, rough=0.8):
    m = bpy.data.materials.get(clave) or bpy.data.materials.new(clave)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    return m


class Malla:
    """Acumula cajas y polígonos por material y crea un solo objeto (rápido de renderizar)."""

    def __init__(self, nombre):
        self.nombre, self.v, self.f, self.mi, self.mats = nombre, [], [], [], []

    def _m(self, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def poli(self, mat, pts, z):
        i = len(self.v)
        self.v += [(x, y, z) for x, y in pts]
        self.f.append(tuple(range(i, i + len(pts))))
        self.mi.append(self._m(mat))

    def caja(self, mat, x0, y0, x1, y1, z0, z1):
        i = len(self.v)
        self.v += [(x, y, z) for z in (z0, z1) for (x, y) in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
        k = self._m(mat)
        for f in ((4, 5, 6, 7), (0, 3, 2, 1), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            self.f.append(tuple(i + a for a in f))
            self.mi.append(k)

    def crear(self):
        me = bpy.data.meshes.new(self.nombre)
        me.from_pydata(self.v, [], self.f)
        for m in self.mats:
            me.materials.append(m)
        for p, k in zip(me.polygons, self.mi):
            p.material_index = k
        me.update()
        o = bpy.data.objects.new(self.nombre, me)
        bpy.context.scene.collection.objects.link(o)
        return o


def tramo(modelo):
    asf, tile, pint, acera, extra = MODELOS[modelo]
    A = mat_pbr("asf", asf, tile, fuerza=1.0)
    PW = mat_pbr("pw", pint, 8, WHITE, 0.6)
    PY = mat_pbr("py", pint, 8, YELLOW, 0.6)
    PG = mat_pbr("pg", pint, 8, GREEN, 0.6)
    W = mat_pbr("acera", acera, 7)
    C = mat_pbr("bordillo", "bordillo", 6)
    G = mat_pbr("cuneta", "hormigon_losa", 6, (0.92, 0.91, 0.88))
    cesped = mat_liso("cesped", (0.16, 0.24, 0.08), 0.95)
    m = Malla("calle")
    pz = 0.015  # pintura: lámina plana sobre el asfalto
    edge = MEDIAN / 2 + 3 * LANE + BIKE  # borde de calzada (cuneta empieza aquí)
    m.caja(A, -edge, Y0, edge, Y1, -1, 0)
    for s in (-1, 1):

        def X(a, b):
            return (min(s * a, s * b), max(s * a, s * b))

        # mediana: doble amarilla en el borde y rayado diagonal (cebreado) dentro
        for off in (MEDIAN / 2 - 0.55, MEDIAN / 2 - 1.55):
            x0, x1 = X(off, off + 0.5)
            m.caja(PY, x0, Y0, x1, Y1, 0, pz)
        # líneas discontinuas entre carriles (3 m pintados, 9 m sin pintar, a escala 3,5)
        for n in (1, 2):
            xc = MEDIAN / 2 + n * LANE
            x0, x1 = X(xc - 0.25, xc + 0.25)
            y = Y0
            while y < Y1:
                m.caja(PW, x0, y, x1, y + 10.5, 0, pz)
                y += 42
        # línea de borde y carril bici verde con su raya
        xe = MEDIAN / 2 + 3 * LANE
        x0, x1 = X(xe - 0.6, xe)
        m.caja(PW, x0, Y0, x1, Y1, 0, pz)
        x0, x1 = X(xe, xe + BIKE)
        m.caja(PG, x0, Y0, x1, Y1, 0, pz * 0.6)
        # cuneta de hormigón, bordillo, acera y franja de césped
        x0, x1 = X(edge, edge + GUTTER)
        m.caja(G, x0, Y0, x1, Y1, -1, 0.03)
        x0, x1 = X(edge + GUTTER, edge + GUTTER + 0.9)
        m.caja(C, x0, Y0, x1, Y1, -1, CURB)
        x0, x1 = X(edge + GUTTER + 0.9, edge + GUTTER + WALK)
        m.caja(W, x0, Y0, x1, Y1, -1, CURB)
        x0, x1 = X(edge + GUTTER + WALK, edge + GUTTER + WALK + 60)
        m.caja(cesped, x0, Y0, x1, Y1, -1, CURB + 0.1)
    # cebreado de la mediana
    y = Y0
    while y < Y1:
        for dx in (0,):
            m.poli(PY, [(-3.4 + dx, y), (-3.4 + dx, y + 1.4), (3.4 + dx, y + 6.2), (3.4 + dx, y + 4.8)], pz)
        y += 14
    # flechas en los carriles derechos y paso de peatones con línea de detención
    for n in range(3):
        xc = MEDIAN / 2 + LANE * (n + 0.5)
        for ya in (120, 330):
            m.poli(PW, [(xc - 0.5, ya), (xc + 0.5, ya), (xc + 0.5, ya + 12), (xc - 0.5, ya + 12)], pz)
            m.poli(PW, [(xc - 2.0, ya + 12), (xc + 2.0, ya + 12), (xc, ya + 17)], pz)
    ys = 430
    x0 = MEDIAN / 2
    m.caja(PW, x0, ys, x0 + 3 * LANE, ys + 2, 0, pz)
    x = -edge + 1
    while x < edge - 2:
        m.caja(PW, x, ys + 6, x + 2.6, ys + 22, 0, pz)
        x += 5.2
    # desgaste (en el juego son piezas Wear): brea en grietas, parches y arena del viento
    if extra.get("brea"):
        brea = mat_liso("brea", (0.05, 0.05, 0.055), 0.4)
        import random

        rnd = random.Random(4)
        for _ in range(26):
            x, y = rnd.uniform(-edge, edge), rnd.uniform(-20, 460)
            a = rnd.uniform(-0.6, 0.6) + (math.pi / 2 if rnd.random() < 0.5 else 0)
            for _k in range(rnd.randint(4, 9)):
                a += rnd.uniform(-0.5, 0.5)
                nx, ny = x + math.cos(a) * 4, y + math.sin(a) * 4
                w = 0.35
                px, py = -math.sin(a) * w, math.cos(a) * w
                m.poli(brea, [(x - px, y - py), (nx - px, ny - py), (nx + px, ny + py), (x + px, y + py)], 0.008)
                x, y = nx, ny
    if extra.get("parches"):
        parche = mat_pbr("parche", "asfalto_nuevo", 12, (0.95, 0.95, 0.95))
        for x, y, w, h in ((20, 40, 9, 6), (-30, 150, 12, 5), (31, 210, 6, 10), (12, 300, 14, 7)):
            m.caja(parche, x, y, x + w, y + h, 0, 0.006)
    if extra.get("arena"):
        arena = mat_liso("arena", (0.78, 0.70, 0.55), 0.95)
        import random

        rnd = random.Random(7)
        for s in (-1, 1):
            y = Y0
            while y < Y1:
                w = rnd.uniform(0.6, 3.5)
                l = rnd.uniform(6, 30)
                xa = s * edge
                m.poli(arena, [(xa, y), (xa - s * w, y + l * 0.3), (xa - s * w * 0.6, y + l * 0.8), (xa, y + l)], 0.02)
                y += l + rnd.uniform(2, 20)
    m.crear()


def entorno():
    """Farolas, coche de referencia y bloques de fondo (sin detalle: solo dan escala)."""
    poste = mat_liso("poste", (0.25, 0.26, 0.27), 0.5)
    coche = mat_liso("coche", (0.16, 0.02, 0.025), 0.25)
    cristal = mat_liso("cristal", (0.02, 0.02, 0.03), 0.05)
    edif = mat_liso("edif", (0.50, 0.48, 0.44), 0.8)
    palma = mat_liso("palma", (0.38, 0.30, 0.20), 0.9)
    m = Malla("entorno")
    edge = MEDIAN / 2 + 3 * LANE + BIKE + GUTTER
    for s in (-1, 1):
        for y in range(-40, 700, 70):
            x = s * (edge + 2)
            m.caja(poste, x - 0.35, y - 0.35, x + 0.35, y + 0.35, CURB, CURB + 30)
            m.caja(poste, min(x, x - s * 9), y - 0.3, max(x, x - s * 9), y + 0.3, CURB + 29.4, CURB + 30)
        for y in range(-5, 700, 55):
            x = s * (edge + 14)
            m.caja(palma, x - 0.7, y - 0.7, x + 0.7, y + 0.7, CURB, CURB + 34)
        for k, y in enumerate(range(-60, 900, 90)):
            x = s * (edge + WALK + 40)
            h = 60 + (k * 37 % 5) * 45
            m.caja(edif, min(x, x + s * 70), y, max(x, x + s * 70), y + 70, CURB, h)
    # coche (furgoneta) en el carril central
    xc = MEDIAN / 2 + LANE * 1.5
    m.caja(coche, xc - 3.6, 0, xc + 3.6, 18, 1.1, 7.5)
    m.caja(cristal, xc - 3.3, 0.6, xc + 3.3, 17.6, 5.2, 7.2)
    m.caja(coche, xc - 3.5, 0.4, xc + 3.5, 17.0, 7.2, 8.4)
    for dx in (-2.8, 2.8):
        for dy in (3.0, 15.0):
            m.caja(cristal, xc + dx - 0.6, dy - 1.4, xc + dx + 0.6, dy + 1.4, 0, 2.6)
    m.crear()


def camara(nombre, pos, mira, lente):
    cam = bpy.data.cameras.new(nombre)
    cam.lens = lente
    cam.clip_end = 5000
    o = bpy.data.objects.new(nombre, cam)
    bpy.context.scene.collection.objects.link(o)
    o.location = pos
    d = [mira[i] - pos[i] for i in range(3)]
    o.rotation_euler = (
        math.atan2(math.hypot(d[0], d[1]), -d[2]),
        0,
        math.atan2(d[1], d[0]) - math.pi / 2,
    )
    return o


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for modelo in ONLY or MODELOS:
        s = escena()
        tramo(modelo)
        entorno()
        xc = MEDIAN / 2 + LANE * 1.5
        vistas = {
            "calle": ((xc - 2, -34, 15), (xc - 4, 140, 2), 26),
            "detalle": ((MEDIAN / 2 + LANE * 2.6, 40, 4.0), (MEDIAN / 2 + LANE * 1.4, 58, -1.5), 24),
        }
        for v, (pos, mira, lente) in vistas.items():
            s.camera = camara(v, pos, mira, lente)
            s.render.filepath = str(OUT / f"{modelo}-{v}.jpg")
            bpy.ops.render.render(write_still=True)
            print("foto", modelo, v, flush=True)


main()
