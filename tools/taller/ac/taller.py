"""Taller en la nube: adapta un coche (KN5 de Assetto Corsa, GLB o ZIP) al formato de LaCity.

Uso (Blender como módulo de Python, sin pantalla: pip install bpy):
    python taller.py ENTRADA --perfil LC02 --salida out/coche [--tris 80000] [--marca Lamborghini]

Pasos: leer → orientar por las cuatro ruedas → asignar piezas (ruedas, volante, cabina,
puertas, parachoques...) → quitar marcas (logos, matrículas) → materiales PBR para Roblox
(color, normal, rugosidad/metal) → reducir triángulos al presupuesto → partir mallas a los
límites de Roblox → exportar GLB detallado (A) y ligero (B) → capturas → informe.

El GLB sigue el contrato de src/server/Services/WorkshopBody.luau (piezas Rol_N, FL_1... como
pivote de una malla y un material, Interior_1 y Roof_1 obligatorias).
"""

import argparse
import hashlib
import base64
import json
import math
import os
import re
import shutil
import sys
import tempfile
import zipfile
import zlib

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kn5  # noqa: E402

MESH_LIMIT = 20000  # límite de Roblox por MeshPart
PIVOT_LIMIT = 10000  # contrato de WorkshopBody para ruedas y volante
TEX_MAX = 1024  # Roblox no usa más
REQUIRED = ["FL", "FR", "RL", "RR", "Steering", "Interior", "Roof"]
# palabras que suelen ser marcas, logos o matrículas: la pieza se quita y se apunta en el informe
BRAND_WORDS = ["logo", "loh", "lgo", "badge", "emblem", "insignia", "crest", "monogram", "plate", "license", "licence", "targa", "decal", "sticker", "brand"]
# piezas que nunca se exportan (colisión, sombras, LOD, ruedas borrosas, daños, piloto)
OFF = re.compile(
    r"COLLIDER|SHADOW|/LOD_?[B-D]|_LOD_?[B-D]|BLUR|DAMAGE|DRIVER|COCKPIT_LR|STEER_LR|MOTION|PROXY", re.I
)

log_lines: list[str] = []
RECIPE: dict = {}  # receta del adaptador web: ruta de nodo → función (Off = quitar), pintura


def path_key(path: str) -> str:
    return " / ".join(p.strip() for p in path.split("/") if p.strip())


def paint_material(name, shader=""):
    key = name.strip().lower()
    return (any(key == item.lower() for item in PAINT_MATS)
            or bool(re.search(r"car[ _.-]*paint|body[ _.-]*paint|^(?:paint|extbody|body|bodywork|carrozzeria|car[ _.-]*body)(?:[ _.-]*\d+)?$", key)) or "carpaint" in shader.lower())


def load_recipe(text: str) -> dict:
    """RECETA-TALLER:<base64 de JSON comprimido con deflate> (la copia el adaptador web)."""
    text = text.strip()
    if text.startswith("RECETA-TALLER:"):
        data = zlib.decompress(base64.b64decode(text.split(":", 1)[1]), -15)
        text = data.decode("utf-8")
    r = json.loads(text)
    r["parts"] = {path_key(k): v for k, v in r.get("parts", {}).items()}
    return r
CONTRACT_MODE = False


def log(msg: str):
    print(msg, flush=True)
    log_lines.append(msg)


# ---------------------------------------------------------------- lectura


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


SKIN: dict[str, bytes] = {}  # texturas del skin elegido (skins/<nombre>/), sustituyen a las del KN5
PAINT_MATS: set[str] = set()  # materiales de pintura (extension/ext_config.ini: CarPaintMaterial)


def pick_from_zip(path: str, work: str, skin: str | None = None) -> tuple[str, dict]:
    """Extrae un ZIP de coche de AC y elige el KN5 principal (el más grande que no sea LOD)."""
    info = {}
    with zipfile.ZipFile(path) as z:
        if sum(item.file_size for item in z.infolist()) > 8 << 30:
            raise SystemExit("ZIP de más de 8 GB descomprimido")
        names = [n for n in z.namelist() if not n.startswith("__MACOSX/")]
        skins = sorted({m.group(1) for n in names if (m := re.search(r"/skins/([^/]+)/[^/]+$", "/" + n))})
        if skins:
            chosen = skin if skin in skins else skins[0]
            for n in names:
                if re.search(r"/skins/" + re.escape(chosen) + r"/[^/]+\.(dds|png|jpg)$", "/" + n, re.I):
                    SKIN[os.path.basename(n).lower()] = z.read(n)
            log(f"Skin: {chosen} ({len(SKIN)} texturas; hay {len(skins)})")
        for n in names:
            if n.lower().endswith("extension/ext_config.ini"):
                for m in re.finditer(r"^\s*CarPaintMaterial\s*=\s*(.+)$", z.read(n).decode("utf-8", "replace"), re.M | re.I):
                    PAINT_MATS.update(x.strip() for x in m.group(1).split(";")[0].split(",") if x.strip())
        for n in names:
            if n.lower().endswith("ui/ui_car.json"):
                try:
                    info = json.loads(z.read(n).decode("utf-8", "replace"), strict=False)
                except ValueError:
                    pass
        models = [n for n in names if re.search(r"\.(kn5|glb)$", n, re.I)]
        if not models:
            raise SystemExit("El ZIP no trae KN5 ni GLB (si es RAR o 7z, hay que pasarlo a ZIP)")
        main = [n for n in models if not re.search(r"lod_?[b-d]|collider|driver", n, re.I)] or models
        main.sort(key=lambda n: z.getinfo(n).file_size, reverse=True)
        if RECIPE.get("modelSHA256"):
            main = [n for n in models if os.path.basename(n) == RECIPE["source"]]
            if len(main) != 1 or (skin and skin not in skins):
                raise SystemExit("Variante o skin ausente o ambigua. Revisa el ZIP aprobado.")
        if z.getinfo(main[0]).file_size > 384 << 20:
            raise SystemExit("Modelo de más de 384 MB")
        out = os.path.join(work, os.path.basename(main[0]))
        with z.open(main[0]) as source, open(out, "wb") as f:
            while chunk := source.read(1 << 20):
                f.write(chunk)
        log(f"ZIP: {len(models)} modelos; elegido {main[0]}")
    return out, info


def save_texture(name: str, data: bytes, folder: str):
    ext = ".dds"
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        ext = ".png"
    elif data[:3] == b"\xff\xd8\xff":
        ext = ".jpg"
    path = os.path.join(folder, re.sub(r"[^\w.-]", "_", os.path.splitext(name)[0]) + ext)
    with open(path, "wb") as f:
        f.write(data)
    try:
        img = bpy.data.images.load(path)
        img.name = name
        _ = img.size[0]
        if img.size[0] == 0:
            raise RuntimeError("vacía")
        img.pack()
        return img
    except Exception as e:  # BC7 u otros formatos que Blender no lee
        log(f"  textura no legible: {name} ({e})")
        return None


