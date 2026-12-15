"""Crea un KN5 de prueba (formato de Assetto Corsa) a partir de un GLB con licencia libre.

Sirve para probar el lector sin usar mods de terceros. Pone nombres al estilo de AC
(WHEEL_LF, STEER_HR, COCKPIT_HR, DOOR_L...), texturas DDS sin comprimir, un SHADOW y un
COCKPIT_LR que el taller debe ignorar, y deja el coche en espejo (eje X) para comprobar
que el taller lo corrige.

    python hacer_kn5.py CarConcept.glb prueba.kn5
"""

import re
import struct
import sys

import bpy
import numpy as np
from mathutils import Matrix

src, dst = sys.argv[-2], sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)

WHEEL = {"FrontL": "LF", "FrontR": "RF", "RearL": "LR", "RearR": "RR"}


def ac_name(o) -> tuple[str, str]:
    """(grupo AC, nombre de la malla)"""
    n = o.name
    chain = []
    p = o
    while p:
        chain.append(p.name)
        p = p.parent
    text = " ".join(chain)
    m = re.search(r"Wheel(FrontL|FrontR|RearL|RearR)", text)
    if m:
        c = WHEEL[m.group(1)]
        if "BrakePad" in n:
            return f"SUSP_{c}", f"CALIPER_{c}"
        kind = "DISC" if "Disc" in n else "RIM" if "Rim" in n else "TYRE"
        return f"WHEEL_{c}", f"{kind}_{c}_{n}"
    if "InteriorSteeringCylinder" in text and "Dash" not in n:
        return "STEER_HR", "STEER_" + n
    if "BodyDoorL" in text:
        return "DOOR_L", n
    if "BodyDoorR" in text:
        return "DOOR_R", n
    if n == "BodyWindshield":
        return "BODY", "GLASS_WINDSCREEN"
    if n.startswith("Interior"):
        return "COCKPIT_HR", n
    return "BODY", n


def dds(arr: np.ndarray) -> bytes:
    """DDS RGBA de 8 bits sin comprimir (arr: alto x ancho x 4, 0..1, origen abajo)."""
    h, w = arr.shape[:2]
    hdr = bytearray(128)
    hdr[0:4] = b"DDS "
    struct.pack_into("<IIIIIII", hdr, 4, 124, 0x100F, h, w, w * 4, 0, 1)
    struct.pack_into("<II", hdr, 76, 32, 0x41)
    struct.pack_into("<IIIIII", hdr, 84, 0, 32, 0x00FF0000, 0x0000FF00, 0x000000FF, 0xFF000000)
    struct.pack_into("<I", hdr, 108, 0x1000)
    px = (np.clip(arr[::-1], 0, 1) * 255).astype(np.uint8)
    bgra = px[:, :, [2, 1, 0, 3]]
    return bytes(hdr) + bgra.tobytes()


