#!/usr/bin/env python3
"""Matas de hierba y flores en 3D, hechas por código (sin descargas), para Roblox.

Genera mallas .obj (1 unidad = 1 stud, Y hacia arriba, base en Y=0) y un atlas de color:
  grass_tall.obj   mata alta de pradera (~1,5-2,6 studs: hasta la rodilla/muslo del avatar)
  grass_short.obj  mata baja (~0,7-1,3 studs) para rellenar entre las altas
  flower_yellow.obj  flores amarillas sueltas con tallo, encima de la hierba
  grass_atlas.png  degradado por brizna (base oscura, punta clara) + pétalos

Cada brizna es una tira de triángulos estrecha y curvada con las dos caras (Roblox no
garantiza DoubleSided en MeshParts subidas por Open Cloud). Unos 300-500 triángulos por mata.

Además escribe LaCityMeadow.glb (parches de 4x4 studs para el juego) para subirlo con Open Cloud.

Uso: python3 tools/terrain/grass_mesh.py <carpeta_salida> [semilla]
"""

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ATLAS = 256
BLADE_COLS = 12  # columnas de color de brizna en el 75 % izquierdo del atlas


def atlas(path):
    a = np.zeros((ATLAS, ATLAS, 3), np.float32)
    v = np.linspace(1, 0, ATLAS)[:, None]  # fila 0 = punta (v=1), última = base
    greens = [
        (0.18, 0.30, 0.07), (0.26, 0.40, 0.09), (0.34, 0.48, 0.12), (0.40, 0.52, 0.14),
        (0.22, 0.36, 0.08), (0.30, 0.45, 0.11), (0.44, 0.55, 0.17), (0.28, 0.38, 0.10),
        (0.36, 0.46, 0.13), (0.55, 0.56, 0.25), (0.62, 0.58, 0.30), (0.24, 0.34, 0.09),
    ]  # las dos penúltimas son briznas secas
    cw = int(ATLAS * 0.75) // BLADE_COLS
    for i, g in enumerate(greens):
        g = np.array(g)
        base = g * 0.55
        tip = np.minimum(g * 1.35 + np.array([0.06, 0.05, 0.0]), 1)
        t = v**0.8
        col = base * (1 - t) + tip * t
        a[:, i * cw : (i + 1) * cw] = col[:, None, :]
    # Zona de flor: pétalo amarillo (arriba) y centro naranja (abajo); tallo verde oscuro en el medio.
    x0 = int(ATLAS * 0.75)
    a[: ATLAS // 2, x0:] = (0.98, 0.80, 0.10)
    a[ATLAS // 2 : ATLAS * 3 // 4, x0:] = (0.85, 0.52, 0.06)
    a[ATLAS * 3 // 4 :, x0:] = (0.20, 0.32, 0.08)
    Image.fromarray((a * 255).astype(np.uint8)).save(path)
    return cw / ATLAS


class Mesh:
    def __init__(self):
        self.v, self.vt, self.vn, self.f = [], [], [], []

    def tri_strip(self, left, right, uvl, uvr, normals, up_both=False):
        """Tira de quads entre dos polilíneas, por las dos caras."""
        base = len(self.v)
        for p, q, a, b, n in zip(left, right, uvl, uvr, normals):
            self.v += [p, q]
            self.vt += [a, b]
            self.vn += [n, n]
        k = len(left)
        for s in range(2):  # 0 = cara delantera, 1 = trasera (misma posición, normal invertida)
            off = base
            if s == 1:
                off = len(self.v)
                for i in range(2 * k):
                    self.v.append(self.v[base + i])
                    self.vt.append(self.vt[base + i])
                    self.vn.append(self.vn[base + i] if up_both else tuple(-c for c in self.vn[base + i]))
            for i in range(k - 1):
                a, b, c, d = off + 2 * i, off + 2 * i + 1, off + 2 * i + 2, off + 2 * i + 3
                if s == 0:
                    self.f += [(a, b, d), (a, d, c)]
                else:
                    self.f += [(a, d, b), (a, c, d)]

    def tri_count(self):
        return len(self.f)

    def save(self, path):
        with open(path, "w") as fh:
            fh.write("# LaCity - malla generada por tools/terrain/grass_mesh.py\n")
            for p in self.v:
                fh.write("v %.4f %.4f %.4f\n" % p)
            for t in self.vt:
                fh.write("vt %.4f %.4f\n" % t)
            for n in self.vn:
                fh.write("vn %.4f %.4f %.4f\n" % n)
            for a, b, c in self.f:
                fh.write("f %d/%d/%d %d/%d/%d %d/%d/%d\n" % (a + 1, a + 1, a + 1, b + 1, b + 1, b + 1, c + 1, c + 1, c + 1))


def norm(v):
    n = math.sqrt(sum(c * c for c in v)) or 1
    return tuple(c / n for c in v)


def blade(mesh, rng, x, z, height, width, lean, yaw, col_u, col_w, segs=3):
    """Brizna curvada: se inclina en la dirección yaw y se curva más hacia la punta."""
    dx, dz = math.cos(yaw), math.sin(yaw)
    sx, sz = -dz, dx  # dirección del ancho
    left, right, uvl, uvr, nrm = [], [], [], [], []
    u0 = col_u + col_w * 0.15
    u1 = col_u + col_w * 0.85
    for i in range(segs + 1):
        t = i / segs
        bend = lean * t * t * height
        cx, cy, cz = x + dx * bend, height * t * (1 - 0.25 * lean * t), z + dz * bend
        w = width * (1 - t) ** 0.9 * 0.5 + 0.004
        left.append((cx - sx * w, cy, cz - sz * w))
        right.append((cx + sx * w, cy, cz + sz * w))
        uvl.append((u0, t))
        uvr.append((u1, t))
        # Normal: perpendicular a la tira, hacia "fuera" de la curva, un poco hacia arriba (luz suave).
        tang = norm((dx * 2 * lean * t * height, height * (1 - 0.5 * lean * t), dz * 2 * lean * t * height))
        side = (sx, 0, sz)
        n = norm(
            (tang[1] * side[2] - tang[2] * side[1], tang[2] * side[0] - tang[0] * side[2], tang[0] * side[1] - tang[1] * side[0])
        )
        n = norm((n[0], abs(n[1]) + 0.6, n[2]))
        nrm.append(n)
    mesh.tri_strip(left, right, uvl, uvr, nrm)


def clump(rng, blades, radius, h_range, w_range, lean_range, col_w, dry_chance=0.12):
    m = Mesh()
    for _ in range(blades):
        r = radius * math.sqrt(rng.uniform())
        a = rng.uniform(0, 2 * math.pi)
        x, z = math.cos(a) * r, math.sin(a) * r
        h = rng.uniform(*h_range)
        yaw = a + rng.normal(0, 0.6)  # las briznas se abren hacia fuera
        col = rng.integers(9, 11) if rng.uniform() < dry_chance else rng.choice([0, 1, 2, 3, 4, 5, 6, 7, 8, 11])
        blade(m, rng, x, z, h, rng.uniform(*w_range), rng.uniform(*lean_range), yaw, col * col_w, col_w)
    return m


def flowers(rng, count=5, radius=1.2):
    m = Mesh()
    u_stem, u_pet = 0.875, 0.875
    for _ in range(count):
        r = radius * math.sqrt(rng.uniform())
        a = rng.uniform(0, 2 * math.pi)
        x, z = math.cos(a) * r, math.sin(a) * r
        h = rng.uniform(1.6, 2.5)
        lean = rng.uniform(0.05, 0.2)
        yaw = rng.uniform(0, 2 * math.pi)
        # tallo (v en la zona verde oscura del atlas: 0-0.25)
        segs = 3
        left, right, uvl, uvr, nrm = [], [], [], [], []
        for i in range(segs + 1):
            t = i / segs
            cx = x + math.cos(yaw) * lean * t * t * h
            cz = z + math.sin(yaw) * lean * t * t * h
            w = 0.03
            left.append((cx - w, h * t, cz))
            right.append((cx + w, h * t, cz))
            uvl.append((u_stem, 0.05 + 0.15 * t))
            uvr.append((u_stem + 0.01, 0.05 + 0.15 * t))
            nrm.append((0, 0.6, 0.8))
        m.tri_strip(left, right, uvl, uvr, nrm)
        tx, ty, tz = left[-1][0] + 0.03, h, left[-1][2]
        # corola: 6 pétalos (quads algo inclinados hacia arriba) + centro
        pr = rng.uniform(0.17, 0.25)
        for k in range(6):
            ang = k * math.pi / 3 + rng.uniform(-0.15, 0.15)
            ca, sa = math.cos(ang), math.sin(ang)
            sx, sz = -sa, ca
            pw = pr * 0.32
            tip = (tx + ca * pr, ty + pr * 0.25, tz + sa * pr)
            base_l = (tx - sx * pw * 0.3, ty, tz - sz * pw * 0.3)
            base_r = (tx + sx * pw * 0.3, ty, tz + sz * pw * 0.3)
            mid_l = (tx + ca * pr * 0.55 - sx * pw, ty + pr * 0.12, tz + sa * pr * 0.55 - sz * pw)
            mid_r = (tx + ca * pr * 0.55 + sx * pw, ty + pr * 0.12, tz + sa * pr * 0.55 + sz * pw)
            n = (0, 1, 0)
            m.tri_strip(
                [base_l, mid_l, tip], [base_r, mid_r, tip], [(u_pet, 0.80)] * 3, [(u_pet + 0.01, 0.95)] * 3, [n, n, n], up_both=True
            )
        c = 0.05
        m.tri_strip(
            [(tx - c, ty + 0.05, tz - c), (tx - c, ty + 0.05, tz + c)],
            [(tx + c, ty + 0.05, tz - c), (tx + c, ty + 0.05, tz + c)],
            [(u_pet, 0.35)] * 2,
            [(u_pet + 0.01, 0.4)] * 2,
            [(0, 1, 0)] * 2,
            up_both=True,
        )
    return m


def write_glb(path, meshes, atlas_png):
    """Un .glb con un nodo (MeshPart en Roblox) por malla y el atlas incrustado como color base.

    Roblox convierte cada nodo en una MeshPart con SurfaceAppearance (probado en el hilo de Poly Haven)."""
    import json
    import struct

    bins, views, accessors, gl_meshes, nodes = bytearray(), [], [], [], []

    def add(data, target=None):
        while len(bins) % 4:
            bins.append(0)
        off = len(bins)
        bins.extend(data)
        v = {"buffer": 0, "byteOffset": off, "byteLength": len(data)}
        if target:
            v["target"] = target
        views.append(v)
        return len(views) - 1

    for name, m in meshes.items():
        pos = np.array(m.v, np.float32)
        uv = np.array(m.vt, np.float32)
        uv[:, 1] = 1 - uv[:, 1]  # glTF: v hacia abajo
        nrm = np.array(m.vn, np.float32)
        idx = np.array(m.f, np.uint32).reshape(-1)
        acc = []
        for arr, typ in ((pos, "VEC3"), (nrm, "VEC3"), (uv, "VEC2")):
            a = {"bufferView": add(arr.tobytes(), 34962), "componentType": 5126, "count": len(arr), "type": typ}
            if arr is pos:
                a["min"], a["max"] = pos.min(0).tolist(), pos.max(0).tolist()
            accessors.append(a)
            acc.append(len(accessors) - 1)
        accessors.append({"bufferView": add(idx.tobytes(), 34963), "componentType": 5125, "count": len(idx), "type": "SCALAR"})
        gl_meshes.append(
            {
                "name": name,
                "primitives": [
                    {"attributes": {"POSITION": acc[0], "NORMAL": acc[1], "TEXCOORD_0": acc[2]}, "indices": len(accessors) - 1, "material": 0}
                ],
            }
        )
        nodes.append({"name": name, "mesh": len(gl_meshes) - 1, "translation": [len(nodes) * 8.0, 0, 0]})
    img_view = add(Path(atlas_png).read_bytes())
    gltf = {
        "asset": {"version": "2.0", "generator": "LaCity grass_mesh.py"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": gl_meshes,
        "materials": [
            {
                "name": "LaCityGrass",
                "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicFactor": 0.0, "roughnessFactor": 0.85},
                "doubleSided": True,
            }
        ],
        "textures": [{"source": 0, "sampler": 0}],
        "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}],
        "images": [{"bufferView": img_view, "mimeType": "image/png"}],
        "accessors": accessors,
        "bufferViews": views,
        "buffers": [{"byteLength": len(bins)}],
    }
    js = json.dumps(gltf, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    while len(bins) % 4:
        bins.append(0)
    with open(path, "wb") as fh:
        fh.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(bins)))
        fh.write(struct.pack("<II", len(js), 0x4E4F534A) + js)
        fh.write(struct.pack("<II", len(bins), 0x004E4942) + bytes(bins))


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    rng = np.random.default_rng(int(sys.argv[2]) if len(sys.argv) > 2 else 3)
    out.mkdir(parents=True, exist_ok=True)
    col_w = atlas(out / "grass_atlas.png")
    meshes = {
        "grass_tall": clump(rng, 34, 0.9, (1.5, 2.6), (0.10, 0.17), (0.25, 0.7), col_w),
        "grass_short": clump(rng, 26, 0.8, (0.7, 1.3), (0.09, 0.15), (0.2, 0.6), col_w),
        "flower_yellow": flowers(rng),
        # Para el juego: parches de 4x4 studs (una muestra de la vegetación cubre su celda entera).
        "MeadowTall": clump(rng, 80, 2.1, (1.4, 2.6), (0.10, 0.17), (0.25, 0.7), col_w),
        "MeadowShort": clump(rng, 70, 2.1, (0.6, 1.3), (0.09, 0.15), (0.2, 0.6), col_w),
        "MeadowFlowers": flowers(rng, count=6, radius=1.8),
    }
    for name, m in meshes.items():
        m.save(out / f"{name}.obj")
        print(name, m.tri_count(), "triángulos")
    game = {k: meshes[k] for k in ("MeadowTall", "MeadowShort", "MeadowFlowers")}
    write_glb(out / "LaCityMeadow.glb", game, out / "grass_atlas.png")


if __name__ == "__main__":
    main()