def ac_material(mat: dict, images: dict) -> bpy.types.Material:
    """Material de AC (ksPerPixel*) → Principled BSDF. txMaps: R especular, G brillo, B reflejo."""
    m = bpy.data.materials.new(mat["name"])
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    props, tex = mat["props"], mat["textures"]
    shader = mat["shader"].lower()
    name = (mat["name"] + " " + shader).lower()
    spec_exp = props.get("ksSpecularEXP", 30.0)
    rough = max(0.05, min(1.0, 1.0 - math.log2(max(spec_exp, 1.0)) / 9.0))
    fresnel = props.get("fresnelMaxLevel", 0.0)
    metal = 0.0
    if re.search(r"chrome|metal|rim|alu|steel", name):
        metal = 0.85
    elif "paint" in name or "carpaint" in name or fresnel >= 0.3:
        metal = 0.35
        rough = min(rough, 0.25)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    kd = props.get("ksDiffuse", 1.0)
    bsdf.inputs["Base Color"].default_value = (min(kd, 1.0),) * 3 + (1.0,)
    m["ac_rough"] = rough
    m["ac_metal"] = metal
    m["cut"] = bool(mat["blend"] or mat["alpha_test"])
    diffuse = images.get(tex.get("txDiffuse"))
    if diffuse:
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = diffuse
        nt.links.new(n.outputs["Color"], bsdf.inputs["Base Color"])
        if mat["blend"] or mat["alpha_test"]:
            nt.links.new(n.outputs["Alpha"], bsdf.inputs["Alpha"])
    normal = images.get(tex.get("txNormal"))
    if normal and "nm" in shader or normal and "normal" in shader:
        normal.colorspace_settings.name = "Non-Color"
        n = nt.nodes.new("ShaderNodeTexImage")
        n.image = normal
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(n.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    maps = images.get(tex.get("txMaps"))
    if maps:
        m["ac_maps"] = maps.name
    # ksPerPixelMultiMap: txDiffuse es la oclusión en gris y txDetail el color (cuero, plástico,
    # pintura). Sin multiplicarlos, todo sale blanco en Roblox.
    detail = images.get(tex.get("txDetail"))
    if detail and "multimap" in shader and tex.get("txDetail") != tex.get("txDiffuse"):
        m["ac_detail"] = detail.name
    if paint_material(mat["name"], shader):
        m["paint"] = True
    if re.search(r"glass|window|windscreen|windshield", name) or mat["blend"] == 1:
        m["glass"] = True
    return m


MATERIALS: list = []


def load_kn5(path: str):
    data = kn5.read(open(path, "rb").read())
    # metadatos de shaders originales: el catálogo los guarda para rehacer materiales sin reconstruir
    MATERIALS[:] = [
        {k: m[k] for k in ("name", "shader", "blend", "alpha_test", "props", "textures")} for m in data["materials"]
    ]
    log(f"KN5 v{data['version']}: {len(data['textures'])} texturas, {len(data['materials'])} materiales")
    folder = tempfile.mkdtemp(prefix="kn5tex_")
    images = {}
    for name, raw in data["textures"].items():
        img = save_texture(name, SKIN.get(name.lower(), raw), folder)
        if img:
            images[name] = img
    mats = [ac_material(m, images) for m in data["materials"]]
    # AC: Y arriba, metros. Blender: Z arriba. Rotar +90º en X
    to_blender = Matrix.Rotation(math.radians(90), 4, "X")
    root = bpy.data.objects.new("KN5", None)
    bpy.context.scene.collection.objects.link(root)
    root.matrix_world = to_blender
    skipped = 0

    def build(n: dict, parent, path: str):
        nonlocal skipped
        full = path + "/" + n["name"]
        if n["kind"] == 1:
            ob = bpy.data.objects.new(n["name"], None)
            a = n["matrix"]
            ob.matrix_parent_inverse = Matrix.Identity(4)
            ob.matrix_basis = Matrix([a[0:4], a[4:8], a[8:12], a[12:16]]).transposed()
        else:
            if n.get("skinned") or not n["active"] or not n["visible"] or not n["renderable"]:
                skipped += 1
                ob = bpy.data.objects.new(n["name"], None)
            else:
                me = bpy.data.meshes.new(n["name"])
                idx = np.array(n["indices"], dtype=np.int64).reshape(-1, 3)
                # el sentido de las caras depende del exportador: se elige el que coincide
                # con las normales del propio KN5 (si no, la pieza sale negra por dentro)
                P = np.array(n["positions"], dtype=np.float64)
                N = np.array(n["normals"], dtype=np.float64)
                face_n = np.cross(P[idx[:, 1]] - P[idx[:, 0]], P[idx[:, 2]] - P[idx[:, 0]])
                if (face_n * (N[idx[:, 0]] + N[idx[:, 1]] + N[idx[:, 2]])).sum() < 0:
                    idx = idx[:, ::-1]
                # triángulos degenerados o fuera de rango: Blender se cae al poner normales
                ok = (idx[:, 0] != idx[:, 1]) & (idx[:, 1] != idx[:, 2]) & (idx[:, 0] != idx[:, 2])
                ok &= (idx < len(P)).all(axis=1)
                idx = idx[ok]
                faces = [tuple(f) for f in idx.tolist()]
                me.from_pydata(n["positions"], [], faces)
                uv = me.uv_layers.new(name="UVMap")
                loops = np.array([l.vertex_index for l in me.loops], dtype=np.int64)
                uvs = np.array(n["uvs"], dtype=np.float32)
                flat = np.empty((len(loops), 2), dtype=np.float32)
                flat[:, 0] = uvs[loops, 0]
                flat[:, 1] = 1.0 - uvs[loops, 1]
                uv.data.foreach_set("uv", flat.ravel())
                if n["material"] < len(mats):
                    me.materials.append(mats[n["material"]])
                me.validate()
                if len(me.vertices) == len(N) and len(me.polygons):
                    me.normals_split_custom_set_from_vertices([Vector(v) for v in n["normals"]])
                ob = bpy.data.objects.new(n["name"], me)
            ob["ac_path"] = full
        bpy.context.scene.collection.objects.link(ob)
        ob.parent = parent
        ob["ac_path"] = full
        for c in n["children"]:
            build(c, ob, full)

    build(data["root"], root, "")
    bpy.context.view_layer.update()  # sin esto matrix_world sigue en identidad
    log(f"Nodos ocultos, inactivos o con esqueleto ignorados: {skipped}")


def load_glb(path: str):
    bpy.ops.import_scene.gltf(filepath=path)
    for ob in bpy.data.objects:
        p, parts = ob, []
        while p:
            parts.insert(0, p.name)
            p = p.parent
        ob["ac_path"] = "/" + "/".join(parts)
        # Three incluye el nodo raíz de la escena. Blender puede omitirlo.
        if RECIPE.get("reviewedParts") and ob.type == "MESH":
            key = path_key(ob["ac_path"])
            matches = [k for k in RECIPE["parts"] if k == key or k.partition(" / ")[2] == key]
            if len(matches) == 1:
                ob["ac_path"] = matches[0]
    for m in bpy.data.materials:
        if m.use_nodes and "Principled BSDF" in m.node_tree.nodes:
            b = m.node_tree.nodes["Principled BSDF"]
            m["ac_rough"] = b.inputs["Roughness"].default_value
            m["ac_metal"] = b.inputs["Metallic"].default_value
            if any(b.inputs[k].is_linked for k in ("Roughness", "Metallic")):
                m["keep_pbr"] = True
            t = b.inputs.get("Transmission Weight")
            if (t and t.default_value > 0.3) or re.search(r"glass|window", m.name, re.I):
                m["glass"] = True
            elif paint_material(m.name):
                m["paint"] = True
    for ob in bpy.data.objects:
        tag = re.fullmatch(r"[A-Za-z]+_\d+([pg])(?:\.\d+)?", ob.name)
        if ob.type == "MESH" and tag:
            kind = "paint" if tag.group(1) == "p" else "glass"
            for material in ob.data.materials:
                if material:
                    material[kind] = True


# ---------------------------------------------------------------- piezas

SIDE = {"L": "L", "R": "R"}
CORNER = {"LF": "FL", "FL": "FL", "RF": "FR", "FR": "FR", "LR": "RL", "RL": "RL", "RR": "RR"}


def corner_of(text: str):
    m = re.search(r"(?:WHEEL|RIM|TYRE|TIRE|DISC|HUB)[_ .-]*(LF|RF|LR|RL|FL|FR|RR)\b", text)
    if m:
        return CORNER[m.group(1)]
    m = re.search(r"WHEEL[_ .-]*(FRONT|REAR)[_ .-]*(L|R)(?![A-Z])", text)
    if m:
        return ("F" if m.group(1) == "FRONT" else "R") + m.group(2)
    return None


CONTRACT = re.compile(r"^([A-Za-z]+)_\d+[pg]?(?:\.\d+)?$")


def contract_role(ob):
    """GLB que ya sigue el contrato de WorkshopBody (p. ej. los LC01/LC02 de Codex): Rol_N."""
    m = CONTRACT.match(ob.name)
    return m.group(1) if m else None


def guess_role(ob, mat_name: str) -> str:
    chosen = RECIPE.get("parts", {}).get(path_key(ob.get("ac_path", "")))
    if chosen and RECIPE.get("reviewedParts"):
        return chosen
    if CONTRACT_MODE and contract_role(ob):
        return contract_role(ob)
    if chosen:
        return chosen
    t = ob["ac_path"].upper().replace(" ", "_")
    leaf = ob.name.upper().replace(" ", "_")
    if OFF.search(t.replace("/", " /")):  # cualquier nodo de la ruta (COCKPIT_LR/..., DAMAGE_...)
        return "Off"
    w = corner_of(t)
    if w and not re.search(r"CALIPER|BRAKE_?PAD|BRAKEPAD|SUSP|ARM", leaf):
        return w
    if re.search(r"STEER(ING)?(_?HR|_?WHEEL|CYLINDER|EMBLEM|HANDLE|$)", t) and not re.search(r"DASH|COLUMN|BASE", leaf):
        return "Steering"
    if re.search(r"MIRROR", t):
        return "MirrorL" if re.search(r"(MIRROR_?L\b|DOOR_?L|DOORL|_L_|LEFT)", t) else "MirrorR"
    if re.search(r"WINDSCREEN|WINDSHIELD|GLASS_?FRONT|FRONT_?GLASS", t) and not re.search(r"GASKET|WIPER|INT_", leaf):
        return "Roof"
    if re.search(r"DOOR", t):
        side = "L" if re.search(r"DOOR_?L(\b|_|[A-Z])|LEFT", t) else "R"
        return "DoorF" + side
    if re.search(r"COCKPIT|INTERIOR|DASH|SEAT|PEDAL|GAUGE|SHIFT|GEAR_?STICK|CABIN", t):
        return "Interior"
    if re.search(r"BONNET|HOOD", leaf):
        return "Hood"
    if re.search(r"TRUNK|BOOT|DECKLID|HATCH", leaf):
        return "Deck"
    if re.search(r"BUMPER_?(FRONT|F\b)|FRONT_?BUMPER|SPLITTER", t):
        return "BumperFront"
    if re.search(r"BUMPER_?(REAR|R\b)|REAR_?BUMPER|DIFFUSER", t):
        return "BumperRear"
    if re.search(r"SPOILER|WING", t):
        return "Wing"
    if re.search(r"HEADLIGHT|HEAD_?LIGHT|LIGHT_?FRONT|HEADLAMP", t):
        return "LampF"
    if re.search(r"TAIL_?LIGHT|BRAKE_?LIGHT|LIGHT_?REAR|TAILLAMP|SIGNAL|INDICATOR", t):
        return "LampR"
    if re.search(r"ENGINE|MOTOR", leaf):
        return "Engine"
    if re.search(r"GLASS|WINDOW", t + " " + mat_name.upper()):
        return "Glass"
    return "Body"


LIGHT_MAT = re.compile(
    r"(head|tail|brake|fog|signal|indicator|blink|drl|mid|ext)[ _.-]*(l(i)?g?h?t|lamp|led)|lights?\b|lamp|\bled\b|tailghts|tailights|^light",
    re.I,
)
NOT_LIGHT = re.compile(r"pipe|disk|disc|inside|interior|warning|dash|cluster|gauge|int_", re.I)


def convex_hull(points):
    pts = sorted(set((round(x, 5), round(y, 5)) for x, y in points))
    if len(pts) < 3:
        return pts

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


def clear_badges(pieces):
    """Quita las insignias (marcadas en debrand). Si detrás no hay carrocería, tapa el hueco con una
    placa plana del color de la carrocería, a ras del fondo de la insignia (pieza «Logo»)."""
    from mathutils.bvhtree import BVHTree

    badges = [p for p in pieces if p.get("badge")]
    if not badges:
        return pieces
    keep = [p for p in pieces if not p.get("badge")]
    rings = [sum((p.matrix_world @ Vector(c) for c in p.bound_box), Vector()) / 8 for p in pieces if p["role"] == "Steering"]
    rest = [p for p in pieces if not p.get("badge") and p["role"] not in ("FL", "FR", "RL", "RR")]
    verts, polys, owner = [], [], []
    for o in rest:
        base = len(verts)
        verts += [o.matrix_world @ v.co for v in o.data.vertices]
        polys += [[base + i for i in poly.vertices] for poly in o.data.polygons]
        owner += [o.get("mat", "")] * len(o.data.polygons)
    tree = BVHTree.FromPolygons(verts, polys) if polys else None

    def mat_at(origin, direction, dist):
        hit = tree.ray_cast(origin, direction, dist) if tree else (None,)
        return owner[hit[2]] if hit[0] is not None else None
    paints = [m for m in bpy.data.materials if m.get("paint")]
    body = next((m for m in paints if m.get("lc_color")), paints[0] if paints else None)
    plain = None
    plates = []
    for o in badges:
        mw = o.matrix_world
        normal, area = Vector(), 0.0
        for poly in o.data.polygons:
            n = (mw.to_3x3() @ poly.normal) * poly.area
            normal += n
            area += poly.area
        pts = [mw @ v.co for v in o.data.vertices]
        centre = sum(pts, Vector()) / max(1, len(pts))
        if normal.length < 1e-6:
            # sin dirección clara: hacia fuera del coche
            normal = Vector((centre.x, centre.y, 0))
        n = normal.normalized()
        depth = [(q - centre).dot(n) for q in pts]
        back = centre + n * min(depth)
        # ¿hay superficie justo detrás del fondo de la insignia? (tres rayos: centro y dos lados)
        # placa recta: un lado horizontal (no un rombo girado)
        up = Vector((0, 0, 1)) if abs(n.z) < 0.9 else Vector((1, 0, 0))
        u = n.cross(up).normalized()
        v = n.cross(u)
        half = max(abs((q - centre).dot(u)) for q in pts), max(abs((q - centre).dot(v)) for q in pts)
        # ¿qué hay debajo y alrededor? Si debajo queda un hueco o una base con la forma del escudo
        # de otro material que lo que la rodea (base negra en un capó pintado), se tapa; si debajo
        # está lo mismo que alrededor, basta con quitarla
        under = [mat_at(back + off + n * 0.01, -n, 0.03) for off in (Vector(), u * half[0] * 0.5, -v * half[1] * 0.5, v * half[1] * 0.5)]
        around = [mat_at(back + d * 1.4 + n * 0.05, -n, 0.12) for d in (u * half[0], -u * half[0], v * half[1], -v * half[1])]
        around = [m for m in around if m]
        main = max(set(around), key=around.count) if around else None
        covered = sum(1 for m in under if m is not None and (main is None or m == main))
        name = o.name
        bpy.data.objects.remove(o)
        # dentro de la cabina (cuadro, volante) basta con quitarla: una placa ahí se ve pegada
        inside = any((centre - r).length < 0.6 for r in rings)
        if covered >= 3 or inside:
            log(f"  - insignia quitada (hay carrocería detrás): {name}")
            continue
        if plain is None:
            plain = bpy.data.materials.get("LC_logo_liso")
            if plain is None and body:
                # copia de la pintura SIN texturas: muchas pinturas llevan el logo dentro de su atlas
                plain = body.copy()
                plain.name = "LC_logo_liso"
                for node in plain.node_tree.nodes:
                    if node.type == "BSDF_PRINCIPLED":
                        for link in list(node.inputs["Base Color"].links):
                            plain.node_tree.links.remove(link)
                        node.inputs["Base Color"].default_value = (1, 1, 1, 1)  # blanca: el juego la tiñe
                for tag in ("ac_detail", "ac_maps"):
                    if tag in plain:
                        del plain[tag]
        me = bpy.data.meshes.new("LogoPlaca")
        # tapa plana con el contorno de la insignia (envolvente convexa), a ras de su fondo
        flat = [((q - centre).dot(u), (q - centre).dot(v)) for q in pts]
        hull = convex_hull(flat)
        if len(hull) < 3:
            continue
        c = back + n * 0.002
        me.from_pydata([c + u * x + v * y for x, y in hull], [], [list(range(len(hull)))])
        if me.polygons[0].normal.dot(n) < 0:
            me.flip_normals()
        if plain:
            me.materials.append(plain)
        plate = bpy.data.objects.new("LogoPlaca", me)
        bpy.context.scene.collection.objects.link(plate)
        plate["role"], plate["mat"] = "Logo", plain.name if plain else ""
        plates.append(plate)
        log(f"  - insignia quitada y hueco tapado con placa lisa: {name}")
    return keep + plates


def mark_lights(pieces, wheelbase: float) -> list[dict]:
    """Faros y pilotos como piezas propias (LampF_N delante, LampR_N detrás), para poder encenderlos
    en el juego más adelante. Se reconocen por el nombre de su material o por ser luz del diseño."""
    out = []
    for p in pieces:
        if p["role"] in ("FL", "FR", "RL", "RR", "Steering", "Interior", "Engine", "Off"):
            continue
        mat = bpy.data.materials.get(p.get("mat", ""))
        name = p.get("mat", "")
        lit = (mat is not None and mat.get("light")) or (LIGHT_MAT.search(name) and not NOT_LIGHT.search(name))
        if not lit and p["role"] not in ("LampF", "LampR"):
            continue
        pts = [p.matrix_world @ Vector(c) for c in p.bound_box]
        c = sum(pts, Vector()) / 8
        p["role"] = "LampF" if c.y < 0 else "LampR"
        out.append({"rol": p["role"], "material": name, "pos_m": [round(v, 3) for v in c],
                    "tam_m": round(max((q - c).length for q in pts) * 2, 3)})
    if out:
        log(f"Luces: {sum(1 for x in out if x['rol'] == 'LampF')} piezas delante, {sum(1 for x in out if x['rol'] == 'LampR')} detrás")
    return out


def logo_spot(o, kind: str):
    """Centro y tamaño (mundo) de una insignia, antes de orientar el coche."""
    pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
    centre = sum(pts, Vector()) / 8
    return centre, max((p - centre).length for p in pts) * 2, kind


def car_frame(objs):
    """Matriz que deja el coche con el centro entre ejes en el origen, frente hacia -Y,
    izquierda hacia +X y techo hacia +Z (en Roblox: frente -Z, izquierda -X). Corrige espejos."""
    centers = {}
    for k in ["FL", "FR", "RL", "RR"]:
        pts = [o.matrix_world @ (0.125 * sum((Vector(c) for c in o.bound_box), Vector())) for o in objs if o["role"] == k]
        if not pts:
            raise SystemExit(f"No encuentro la rueda {k}: renombra las piezas (WHEEL_LF, WHEEL_RF...) o usa el adaptador web")
        big = max((o for o in objs if o["role"] == k), key=lambda o: max(o.dimensions))
        centers[k] = big.matrix_world @ (0.125 * sum((Vector(c) for c in big.bound_box), Vector()))
    front = (centers["FL"] + centers["FR"]) / 2
    rear = (centers["RL"] + centers["RR"]) / 2
    fwd = (front - rear).normalized()
    right = (centers["FR"] - centers["FL"] + centers["RR"] - centers["RL"]).normalized()
    right = (right - fwd * right.dot(fwd)).normalized()
    up = right.cross(fwd)
    # el techo tiene que quedar arriba: si no, el modelo viene en espejo
    body_pts = [o.matrix_world.translation for o in objs if o["role"] not in ("FL", "FR", "RL", "RR")]
    mid = (front + rear) / 2
    mirrored = False
    tops = [o.matrix_world @ Vector(c) for o in objs if o["role"] == "Body" for c in o.bound_box]
    if tops:
        top = max(tops, key=lambda p: (p - mid).dot(up))
        bottom = min(tops, key=lambda p: (p - mid).dot(up))
        if (top - mid).dot(up) < -(bottom - mid).dot(up):
            mirrored = True
            up = -up
    del body_pts
    # filas: frente → -Y, techo → +Z y, mirando al frente, la izquierda queda en +X
    # (rotación propia; si el modelo venía en espejo, up está invertido y esto lo refleja bien)
    rot = Matrix((-right, -fwd, up)).to_4x4()
    # si venía en espejo, rot ya es una reflexión (determinante -1) que lo deja bien
    m = rot @ Matrix.Translation(-mid)
    wheelbase = (front - rear).length
    track = (centers["FR"] - centers["FL"]).length
    return m, mirrored, wheelbase, track, centers


def debrand_words(brand: str | None, info: dict) -> list[str]:
    words = list(BRAND_WORDS)
    for w in [brand, info.get("brand"), info.get("name")]:
        if w:
            words += [x.lower() for x in re.findall(r"[A-Za-z]{4,}", w)]
    return sorted(set(words))


# ---------------------------------------------------------------- materiales para Roblox


def _img_array(img) -> np.ndarray:
    w, h = img.size
    a = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(h, w, 4)


def new_image(name: str, arr: np.ndarray, colorspace="Non-Color"):
    h, w = arr.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.colorspace_settings.name = colorspace
    img.pixels.foreach_set(arr.astype(np.float32).ravel())
    img.pack()
    return img


def glass(m):
    """Cristal: tinte oscuro y alfa fijo, igual en Blender, en el GLB y en Roblox."""
    b = m.node_tree.nodes["Principled BSDF"]
    for sock in ("Alpha", "Base Color"):
        for link in list(b.inputs[sock].links):
            m.node_tree.links.remove(link)
    b.inputs["Base Color"].default_value = (0.05, 0.06, 0.07, 1)
    b.inputs["Alpha"].default_value = 0.35
    m["ac_rough"], m["ac_metal"] = 0.05, 0.0


def opaque_color(m, b):
    """En AC el alfa de txDiffuse suele ser una máscara de brillo, no transparencia. Roblox lo
    usaría como mezcla (AlphaMode Overlay) con el color de la pieza y la pintura saldría blanca:
    se exporta una copia con alfa = 1."""
    link = b.inputs["Base Color"].links
    if not link or link[0].from_node.type != "TEX_IMAGE" or not link[0].from_node.image:
        return
    node = link[0].from_node
    img = node.image
    if img.name.endswith("_opaco"):
        return
    done = bpy.data.images.get(img.name + "_opaco")
    if not done:
        a = _img_array(img)
        if a.size == 0 or a[:, :, 3].min() >= 0.999:
            return
        a[:, :, 3] = 1.0
        done = new_image(img.name + "_opaco", a, img.colorspace_settings.name)
    node.image = done
    for l in list(b.inputs["Alpha"].links):
        m.node_tree.links.remove(l)


def tint_detail(m, b):
    """Multiplica la oclusión por el color medio de txDetail. En la pintura no: se deja la
    oclusión neutra y el juego la tiñe (SurfaceAppearance.Color), así se puede cambiar el color."""
    if m.get("paint") or not m.get("ac_detail"):
        return
    link = b.inputs["Base Color"].links
    det = bpy.data.images.get(m["ac_detail"])
    if not link or link[0].from_node.type != "TEX_IMAGE" or not link[0].from_node.image or not det:
        return
    d = _img_array(det)
    if d.size == 0:
        return
    color = d[:, :, :3].reshape(-1, 3).mean(0)
    node = link[0].from_node
    key = f"{node.image.name}_x{''.join(f'{round(c * 255):02x}' for c in color)}"
    done = bpy.data.images.get(key)
    if not done:
        a = _img_array(node.image)
        while a.shape[0] > 512 and a.shape[1] > 512:  # copias teñidas a 512: el GLB no pasa de 20 MB
            a = a[::2, ::2]
        a = a.copy()
        a[:, :, :3] *= color
        a[:, :, 3] = 1.0
        done = new_image(key, a, node.image.colorspace_settings.name)
    node.image = done


def roblox_material(m):
    """Deja cada material con textura de color, normal y rugosidad/metal (lo que Roblox convierte
    en SurfaceAppearance). Sin textura de color, la pieza conserva su color (pintura cambiable)."""
    if not m.use_nodes or "Principled BSDF" not in m.node_tree.nodes:
        return
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    if m.get("keep_pbr") and not m.get("glass"):
        return
    for sock in ("Roughness", "Metallic"):
        for link in list(b.inputs[sock].links):
            nt.links.remove(link)
    if m.get("glass"):
        glass(m)
    elif not m.get("cut"):
        opaque_color(m, b)
        tint_detail(m, b)
    rough = float(m.get("ac_rough", b.inputs["Roughness"].default_value))
    metal = float(m.get("ac_metal", b.inputs["Metallic"].default_value))
    maps = bpy.data.images.get(m.get("ac_maps", ""))
    if maps:
        a = _img_array(maps)
        gloss = a[:, :, 1]
        r = np.clip(1.0 - gloss * (1.0 - rough), 0.04, 1.0)
        mm = np.clip(a[:, :, 2] * metal * 1.2, 0, 1)
    else:
        r = np.full((4, 4), rough, np.float32)
        mm = np.full((4, 4), metal, np.float32)
    arr = np.stack([np.ones_like(r), r, mm, np.ones_like(r)], axis=-1)
    img = new_image(m.name + "_rm", arr)
    n = nt.nodes.new("ShaderNodeTexImage")
    n.image = img
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(n.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])


