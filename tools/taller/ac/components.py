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


# ---------------------------------------------------------------- operaciones lacity-diseno-2
# Repite en Blender lo que serie/ops.js hace en el visor: material, tapar, ocultar, rejilla y luz.
PRESETS = {
    "pintura": (.28, .35, None), "pintura2": (.3, .3, None), "metal": (.32, .9, "#8a8d91"),
    "cromo": (.06, 1, "#e6e7e8"), "cromo_oscuro": (.12, 1, "#3a3c40"), "aluminio": (.28, .87, "#b8bcc2"),
    "carbono": (.3, .25, "#1b1c1e"), "cuero": (.62, 0, "#3b2a20"), "alcantara": (.92, 0, "#2b2b2d"),
    "plastico": (.7, 0, "#1c1d1f"), "plastico_brillo": (.18, 0, "#0e0f10"), "goma": (.85, 0, "#151515"),
    "satinado": (.39, .12, None), "lacado": (.22, .34, None),
}
PATTERNS = ("panal", "barras", "malla", "lamas", "diamante")


def pattern(p, n, size=512):
    """1 = hueco. Mismo cálculo que patternPixel en ops.js (filas desde arriba)."""
    import numpy as np
    j, i = np.mgrid[0:size, 0:size]
    x, y = (i / size) * n, (j / size) * n * .5
    if p == "barras":
        return (y % 1) < .62
    if p == "lamas":
        return (x % 1) < .7
    if p == "malla":
        return ((x % 1) > .18) & (((y * 2) % 1) > .18)
    if p == "diamante":
        a, b = np.abs(((x + y) % 1) - .5), np.abs(((x - y + 100) % 1) - .5)
        return (a > .08) & (b > .08)
    yy = y * 1.1547
    row = np.floor(yy)
    xx = x + (row % 2) * .5
    cx, cy = xx % 1 - .5, yy % 1 - .5
    return np.maximum(np.abs(cx) * 1.1547 + np.abs(cy) * .5, np.abs(cy)) < .42


def planar_uv(obj):
    """UV plana sobre los dos lados más largos de la pieza (u = el más largo), como planarUV en ops.js."""
    me = obj.data
    co = [v.co for v in me.vertices]
    mn = [min(c[k] for c in co) for k in range(3)]
    s = [max(c[k] for c in co) - mn[k] for k in range(3)]
    ax = sorted(range(3), key=lambda k: -s[k])
    while len(me.uv_layers) > 1:
        me.uv_layers.remove(me.uv_layers[-1])
    uv = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    d = s[ax[0]] or 1
    for loop in me.loops:
        c = me.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = ((c[ax[0]] - mn[ax[0]]) / d, (c[ax[1]] - mn[ax[1]]) / d)


def _fill(area):
    """Relleno de logo con los colores del borde (como fillRect en ops.js)."""
    import numpy as np
    h, w = area.shape[:2]
    L, R = area[:, :1, :3], area[:, -1:, :3]
    Tp, B = area[:1, :, :3], area[-1:, :, :3]
    fx = (np.arange(w) + .5)[None, :, None] / w
    fy = (np.arange(h) + .5)[:, None, None] / h
    area[:, :, :3] = ((L * (1 - fx) + R * fx) + (Tp * (1 - fy) + B * fy)) / 2


def _emblem(area, color):
    import numpy as np
    h, w = area.shape[:2]
    s = min(w, h)
    j, i = np.mgrid[0:h, 0:w]
    x, y = (i + .5 - w / 2) / s, (j + .5 - h / 2) / s
    r = np.hypot(x, y)
    mask = np.abs(r - .42) < .04
    for dx in (-.16, .08):
        # paralelogramo inclinado entre y = ±.24 (igual que emblem en ops.js)
        k = (.24 - y) / .48
        left = dx - .06 + k * .16
        mask |= (np.abs(y) <= .24) & (x >= left) & (x <= left + .1)
    area[mask, :3] = [srgb(color[a:a + 2]) for a in (1, 3, 5)]


def _bsdf(m):
    b = m.node_tree.nodes.get("Principled BSDF") or next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.name = "Principled BSDF"
    return b


def _own(o):
    if o.data.users > 1:
        o.data = o.data.copy()
    m = o.data.materials[0].copy()
    o.data.materials[0] = m
    return m


