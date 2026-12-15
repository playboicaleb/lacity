"""Lector de KN5 (Assetto Corsa) v5/v6 sin cifrar, sin dependencias.

Estructura contrastada con actools (gro-ove/actools, Kn5Reader/Kn5Writer) y con
tools/taller/serie/kn5.js de Codex. Devuelve texturas, materiales y el árbol de nodos.
Los KN5 cifrados (o "desencriptados" por terceros) no se admiten a propósito.
"""

import struct

MAX_VERTS = 3_000_000


class KN5Error(Exception):
    pass


class Reader:
    def __init__(self, data: bytes):
        self.d = memoryview(data)
        self.p = 0

    def take(self, n: int) -> memoryview:
        if n < 0 or self.p + n > len(self.d):
            raise KN5Error("KN5 incompleto o con una estructura que no es la estándar")
        self.p += n
        return self.d[self.p - n : self.p]

    def u8(self) -> int:
        return self.take(1)[0]

    def u32(self) -> int:
        return struct.unpack_from("<I", self.take(4))[0]

    def f32(self) -> float:
        return struct.unpack_from("<f", self.take(4))[0]

    def count(self, limit: int) -> int:
        n = self.u32()
        if n > limit:
            raise KN5Error("Recuento fuera de rango: KN5 dañado o cifrado")
        return n

    def string(self, n: int | None = None) -> str:
        if n is None:
            n = self.count(65536)
        return bytes(self.take(n)).decode("utf-8", "replace")


def read(data: bytes) -> dict:
    r = Reader(data)
    if r.string(6) != "sc6969":
        raise KN5Error("No es un KN5 abierto (falta la cabecera sc6969)")
    version = r.u32()
    if version not in (5, 6):
        raise KN5Error(f"Versión KN5 {version} no admitida (solo 5 y 6 sin cifrar)")
    if version == 6:
        r.take(4)
    textures = {}
    for _ in range(r.count(8192)):
        r.take(4)  # activa
        name = r.string()
        size = r.u32()
        textures[name] = bytes(r.take(size))
    materials = []
    for _ in range(r.count(8192)):
        mat = {"name": r.string(), "shader": r.string(), "blend": r.u8(), "alpha_test": r.u8()}
        r.take(4)  # depth mode
        props = {}
        for _ in range(r.count(1024)):
            key = r.string()
            props[key] = r.f32()
            r.take(36)  # vec2 + vec3 + vec4 sin uso
        mat["props"] = props
        slots = {}
        for _ in range(r.count(512)):
            slot = r.string()
            r.take(4)
            slots[slot] = r.string()
        mat["textures"] = slots
        materials.append(mat)
    total = [0]

    def node(depth: int) -> dict:
        if depth > 128:
            raise KN5Error("Jerarquía demasiado profunda")
        kind = r.u32()
        n = {"kind": kind, "name": r.string()}
        children = r.count(65536)
        n["active"] = bool(r.u8())
        if kind == 1:
            n["matrix"] = struct.unpack_from("<16f", r.take(64))
        elif kind in (2, 3):
            r.u8()  # sombra
            n["visible"] = bool(r.u8())
            r.u8()  # transparente
            if kind == 3:
                for _ in range(r.count(4096)):
                    r.string()
                    r.take(64)
            nv = r.count(MAX_VERTS)
            total[0] += nv
            if total[0] > MAX_VERTS:
                raise KN5Error("Demasiados vértices: usa una variante LOD más ligera")
            stride = 32 + (44 if kind == 3 else 12)
            raw = r.take(nv * stride)
            pos, nor, uv = [], [], []
            for i in range(nv):
                x, y, z, nx, ny, nz, u, v = struct.unpack_from("<8f", raw, i * stride)
                pos.append((x, y, z))
                nor.append((nx, ny, nz))
                uv.append((u, v))
            ni = r.count(30_000_000)
            idx = struct.unpack_from(f"<{ni}H", r.take(ni * 2))
            if idx and max(idx) >= nv:
                raise KN5Error("Índices fuera de rango en " + n["name"])
            n.update(positions=pos, normals=nor, uvs=uv, indices=idx, material=r.u32())
            r.take(4)  # capa
            if kind == 2:
                r.take(24)  # lodIn, lodOut, esfera
                n["renderable"] = bool(r.u8())
            else:
                r.take(8)
                n["renderable"] = True
                n["skinned"] = True
        else:
            raise KN5Error(f"Tipo de nodo desconocido ({kind})")
        n["children"] = [node(depth + 1) for _ in range(children)]
        return n

    root = node(0)
    return {"version": version, "textures": textures, "materials": materials, "root": root}