def shrink_images():
    for img in bpy.data.images:
        if img.size[0] > TEX_MAX or img.size[1] > TEX_MAX:
            k = TEX_MAX / max(img.size)
            img.scale(max(1, int(img.size[0] * k)), max(1, int(img.size[1] * k)))
            img.pack()


# ---------------------------------------------------------------- geometría


def tris(ob) -> int:
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def select_only(obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]


def flatten(objs, frame: Matrix):
    """Aplica transformaciones del mundo + marco del coche, triangula y separa por material."""
    out = []
    for o in objs:
        me = o.data.copy()
        me.transform(frame @ o.matrix_world)
        if (frame @ o.matrix_world).determinant() < 0:
            me.flip_normals()
        n = bpy.data.objects.new(o.name, me)
        bpy.context.scene.collection.objects.link(n)
        n["role"] = o["role"]
        if o.get("badge"):
            n["badge"] = True
        out.append(n)
    for o in objs:
        bpy.data.objects.remove(o)
    pieces = []
    for o in out:
        if len(o.data.materials) > 1:
            select_only([o])
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.mesh.separate(type="MATERIAL")
            bpy.ops.object.mode_set(mode="OBJECT")
            pieces += list(bpy.context.selected_objects)
        else:
            pieces.append(o)
    for p in pieces:
        used = {poly.material_index for poly in p.data.polygons}
        mats = [p.data.materials[i] for i in sorted(used) if i < len(p.data.materials)]
        p["mat"] = mats[0].name if mats else ""
    return pieces