def _plain(m, b, color, rough, metal):
    sock = b.inputs["Base Color"]
    for link in list(sock.links):
        m.node_tree.links.remove(link)
    sock.default_value = [srgb(color[i:i + 2]) for i in (1, 3, 5)] + [1]
    for tag in ("ac_detail", "ac_maps", "keep_pbr"):
        if tag in m:
            del m[tag]
    m["ac_rough"], m["ac_metal"] = rough, metal


def _image_tex(m, b, data, create, name):
    img = create(name, data, "sRGB")
    n = m.node_tree.nodes.new("ShaderNodeTexImage")
    n.image = img
    for link in list(b.inputs["Base Color"].links):
        m.node_tree.links.remove(link)
    m.node_tree.links.new(n.outputs["Color"], b.inputs["Base Color"])
    for tag in ("ac_detail", "ac_maps", "keep_pbr"):
        if tag in m:
            del m[tag]


def apply_ops(objects, ops, key, read, create, paint="#888888"):
    """Operaciones ya validadas por el visor (ops.js). Devuelve los objetos a borrar (ocultar)."""
    import numpy as np
    if not isinstance(ops, list) or len(ops) > 400:
        raise ValueError("Lista de operaciones inválida")
    drop = []
    for op in ops:
        act, path = op.get("accion"), op.get("path")
        matches = [o for o in objects if key(o["ac_path"]) == path]
        if len(matches) != 1:
            raise ValueError("No se puede reproducir la operación sobre: " + str(path))
        o = matches[0]
        color = op.get("color")
        if color is not None and not re.fullmatch("#[0-9a-fA-F]{6}", color):
            raise ValueError("Color inválido: " + path)
        if act == "ocultar":
            drop.append(o)
            continue
        if len(o.data.materials) != 1:
            raise ValueError("Material incompatible: " + path)
        m = _own(o)
        b = _bsdf(m)
        if act == "material":
            rough, metal, default = PRESETS[op["preset"]]
            if op["preset"].startswith("pintura"):
                m["paint"] = True
                _plain(m, b, color or paint, rough, metal)
            else:
                if "paint" in m:
                    del m["paint"]
                _plain(m, b, color or default or "#808080", rough, metal)
                if op["preset"] == "carbono":
                    planar_uv(o)
                    hole = pattern("diamante", 40)[::-1]
                    base = np.array([srgb(h) for h in ("2a", "2b", "2e")] + [1], np.float32)
                    data = np.where(hole[..., None], np.array([srgb("0a")] * 3 + [1], np.float32), base)
                    _image_tex(m, b, data.astype(np.float32), create, "LC_carbono")
        elif act == "tapar":
            sock = b.inputs["Base Color"]
            if not sock.links or sock.links[0].from_node.type != "TEX_IMAGE":
                raise ValueError("Mapa base no editable: " + path)
            node = sock.links[0].from_node
            data = read(node.image)
            h, w = data.shape[:2]
            x0, y0, x1, y1 = [int(v * (h if i % 2 else w) + .5) for i, v in enumerate(op["rect"])]
            if x0 >= x1 or y0 >= y1:
                raise ValueError("Selección UV vacía")
            flip = data[::-1]
            ring = flip[max(0, y0 - 2):y1 + 2, max(0, x0 - 2):x1 + 2]
            _fill(ring)
            area = flip[y0:y1, x0:x1]
            if op.get("modo") == "emblema":
                _emblem(area, color or "#e8e8e8")
            elif color:
                area[:, :, :3] = area[:, :, :3] * .15 + np.array([srgb(color[i:i + 2]) for i in (1, 3, 5)]) * .85
            node.image = create("LC_tapar", data, node.image.colorspace_settings.name)
        elif act == "rejilla":
            planar_uv(o)
            hole = pattern(op["patron"], op["celdas"])[::-1]
            col = np.array([srgb((color or "#202224")[i:i + 2]) for i in (1, 3, 5)] + [1], np.float32)
            dark = np.array([srgb("0a"), srgb("0a"), srgb("0b"), 1], np.float32)
            _image_tex(m, b, np.where(hole[..., None], dark, col).astype(np.float32), create, "LC_rejilla")
            m["ac_rough"], m["ac_metal"] = .45, .6
            for link in list(b.inputs["Normal"].links):
                m.node_tree.links.remove(link)
        elif act == "luz":
            m["light"] = (color or "#fff4e0").lower()
            _plain(m, b, m["light"], .2, 0)
        else:
            raise ValueError("Acción desconocida: " + str(act))
    return drop
