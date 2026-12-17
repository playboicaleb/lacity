import re

FINISHES = {"cuero": (.62, 0), "satinado": (.39, .12), "aluminio": (.28, .87),
            "goma": (.8, 0), "lacado": (.22, .34)}


def srgb(channel):
    v = int(channel, 16) / 255
    return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4


def apply(objects, ops, key):
    if not isinstance(ops, list) or len(ops) > 128:
        raise ValueError("Lista de acabados inválida")
    used = set()
    for op in ops:
        path, color = op["path"], op["color"]
        matches = [o for o in objects if key(o["ac_path"]) == path]
        if len(matches) != 1 or path in used or not re.fullmatch("#[0-9a-fA-F]{6}", color):
            raise ValueError("No se puede reproducir el acabado: " + path)
        used.add(path)
        o = matches[0]
        if len(o.data.materials) != 1 or o.data.materials[0].get("glass") or o.data.materials[0].get("paint"):
            raise ValueError("Material incompatible: " + path)
        if o.data.users > 1:
            o.data = o.data.copy()
        m = o.data.materials[0].copy()
        o.data.materials[0] = m
        b = m.node_tree.nodes.get("Principled BSDF") or next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        b.name = "Principled BSDF"
        sock = b.inputs["Base Color"]
        for link in list(sock.links):
            m.node_tree.links.remove(link)
        sock.default_value = [srgb(color[i:i+2]) for i in (1, 3, 5)] + [1]
        for tag in ("ac_detail", "ac_maps", "keep_pbr"):
            if tag in m:
                del m[tag]
        m["ac_rough"], m["ac_metal"] = FINISHES[op["finish"]]