def merge_groups(pieces):
    """Une las piezas que comparten rol y material (menos objetos = menos MeshParts)."""
    groups = {}
    for p in pieces:
        groups.setdefault((p["role"], p["mat"]), []).append(p)
    merged = []
    for (role, mat), obs in sorted(groups.items()):
        if len(obs) > 1:
            select_only(obs)
            bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active if len(obs) > 1 else obs[0]
        o["role"], o["mat"] = role, mat
        mats = [m for m in o.data.materials if m and m.name == mat]
        o.data.materials.clear()
        if mats:
            o.data.materials.append(mats[0])
        for poly in o.data.polygons:
            poly.material_index = 0
        merged.append(o)
    return merged


def shape_error(src, o, samples: int = 1500):
    """Cuánto se aleja la malla reducida de la original: distancia (percentil 95, en metros) de las
    caras originales a la superficie reducida y fracción de caras que cambian de orientación >40°.
    Es la revisión automática que impide que una rejilla o un panel salgan arrugados."""
    from mathutils.bvhtree import BVHTree

    me = o.data
    if not me.polygons:
        return 1.0, 1.0
    bvh = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons])
    polys = src.data.polygons
    # muestras repartidas por área: lo que se ve son las caras grandes, no los miles de caras diminutas
    # de un tornillo o una costura
    area = np.zeros(len(polys))
    polys.foreach_get("area", area)
    if area.sum() <= 0:
        return 0.0, 0.0
    pick = np.random.default_rng(1).choice(len(polys), size=min(samples, len(polys)), p=area / area.sum())
    dists, bad, n = [], 0, 0
    for i in pick:
        p = polys[int(i)]
        loc, nor, _, d = bvh.find_nearest(p.center)
        if loc is None:
            continue
        dists.append(d)
        n += 1
        if abs(nor.dot(p.normal)) < 0.766:
            bad += 1
    if not n:
        return 0.0, 0.0
    return float(np.percentile(dists, 95)), bad / n