def image_array(img, size=256) -> np.ndarray:
    img = img.copy()
    img.scale(size, size)
    a = np.empty(size * size * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(size, size, 4)


def s(text: str) -> bytes:
    b = text.encode()
    return struct.pack("<I", len(b)) + b


textures: dict[str, bytes] = {}
materials = []
for mat in bpy.data.materials:
    b = mat.node_tree.nodes.get("Principled BSDF") if mat.use_nodes else None
    slots = {}
    props = {"ksAmbient": 0.6, "ksDiffuse": 0.8, "ksSpecular": 0.4, "ksSpecularEXP": 40.0}
    shader = "ksPerPixel"
    if b:
        col = b.inputs["Base Color"]
        if col.links and col.links[0].from_node.type == "TEX_IMAGE":
            img = col.links[0].from_node.image
            textures.setdefault(img.name + ".dds", dds(image_array(img)))
            slots["txDiffuse"] = img.name + ".dds"
        else:
            c = list(col.default_value)
            name = f"flat_{mat.name}.dds"
            textures[name] = dds(np.tile(np.array(c, np.float32), (4, 4, 1)))
            slots["txDiffuse"] = name
        nm = b.inputs["Normal"]
        if nm.links and nm.links[0].from_node.type == "NORMAL_MAP":
            t = nm.links[0].from_node.inputs["Color"].links
            if t and t[0].from_node.type == "TEX_IMAGE":
                img = t[0].from_node.image
                textures.setdefault(img.name + "_nm.dds", dds(image_array(img)))
                slots["txNormal"] = img.name + "_nm.dds"
                shader = "ksPerPixelNM"
        r = b.inputs["Roughness"].default_value
        props["ksSpecularEXP"] = float(2 ** ((1 - r) * 9))
        if b.inputs["Metallic"].default_value > 0.5:
            props["fresnelMaxLevel"] = 0.6
        if "Paint" in mat.name:
            shader = "ksPerPixelMultiMap_damage_dirt"
            props["fresnelMaxLevel"] = 0.4
    glass = "Glass" in mat.name
    materials.append((mat.name, shader, 1 if glass else 0, props, slots))
mat_index = {m[0]: i for i, m in enumerate(materials)}

# AC: Y arriba. Blender: Z arriba. Además espejo en X para probar la corrección.
to_ac = Matrix.Scale(-1, 4, (1, 0, 0)) @ Matrix.Rotation(-1.5707963, 4, "X")

groups: dict[str, list[bytes]] = {}


def mesh_node(o, name) -> list[bytes]:
    me = o.data.copy()
    me.transform(to_ac @ o.matrix_world)
    me.calc_loop_triangles()
    out = []
    for mi, m in enumerate(me.materials):
        tris = [t for t in me.loop_triangles if t.material_index == mi]
        if not tris:
            continue
        uv = me.uv_layers.active.data if me.uv_layers.active else None
        verts, idx, seen = [], [], {}
        for t in tris:
            for li in reversed(t.loops):  # espejo: invertir el orden
                lo = me.loops[li]
                v = me.vertices[lo.vertex_index].co
                n = t.split_normals[list(t.loops).index(li)]
                u = uv[li].uv if uv else (0, 0)
                key = (lo.vertex_index, round(u[0], 5), round(u[1], 5))
                if key not in seen:
                    seen[key] = len(verts)
                    verts.append(struct.pack("<11f", v.x, v.y, v.z, n[0], n[1], n[2], u[0], 1 - u[1], 0, 0, 0))
                idx.append(seen[key])
                if len(verts) > 65000:
                    raise SystemExit("malla demasiado grande para u16")
        body = struct.pack("<I", 2) + s(f"{name}_{mi}") + struct.pack("<IB", 0, 1)
        body += struct.pack("<BBB", 1, 1, 0) + struct.pack("<I", len(verts)) + b"".join(verts)
        body += struct.pack("<I", len(idx)) + struct.pack(f"<{len(idx)}H", *idx)
        body += struct.pack("<II", mat_index.get(m.name if m else "", 0), 0) + struct.pack("<6f", 0, 1e6, 0, 0, 0, 10)
        body += b"\x01"
        out.append(body)
    return out


for o in bpy.data.objects:
    if o.type != "MESH" or "License" in o.name:
        continue
    g, n = ac_name(o)
    groups.setdefault(g, []).extend(mesh_node(o, n))
# piezas que el taller debe ignorar
groups["COCKPIT_LR"] = groups["COCKPIT_HR"][:1]
groups["SHADOW_BODY"] = groups["BODY"][:1]
# matrícula con marca (debe quitarse)
for o in bpy.data.objects:
    if o.name == "License Plate":
        groups["PLATE_REAR"] = mesh_node(o, "PLATE")

ident = struct.pack("<16f", *[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1])
nodes = b""
for g, kids in groups.items():
    nodes += struct.pack("<I", 1) + s(g) + struct.pack("<IB", len(kids), 1) + ident + b"".join(kids)
root = struct.pack("<I", 1) + s("CarConcept_AC") + struct.pack("<IB", len(groups), 1) + ident + nodes

out = b"sc6969" + struct.pack("<I", 5)
out += struct.pack("<I", len(textures))
for name, data in textures.items():
    out += struct.pack("<I", 1) + s(name) + struct.pack("<I", len(data)) + data
out += struct.pack("<I", len(materials))
for name, shader, blend, props, slots in materials:
    out += s(name) + s(shader) + struct.pack("<BBI", blend, 0, 0)
    out += struct.pack("<I", len(props))
    for k, v in props.items():
        out += s(k) + struct.pack("<f", v) + b"\0" * 36
    out += struct.pack("<I", len(slots))
    for i, (k, v) in enumerate(slots.items()):
        out += s(k) + struct.pack("<I", i) + s(v)
out += root
open(dst, "wb").write(out)
print(f"KN5 de prueba: {len(out) / 1e6:.1f} MB, {len(textures)} texturas, {len(materials)} materiales, grupos {list(groups)}")
