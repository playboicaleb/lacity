import re

FINISHES = {"cuero": (.62, 0), "satinado": (.39, .12), "aluminio": (.28, .87),
            "goma": (.8, 0), "lacado": (.22, .34)}


def srgb(channel):
    v = int(channel, 16) / 255
    return v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4


def patch(image, op, read, create):
    import numpy as np
    rect = op["rect"]
    if len(rect) != 4 or not all(type(v) in (int, float) and 0 <= v <= 1 for v in rect):
        raise ValueError("Selección UV inválida")
    data = read(image)
    h, w = data.shape[:2]
    x0, y0, x1, y1 = [int(v * (h if i % 2 else w) + .5) for i, v in enumerate(rect)]
    if x0 >= x1 or y0 >= y1:
        raise ValueError("Selección UV vacía")
    area = data[::-1][y0:y1, x0:x1]
    area[:] = [srgb(op["color"][i:i+2]) for i in (1, 3, 5)] + [1]
    if op["finish"] == "sello":
        y, x = np.ogrid[:y1-y0, :x1-x0]
        y = (y+.5)/(y1-y0)
        x = (x+.5)/(x1-x0) - (.8-y)*(.22/.6)
        for start in (.16, .47):
            area[(y>=.2)&(y<=.8)&(x>=start)&(x<=start+.15), :3] = srgb("ee")
    return create("LC_patch", data, image.colorspace_settings.name)


def apply(objects, ops, key, read, create):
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
        if op["finish"] in ("cubrir", "sello"):
            if not sock.links or sock.links[0].from_node.type != "TEX_IMAGE":
                raise ValueError("Mapa base no editable: " + path)
            node = sock.links[0].from_node
            node.image = patch(node.image, op, read, create)
            continue
        for link in list(sock.links):
            m.node_tree.links.remove(link)
        sock.default_value = [srgb(color[i:i+2]) for i in (1, 3, 5)] + [1]
        for tag in ("ac_detail", "ac_maps", "keep_pbr"):
            if tag in m:
                del m[tag]
        m["ac_rough"], m["ac_metal"] = FINISHES[op["finish"]]