def _reduce(o, src, ratio: float):
    mod = o.modifiers.new("reducir", "DECIMATE")
    mod.ratio = max(ratio, 0.02)
    mod.use_collapse_triangulate = True
    select_only([o])
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
    dt = o.modifiers.new("normales", "DATA_TRANSFER")
    dt.object = src
    dt.use_object_transform = False
    dt.use_loop_data = True
    dt.data_types_loops = {"CUSTOM_NORMAL"}
    dt.loop_mapping = "POLYINTERP_NEAREST"
    try:
        bpy.ops.object.modifier_apply(modifier=dt.name)
    except RuntimeError as e:
        o.modifiers.remove(dt)
        log(f"  normales no transferidas en {o.name}: {e}")


def decimate(o, ratio: float, tol: float | None = None) -> float:
    """Reduce la pieza. Con tol, revisa el resultado (shape_error): si se aleja más de tol metros o
    gira caras, lo deshace y lo intenta con el doble de triángulos; si ni así pasa, se queda la
    pieza original. Devuelve la proporción que se quedó."""
    if ratio >= 0.999:
        return 1.0
    # copia de la malla original para devolverle sus normales: sin eso, los paneles grandes
    # reducidos salen arrugados en cuanto la pintura tiene brillo
    src = o.copy()
    src.data = o.data.copy()
    bpy.context.scene.collection.objects.link(src)
    while True:
        _reduce(o, src, ratio)
        if tol is None:
            break
        dist, turned = shape_error(src, o)
        if os.environ.get("LC_REVISION"):
            log(f"  [rev] {o.name} r={ratio:.3f} tri={tris(o)} d={dist * 1000:.2f}mm giro={turned:.2f}")
        if dist <= tol and turned <= 0.15:
            break
        worse = ratio
        old = o.data
        o.data = src.data.copy()
        bpy.data.meshes.remove(old)
        ratio = min(1.0, ratio * 2)
        log(f"  revisión: {o.name} arrugada al {worse:.2f} (desvío {dist * 1000:.1f} mm, caras giradas {turned:.0%}); "
            + ("se queda la original" if ratio >= 1.0 else f"pruebo al {ratio:.2f}"))
        if ratio >= 0.999:
            ratio = 1.0
            break
    me = src.data
    bpy.data.objects.remove(src)
    bpy.data.meshes.remove(me)
    return ratio


def fit_budget(objs, budget: int, far: bool = False):
    """Reduce hasta el presupuesto. La carrocería pintada se reduce menos (en los paneles grandes
    una reducción fuerte arruga los reflejos); interior, frenos y bajos, más. Las piezas pequeñas
    (<400) no se tocan."""
    if sum(tris(o) for o in objs) <= budget:
        return

    def weight(o):
        if any(m and m.get("paint") for m in o.data.materials):
            return 2.0 if far else 3.0
        if o["role"] in ("Interior", "Brake", "Engine"):
            return 0.3 if far else 0.6  # de lejos el interior apenas se ve
        return 1.0

    if far:
        # de lejos: del interior solo queda la pieza mayor; lo demás (botones, costuras, agujas)
        # se come el presupuesto y la carrocería se queda en añicos
        inner = [o for o in objs if o["role"] in ("Interior", "Engine")]
        keep = max((o for o in inner if o["role"] == "Interior"), key=tris, default=None)
        for o in [o for o in inner if o is not keep]:
            objs.remove(o)
            bpy.data.objects.remove(o)
    def painted(o):
        return any(m and m.get("paint") for m in o.data.materials)

    # de cerca la pintura no se reduce nunca: reducirla deja reflejos ondulados aunque se le devuelvan
    # las normales (probado con el Urus)
    # salvo que la pintura sola ya se coma el presupuesto (coches muy detallados, p. ej. 950 000
    # triángulos): entonces también se reduce, con sus normales, y el modelo no pasa de ~100 000
    paint_tris = sum(tris(o) for o in objs if painted(o))
    spare = far or paint_tris > 0.6 * budget
    big = [o for o in objs if tris(o) >= (120 if far else 400) and (spare or not painted(o))]
    small = sum(tris(o) for o in objs) - sum(tris(o) for o in big)
    w = {o.name: weight(o) for o in big}

    def kept(r):
        return small + sum(tris(o) * min(1.0, max(0.03, w[o.name] * r)) for o in big)

    lo, hi = 0.0, 1.0
    for _ in range(40):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if kept(mid) <= budget else (lo, mid)
    log(f"Reducción {'lejos' if far else 'cerca'}: base {lo:.3f}, pintura {min(1, 3 * lo):.3f}, fijas {small} tri")
    # revisión automática de cada pieza: de cerca casi nada se puede mover (4 mm)
    # de lejos no se revisa: a esa distancia no se aprecia y el LOD B tiene que ser ligero
    tol = None if far else 0.004
    for o in big:
        decimate(o, min(1.0, max(0.03, w[o.name] * lo)), tol)
    total = sum(tris(o) for o in objs)
    if tol and total > budget * 1.02:
        log(f"Reducción {'lejos' if far else 'cerca'}: {total} triángulos (presupuesto {budget}); "
            "las piezas que se arrugaban se quedaron con más detalle")


def split_limits(objs):
    """Ninguna malla pasa del límite de Roblox; ruedas y volante, del de WorkshopBody."""
    out = []
    for o in objs:
        limit = PIVOT_LIMIT if o["role"] in ("FL", "FR", "RL", "RR", "Steering") else MESH_LIMIT
        if tris(o) <= limit:
            out.append(o)
            continue
        select_only([o])
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        role, mat = o["role"], o["mat"]
        bpy.ops.mesh.separate(type="LOOSE")
        bpy.ops.object.mode_set(mode="OBJECT")
        parts = sorted(bpy.context.selected_objects, key=tris, reverse=True)
        bins: list[list] = []
        for p in parts:
            for b in bins:
                if sum(tris(x) for x in b) + tris(p) <= limit:
                    b.append(p)
                    break
            else:
                bins.append([p])
        for b in bins:
            if len(b) > 1:
                select_only(b)
                bpy.ops.object.join()
                j = bpy.context.view_layer.objects.active
            else:
                j = b[0]
            j["role"], j["mat"] = role, mat
            if tris(j) > limit:
                decimate(j, limit / tris(j) * 0.98)
            out.append(j)
    return out


def guess_paint(objs):
    """Si no hay pintura declarada (o cubre poco), nada o casi nada se tiñe: se toma como pintura
    el material de carrocería opaco con más superficie (y los de nombre paint/body/carroceria)."""
    mats = [bpy.data.materials.get(o.get("mat", "")) for o in objs]
    area: dict = {}
    for o, m in zip(objs, mats):
        if m and o["role"] == "Body" and not m.get("glass"):
            area[m.name] = area.get(m.name, 0.0) + sum(f.area for f in o.data.polygons) * max(o.scale) ** 2
    if not area:
        return
    dull = r"black|plastic|carbon|chrome|rubber|grill|matte|under|interior"
    best = max((n for n in area if not re.search(dull, n, re.I)), key=area.get, default=max(area, key=area.get))
    painted = sum(a for n, a in area.items() if bpy.data.materials[n].get("paint"))
    if painted >= 0.25 * area[best]:
        return  # la pintura declarada cubre la carrocería
    # (también si lo marcado como pintura es una pieza pequeña: así el Chuchon solo teñía 1 pieza)
    for n in area:
        if n == best or re.search(r"paint|body|carroc", n, re.I) and not re.search(dull, n, re.I):
            bpy.data.materials[n]["paint"] = True
    log(f"Pintura no declarada o pequeña: se añade {best} (el de más superficie)")


def name_parts(objs):
    """Rol_N con el pivote primero: la pieza más grande (rueda: neumático; volante: aro)."""
    by = {}
    for o in objs:
        by.setdefault(o["role"], []).append(o)
    guess_paint(objs)
    for role, obs in by.items():
        obs.sort(key=lambda o: (max(o.dimensions), tris(o)), reverse=True)
        for i, o in enumerate(obs, 1):
            # p = pintura (el juego la tiñe), g = cristal; WorkshopBody quita la letra al montar
            mat = bpy.data.materials.get(o.get("mat", ""))
            # l + color = luz (WorkshopBody la monta en neón)
            tag = "g" if mat and mat.get("glass") else "l" + mat["light"][1:] if mat and mat.get("light") else "p" if mat and mat.get("paint") else ""
            o.name = f"{role}_{i}{tag}"
            o.data.name = o.name
    return by


def center_origins(objs):
    for o in objs:
        c = 0.125 * sum((Vector(v) for v in o.bound_box), Vector())
        o.data.transform(Matrix.Translation(-c))
        o.location = c


# ---------------------------------------------------------------- cabina


# Del volante al centro del asiento en el juego (WorkshopBody.REACH, studs) y escala (studs/m).
GAME_REACH = 2.05
GAME_SCALE = 4.8


def measure_cabin(pieces, wheelbase: float) -> dict | None:
    """Mide en la malla real dónde está el cojín del conductor y el suelo de la cabina, en metros
    sobre el suelo, en el sitio donde el juego sienta al R15. Sin esto el asiento iba a una altura
    fija (0,1 batallas): en coches altos como el Urus el cuerpo quedaba hundido y los pies salían
    por debajo del coche."""
    from mathutils.bvhtree import BVHTree

    wheels = [p for p in pieces if p["role"] in ("FL", "FR", "RL", "RR")]
    steer = [p for p in pieces if p["role"] == "Steering"]
    if not wheels or not steer:
        return None
    zs = [(o.matrix_world @ Vector(c)).z for o in wheels for c in o.bound_box]
    ground = min(zs)
    ring = max(steer, key=lambda o: max(o.dimensions))
    wc = ring.matrix_world @ (0.125 * sum((Vector(c) for c in ring.bound_box), Vector()))
    verts, polys = [], []
    for o in pieces:
        if o["role"] in ("FL", "FR", "RL", "RR", "Steering") or o["role"] == "Off":
            continue
        mw = o.matrix_world
        base = len(verts)
        verts += [mw @ v.co for v in o.data.vertices]
        polys += [[base + i for i in poly.vertices] for poly in o.data.polygons]
    if not polys:
        return None
    tree = BVHTree.FromPolygons(verts, polys)
    down = Vector((0, 0, -1))

    def column(x, y):
        """Alturas (m sobre el suelo) de todas las superficies que cruza una vertical, de arriba abajo."""
        hits, z = [], wc.z + 0.6
        for _ in range(24):
            hit = tree.ray_cast(Vector((x, y, z)), down, z - ground + 0.2)
            if hit[0] is None:
                break
            hits.append(hit[0].z - ground)
            z = hit[0].z - 0.003
        return hits

    top = wc.z - ground - 0.1  # nada por encima del volante cuenta como asiento o suelo

    def floor_of(hits):
        # la última superficie es la panza del coche; el suelo de la cabina es la más alta que queda
        # a menos de 35 cm de ella (si la panza es la única capa, es el suelo)
        if not hits:
            return None
        belly = hits[-1]
        return max(h for h in hits if h <= belly + 0.35)

    seat_y = wc.y + GAME_REACH / GAME_SCALE
    floors, cushions = [], []
    for dx in (-0.1, 0.0, 0.1):
        for dy in (-0.45, -0.35, -0.25, -0.15):  # hueco de los pies, delante del volante
            f = floor_of(column(wc.x + dx, wc.y + dy))
            if f is not None and f < top - 0.25:
                floors.append(f)
    if not floors:
        return None
    fl = max(floors)
    for dy in (-0.05, 0.0, 0.05):
        hits = [h for h in column(wc.x, seat_y + dy) if fl + 0.06 < h < top]
        if hits:
            cushions.append(hits[0])
    # el cojín es la superficie más alta bajo el volante; nos quedamos con la más baja de las
    # columnas para no medir el borde o los laterales del asiento
    seat = min(cushions) if cushions else fl + 0.2
    seat = min(max(seat, fl + 0.1), top - 0.1)
    out = {
        "cojin_m": round(seat, 3),
        "suelo_m": round(fl, 3),
        "volante_m": round(wc.z - ground, 3),
        "medidas": {"cojin": len(cushions), "suelo": len(floors)},
    }
    log(f"Cabina: cojín {out['cojin_m']} m, suelo {out['suelo_m']} m, volante {out['volante_m']} m sobre el suelo")
    return out


# ---------------------------------------------------------------- capturas


def render_views(folder: str, name: str, size: tuple, wheel: Vector):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 24
    sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = 960, 540
    sc.render.film_transparent = False
    world = bpy.data.worlds.new("cielo")
    sc.world = world
    world.use_nodes = True
    wn = world.node_tree.nodes
    sky = wn.new("ShaderNodeTexSky")
    try:
        sky.sky_type = "NISHITA"
        sky.sun_elevation = math.radians(35)
        sky.sun_rotation = math.radians(140)
    except (TypeError, AttributeError):
        pass
    world.node_tree.links.new(sky.outputs["Color"], wn["Background"].inputs["Color"])
    wn["Background"].inputs["Strength"].default_value = 0.35
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -size[2]))
    ground = bpy.context.object
    gm = bpy.data.materials.new("suelo")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.09, 0.09, 0.1, 1)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
    ground.data.materials.append(gm)
    sun = bpy.data.objects.new("sol", bpy.data.lights.new("sol", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(140))
    sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    L = max(size[0], size[1])
    views = {
        "frente": (Vector((L * 0.75, -L * 1.25, L * 0.3)), Vector((0, 0, 0)), 40),
        "lado": (Vector((L * 1.7, 0, L * 0.15)), Vector((0, 0, 0)), 40),
        "detras": (Vector((-L * 0.85, L * 1.2, L * 0.4)), Vector((0, 0, 0)), 40),
        # ojos del conductor: detrás y encima del volante, mirando al frente
        "cabina": (wheel + Vector((0, 0.62, 0.22)), wheel + Vector((0, -3.0, 0.05)), 75),
    }
    outs = []
    for key, (pos, target, lens_fov) in views.items():
        cam.location = pos
        cam.rotation_euler = (target - pos).to_track_quat("-Z", "Y").to_euler()
        cam.data.angle = math.radians(lens_fov)
        sc.render.filepath = os.path.join(folder, f"{name}-{key}.png")
        bpy.ops.render.render(write_still=True)
        outs.append(sc.render.filepath)
    return outs


# ---------------------------------------------------------------- principal


def run(args):
    os.makedirs(args.salida, exist_ok=True)
    if args.receta:
        RECIPE.update(load_recipe(open(args.receta, encoding="utf-8").read()))
        log(f"Receta: {len(RECIPE['parts'])} piezas, pintura {RECIPE.get('paint')}, skin {RECIPE.get('skin')}")
    work = tempfile.mkdtemp(prefix="taller_")
    reset()
    info = {}
    src = args.entrada
    if src.lower().endswith(".zip"):
        src, info = pick_from_zip(src, work, args.skin or RECIPE.get("skin") or None)
    if RECIPE.get("modelSHA256"):
        with open(src, "rb") as model:
            digest = hashlib.sha256()
            while chunk := model.read(1 << 20):
                digest.update(chunk)
        if digest.hexdigest() != RECIPE["modelSHA256"]:
            raise SystemExit("El modelo no coincide con el aprobado en el visor.")
    if info:
        log(f"Ficha del mod: {info.get('name')} · autor {info.get('author', '¿?')} · marca {info.get('brand', '¿?')}")
    if src.lower().endswith(".kn5"):
        load_kn5(src)
    elif src.lower().endswith((".glb", ".gltf")):
        load_glb(src)
    else:
        raise SystemExit("Formato no admitido: usa KN5, GLB o ZIP")

    words = debrand_words(args.marca, info)
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and o.data.polygons]
    global CONTRACT_MODE
    detected_roles = {contract_role(o) for o in meshes}
    CONTRACT_MODE = set(REQUIRED).issubset(detected_roles)
    if CONTRACT_MODE:
        log("GLB con el contrato de WorkshopBody: se conservan sus roles")
    removed = []
    gone_paths = set()  # rutas quitadas por marca: las órdenes del visor sobre ellas se saltan
    spots = []  # sitios de logos (quitados o pintados lisos) para poner los de LaCity más adelante
    for o in meshes:
        mats = " ".join(m.name for m in o.data.materials if m)
        role = guess_role(o, mats)
        # solo el nombre de la pieza, sus materiales y sus texturas: la ruta de nodos padres
        # suele llevar la marca (p. ej. "FBX: lamborghini_gallardo") y lo quitaría todo
        imgs = " ".join(
            n.image.name
            for m in o.data.materials
            if m and m.node_tree
            for n in m.node_tree.nodes
            if n.type == "TEX_IMAGE" and n.image
        )
        text = (o.name + " " + mats).lower()
        # Muchos materiales y mapas (tablero, espejos) llevan el nombre del coche y no son
        # insignias: la marca y el modelo solo cuentan en el nombre de la pieza.
        hit = next((w for w in BRAND_WORDS if w in text or w in imgs.lower()), None)
        hit = hit or next((w for w in words if w in o.name.lower()), None)
        # rótulos por fuera (motor visto por la rejilla, cristales): suelen ser el nombre de la marca
        # en relieve o impreso («McLaren», «SENNA» en el Senna)
        if not hit and "label" in text and role not in ("Interior", "Steering", "FL", "FR", "RL", "RR"):
            hit = "decal"
        wheel_logo = re.search(r"logo|emblem|badge", text, re.I)
        body = next((m for m in bpy.data.materials if m.get("paint")), None)
        badge = hit in ("logo", "loh", "lgo", "badge", "emblem", "insignia", "crest", "monogram") and role not in ("FL", "FR", "RL", "RR", "Interior", "Steering")
        if hit == "plate" and re.search(r"end_?plate", text):
            hit = None  # placas laterales del alerón, no matrículas
        # aunque la receta venga revisada en el visor, las insignias, logos, pegatinas y nombres de
        # marca se quitan siempre (norma de Caleb: ni un solo logo real); solo lo dudoso se deja
        weak = hit == "brand"
        if hit and RECIPE.get("reviewedParts") and weak:
            log(f"Revisar marca: {o.name} ({hit})")
        elif badge and o.type == "MESH" and max(o.dimensions) < 0.35:
            # insignia: el relieve sigue dibujando la marca aunque se pinte liso (pasó con el EB del
            # Chiron), así que se quita la malla. Después, ya orientado el coche, se mira si detrás
            # queda carrocería; si queda un hueco se tapa con una placa lisa «Logo_N» (sitio del logo
            # de LaCity en el futuro).
            o["badge"] = True
            spots.append(logo_spot(o, "insignia"))
            log(f"  - insignia: {o.name} ({hit})")
        elif hit and (wheel_logo or role not in ("FL", "FR", "RL", "RR")):
            removed.append(f"{o.name} ({hit})")
            gone_paths.add(path_key(o.get("ac_path", "")))
            # solo insignias de verdad (pequeñas, por fuera); no matrículas ni piezas grandes de la cabina
            if hit not in ("plate", "license", "licence", "targa") and o.type == "MESH" and max(o.dimensions) < 0.4:
                if role not in ("Interior", "Steering"):
                    spots.append(logo_spot(o, "quitada"))
            role = "Off"
        o["role"] = role
    live = [o for o in meshes if o["role"] != "Off"]
    for o in meshes:
        if o["role"] == "Off":
            bpy.data.objects.remove(o)
    log(f"Mallas: {len(live)} útiles; quitadas por marca/matrícula: {len(removed)}")
    for r in removed:
        log(f"  - quitada: {r}")

    if RECIPE.get("finishes"):
        import components
        components.apply(live, RECIPE["finishes"], path_key, _img_array, new_image)
    if RECIPE.get("ops"):
        # diseño por piezas (lacity-diseno-2): las mismas operaciones que se aprobaron en el visor
        import components
        ops = [op for op in RECIPE["ops"] if op.get("path") not in gone_paths]
        if len(ops) < len(RECIPE["ops"]):
            log(f"Órdenes del visor sobre piezas de marca ya quitadas: {len(RECIPE['ops']) - len(ops)} (se saltan)")
        gone = components.apply_ops(live, ops, path_key, _img_array, new_image, RECIPE.get("paint") or "#888888")
        names = {o.name for o in gone}
        live = [o for o in live if o.name not in names]
        for o in gone:
            bpy.data.objects.remove(o)
        log(f"Operaciones de diseño: {len(RECIPE['ops'])} ({len(gone)} emblemas quitados)")
    frame, mirrored, wheelbase, track, hubs = car_frame(live)
    logos = []
    rings = [frame @ logo_spot(o, "")[0] for o in live if o["role"] == "Steering"]
    for centre, size, kind in spots:
        c = frame @ centre
        near = min((frame @ h - c).length for h in hubs.values())
        wheel = min(((r - c).length for r in rings), default=9)
        zone = "rueda" if near < 0.3 else "volante" if wheel < 0.35 else "delante" if c.y < -wheelbase / 2 else "detras" if c.y > wheelbase / 2 else "lado"
        logos.append({"zona": zone, "tipo": kind, "pos_m": [round(v, 3) for v in c], "tam_m": round(size, 3)})
    log(f"Batalla {wheelbase:.2f} m, vía {track:.2f} m{' · venía en espejo (corregido)' if mirrored else ''}")
    before = sum(tris(o) for o in live)
    if RECIPE.get("modelado"):
        import modelado
        modelado.tag_paths(live, path_key)
    pieces = flatten(live, frame)
    if RECIPE.get("modelado"):
        # órdenes de modelado de la IA (lacity-modelado-1), con revisión automática de cada una
        import modelado
        pieces = modelado.apply(pieces, RECIPE["modelado"], RECIPE["modelado"].get("batalla_studs") or wheelbase * 4.8, wheelbase, log)
    if RECIPE.get("design") == "lacity-forma-v1":
        import forma
        forma.apply_shape(pieces, wheelbase, RECIPE.get("forma"))
        if RECIPE.get("nose"):
            forma.replace_front(pieces, wheelbase, {"spec": RECIPE["nose"], "v": RECIPE["forma"]}, RECIPE.get("paint"))
        forma.add_details(pieces, wheelbase, RECIPE.get("details", []))
    if RECIPE.get("design") == "lacity-pur-v1":
        import vertice
        pieces = vertice.build(pieces, wheelbase)
    pieces = clear_badges(pieces)
    lights = mark_lights(pieces, wheelbase)
    pieces = merge_groups(pieces)

    # parabrisas obligatorio: si el nombre no lo dice, el cristal más adelantado y alto
    if not any(p["role"] == "Roof" for p in pieces):
        glass = [p for p in pieces if p["role"] == "Glass"]
        if glass:
            def score(p):
                c = p.matrix_world @ (0.125 * sum((Vector(v) for v in p.bound_box), Vector()))
                return -c.y + c.z
            best = max(glass, key=score)
            best["role"] = "Roof"
            log(f"Parabrisas deducido: {best.name}")
    for m in bpy.data.materials:
        roblox_material(m)
    shrink_images()
    cabin = measure_cabin(pieces, wheelbase)

    roles = {p["role"] for p in pieces}
    missing = [r for r in REQUIRED if r not in roles]
    if missing:
        log("FALTAN piezas obligatorias: " + ", ".join(missing) + " (revisar nombres o usar el adaptador web)")

    # LOD A: detallado; LOD B: ligero para tráfico y coches aparcados
    results = {}
    # copia para el LOD B antes de tocar el A: reducir, partir y mover pivotes del A cambia sus
    # piezas, y copiarlas después dejaba capó, puertas y portón fuera de sitio
    dup = []
    for p in pieces:
        c = p.copy()
        c.data = p.data.copy()
        bpy.context.scene.collection.objects.link(c)
        dup.append(c)
    for lod, budget in (("A", args.tris), ("B", args.tris_ligero)):
        if lod == "B":
            bpy.ops.object.select_all(action="DESELECT")
            for o in [o for o in bpy.data.objects if o.type == "MESH" and o not in dup]:
                o.hide_set(True)
            for o in dup:
                o.hide_set(False)
            work_set = dup
        else:
            for o in dup:
                o.hide_set(True)
            work_set = list(pieces)
        fit_budget(work_set, budget, far=lod == "B")
        final = split_limits(work_set)
        by = name_parts(final)
        center_origins(final)
        sizes = [Vector(o.dimensions) for o in final]
        del sizes
        bpy.ops.object.select_all(action="DESELECT")
        for o in final:
            o.select_set(True)
        out = os.path.join(args.salida, f"{args.perfil}-{lod}.glb")
        bpy.ops.export_scene.gltf(
            filepath=out,
            export_format="GLB",
            use_selection=True,
            export_apply=True,
            export_yup=True,
            export_image_format="AUTO",
            export_materials="EXPORT",
        )
        results[lod] = {
            "archivo": os.path.basename(out),
            "tris": sum(tris(o) for o in final),
            "mallas": len(final),
            "mayor": max(tris(o) for o in final),
            "piezas": {r: [o.name for o in obs] for r, obs in sorted(by.items())},
            "tris_por_rol": {r: sum(tris(o) for o in obs) for r, obs in sorted(by.items())},
            "mb": round(os.path.getsize(out) / 1e6, 2),
        }
        log(f"LOD {lod}: {results[lod]['tris']} triángulos en {len(final)} mallas (mayor {results[lod]['mayor']}) · {results[lod]['mb']} MB")
        if lod == "A":
            keep_a = final
            for o in final:
                o.hide_render = False
        else:
            for o in final:
                bpy.data.objects.remove(o)
            for o in keep_a:
                o.hide_set(False)

    renders = []
    if not args.sin_capturas:
        xs = [(o.matrix_world @ Vector(c)) for o in keep_a for c in o.bound_box]
        size = (max(v.x for v in xs) - min(v.x for v in xs), max(v.y for v in xs) - min(v.y for v in xs), -min(v.z for v in xs))
        wheel = next((o.location.copy() for o in keep_a if o.name.startswith("Steering_1")), Vector((0, -0.9, 0.5)))
        # fotos con el color real: la pintura va blanca en el GLB y el juego la tiñe
        main = (RECIPE.get("modelado") or {}).get("pintura") or RECIPE.get("paint")
        for m in bpy.data.materials:
            col = m.get("lc_color") or (main if m.get("paint") and isinstance(main, str) and main.startswith("#") else None)
            if col and m.use_nodes and "Principled BSDF" in m.node_tree.nodes:
                b = m.node_tree.nodes["Principled BSDF"]
                if not b.inputs["Base Color"].links:
                    b.inputs["Base Color"].default_value = [((int(col[i:i + 2], 16) / 255) ** 2.2) for i in (1, 3, 5)] + [1]
        renders = render_views(args.salida, args.perfil, size, wheel)

    report = {
        "entrada": os.path.basename(args.entrada),
        "perfil": args.perfil,
        "ficha_mod": {k: info.get(k) for k in ("name", "brand", "author", "version", "url") if info.get(k)},
        "triangulos_originales": before,
        "batalla_m": round(wheelbase, 3),
        "via_m": round(track, 3),
        "cabina": cabin,
        "logos": logos,
        "luces": lights,
        "espejo_corregido": mirrored,
        "faltan": missing,
        "pintura": RECIPE.get("paint"),
        "materiales_originales": MATERIALS,
        "quitado_por_marca": removed,
        "lod": results,
        "capturas": [os.path.basename(r) for r in renders],
        "revisar_a_mano": "Logos pintados dentro de las texturas (rejilla, llantas, volante, pilotos) no se detectan solos.",
        "log": log_lines,
    }
    with open(os.path.join(args.salida, "informe.json"), "w") as f:
        json.dump(report, f, ensure_ascii=False, indent=1)
    shutil.rmtree(work, ignore_errors=True)
    return 1 if missing else 0


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("entrada")
    ap.add_argument("--perfil", default="LC02", help="LC01..LC08 de WorkshopBody (Gallardo ≈ LC04, Aventador ≈ LC02)")
    ap.add_argument("--salida", default="out")
    ap.add_argument("--tris", type=int, default=100000, help="presupuesto del GLB detallado")
    ap.add_argument("--tris-ligero", type=int, default=18000, help="presupuesto del GLB ligero")
    ap.add_argument("--marca", default=None, help="marca real a quitar (logos y nombres)")
    ap.add_argument("--sin-capturas", action="store_true")
    ap.add_argument("--receta", default=None, help="receta del adaptador web (RECETA-TALLER:... o JSON)")
    ap.add_argument("--skin", default=None, help="carpeta de skins/ del ZIP (por defecto la primera)")
    sys.exit(run(ap.parse_args()))
