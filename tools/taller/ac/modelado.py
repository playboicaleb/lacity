"""Órdenes de modelado «lacity-modelado-1»: la IA (ChatGPT, Claude o el agente del proyecto) decide y
Blender las ejecuta aquí, en la nube, sobre el modelo original. Nada de piezas pegadas a mano: cada orden
pasa una revisión automática y, si falla, se descarta y se deja la pieza original.

Se ejecuta justo después de flatten (marco del coche en metros: frente -Y, izquierda +X, arriba +Z, origen
entre ejes a la altura del buje). Las cajas llegan en el marco de piezas.json (studs, X derecha, Y arriba,
Z atrás) y se convierten aquí con la batalla.

Órdenes:
  pintar           piezas + tono (principal | secundario | #rrggbb) + acabado → material liso (borra
                   logos impresos en la textura)
  quitar           piezas pequeñas (emblemas, letras sueltas)
  recolorear_zona  pieza + caja → solo las caras dentro de la caja cambian de tono (letras modeladas,
                   bitono de capó o techo). Nunca borra caras: así no quedan huecos.
  tira_led         caja (fina) delante o detrás → tira de luz que sigue la superficie
  luz              piezas → neón del color dado
Fibra de carbono solo si la respuesta trae "carbono": true.
"""
import re

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

import components

FORMAT = "lacity-modelado-1"
HEX = re.compile(r"^#[0-9a-fA-F]{6}$")
# acabado → (rugosidad, metal)
FINISH = {"brillo": (.22, .35), "metalizado": (.28, .55), "mate": (.62, .1), "satinado": (.4, .2),
          "cromo": (.06, 1.0), "cromo_oscuro": (.12, 1.0), "metal": (.32, .9), "plastico": (.7, 0),
          "plastico_brillo": (.18, 0), "goma": (.85, 0), "cuero": (.62, 0), "alcantara": (.92, 0),
          "carbono": (.3, .25)}
WHEELS = ("FL", "FR", "RL", "RR", "Brake")
MAX_ORDERS = 200


def tag_paths(objs, key):
    """Antes de flatten: la ruta original viaja en la malla (flatten y separar conservan sus propiedades)."""
    for o in objs:
        if o.type == "MESH":
            o.data["lc_path"] = key(o.get("ac_path", o.name))


def _to_frame(box, base_studs, wheelbase):
    """caja de piezas.json (studs; X der, Y arr, Z atrás) → (min, max) en el marco de la nube (m)."""
    k = wheelbase / base_studs
    x0, y0, z0, x1, y1, z1 = [float(v) for v in box]
    xs = sorted((-x0 * k, -x1 * k))
    ys = sorted((z0 * k, z1 * k))
    zs = sorted((y0 * k, y1 * k))
    return Vector((xs[0], ys[0], zs[0])), Vector((xs[1], ys[1], zs[1]))


def _inside(c, lo, hi):
    return lo.x <= c.x <= hi.x and lo.y <= c.y <= hi.y and lo.z <= c.z <= hi.z


def _material(name, color, finish, light=None, paint=False, carbon=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = components._bsdf(m)
    rough, metal = FINISH[finish]
    components._plain(m, b, color, rough, metal)
    if carbon:
        hole = components.pattern("diamante", 60)[::-1]
        base = np.array([components.srgb(h) for h in ("24", "25", "28")] + [1], np.float32)
        dark = np.array([components.srgb(h) for h in ("15", "16", "18")] + [1], np.float32)
        import taller
        components._image_tex(m, b, np.where(hole[..., None], dark, base).astype(np.float32), taller.new_image, name + "_tex")
    for inp in ("Normal", "Roughness", "Metallic", "Alpha"):
        if inp in b.inputs:
            for link in list(b.inputs[inp].links):
                m.node_tree.links.remove(link)
    if light:
        m["light"] = light.lower()
    if paint:
        m["paint"] = True
    return m


class Run:
    def __init__(self, pieces, answer, base_studs, wheelbase, log):
        self.pieces, self.log = pieces, log
        self.base, self.wb = base_studs, wheelbase
        self.carbon = answer.get("carbono") is True
        self.main = answer.get("pintura") if HEX.match(str(answer.get("pintura", ""))) else None
        self.second = answer.get("tono2") if HEX.match(str(answer.get("tono2", ""))) else "#1a1c22"
        self.mats = {}
        self.added = []
        self.removed = set()

    def by_path(self, path):
        return [p for p in self.pieces if p.name not in self.removed and p.data.get("lc_path") == path]

    def mat_for(self, tono, acabado):
        if acabado not in FINISH:
            raise ValueError("acabado desconocido: " + str(acabado))
        if acabado == "carbono" and not self.carbon:
            acabado = "brillo"  # sin fibra de carbono salvo que se pida: tono secundario liso
            tono = tono if tono != "principal" else "secundario"
        paint = tono == "principal"
        color = (self.main or "#808080") if paint else (self.second if tono == "secundario" else tono)
        if not HEX.match(str(color)):
            raise ValueError("tono inválido: " + str(tono))
        k = (tono, acabado)
        if k not in self.mats:
            self.mats[k] = _material(f"LC_{acabado}_{str(tono).strip('#')}", color, acabado, paint=paint,
                                     carbon=acabado == "carbono")
        return self.mats[k]

    def set_mat(self, p, m):
        p.data.materials.clear()
        p.data.materials.append(m)
        for f in p.data.polygons:
            f.material_index = 0
        p["mat"] = m.name

    # ------------------------------------------------------------------ órdenes
    def pintar(self, o):
        m = self.mat_for(o.get("tono", "principal"), o.get("acabado", "brillo"))
        n = 0
        for path in o["piezas"]:
            for p in self.by_path(path):
                self.set_mat(p, m)
                n += 1
        return n

    def quitar(self, o):
        n = 0
        for path in o["piezas"]:
            for p in self.by_path(path):
                if max(p.dimensions) > 0.09 * self.wb * 1.7 or len(p.data.polygons) > 6000:
                    raise ValueError(p.name + " es demasiado grande para quitarla: usa recolorear_zona o pintar")
                self.removed.add(p.name)
                n += 1
        return n

    def recolorear_zona(self, o):
        lo, hi = _to_frame(o["caja"], self.base, self.wb)
        m = self.mat_for(o.get("tono", "secundario"), o.get("acabado", "brillo"))
        n = 0
        for p in self.by_path(o["pieza"]):
            idx = [f.index for f in p.data.polygons if _inside(f.center, lo, hi)]
            if not idx:
                continue
            if len(idx) == len(p.data.polygons):
                self.set_mat(p, m)
                n += len(idx)
                continue
            n += len(idx)
            self.added.append(self._split(p, idx, m))
        return n

    def _split(self, o, idx, m):
        me = o.data
        me.materials.append(m)
        k = len(me.materials) - 1
        s = set(idx)
        for f in me.polygons:
            f.select = f.index in s
            if f.index in s:
                f.material_index = k
        import taller
        taller.select_only([o])
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_mode(type="FACE")
        bpy.ops.object.mode_set(mode="OBJECT")
        for f in me.polygons:
            f.select = f.index in s
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.separate(type="SELECTED")
        bpy.ops.object.mode_set(mode="OBJECT")
        new = [x for x in bpy.context.selected_objects if x != o][0]
        self.set_mat(new, m)
        while len(o.data.materials) > 1:
            o.data.materials.pop(index=len(o.data.materials) - 1)
        new["role"] = o["role"]
        return new

    def tira_led(self, o):
        lo, hi = _to_frame(o["caja"], self.base, self.wb)
        color = o.get("color", "#eaf3ff")
        if not HEX.match(color):
            raise ValueError("color inválido")
        if hi.z - lo.z > 0.06 or hi.x - lo.x < 0.05:
            raise ValueError("la tira debe ser fina (alto ≤ 6 cm) y tener ancho")
        front = (lo.y + hi.y) / 2 < 0
        body = [p for p in self.pieces if p.name not in self.removed and p["role"] not in WHEELS + ("Interior", "Steering")]
        bm = bmesh.new()
        for p in body:
            bm.from_mesh(p.data)
        bvh = BVHTree.FromBMesh(bm)
        bm.free()
        n = 40
        rows = []
        for j in range(3):
            z = lo.z + (hi.z - lo.z) * j / 2
            row = []
            for i in range(n + 1):
                x = lo.x + (hi.x - lo.x) * i / n
                origin = Vector((x, -6.0, z)) if front else Vector((x, 6.0, z))
                hit = bvh.ray_cast(origin, Vector((0, 1 if front else -1, 0)), 12.0)
                if hit[0] is None:
                    raise ValueError("la tira se sale de la carrocería")
                row.append(hit[0] + Vector((0, -0.006 if front else 0.006, 0)))
            rows.append(row)
        # revisión: donde la superficie salta (borde, hueco) la tira se arrugaría. Se queda el tramo continuo
        # más largo; si es corto, la orden se descarta.
        bad = set()
        for row in rows:
            for i in range(1, n):
                a, b, c = row[i - 1], row[i], row[i + 1]
                if abs((b.y - a.y) - (c.y - b.y)) > 0.012:
                    bad.add(i)
        for i in range(n + 1):
            if abs(rows[0][i].y - rows[-1][i].y) > 0.02:
                bad.add(i)
        best, start = (0, 0), 0
        for i in range(n + 2):
            if i == n + 1 or i in bad:
                if i - start > best[1] - best[0]:
                    best = (start, i)
                start = i + 1
        lo_i, hi_i = best
        if hi_i - lo_i < 0.6 * (n + 1):
            raise ValueError("la superficie no es continua en esa zona: la tira quedaría arrugada")
        if hi_i - lo_i < n + 1:
            self.log(f"  tira_led recortada a la parte continua ({hi_i - lo_i} de {n + 1} puntos)")
        rows = [row[lo_i:hi_i] for row in rows]
        n = hi_i - lo_i - 1
        verts = [tuple(v) for row in rows for v in row]
        faces = []
        for j in range(2):
            for i in range(n):
                a = j * (n + 1) + i
                q = (a, a + 1, a + n + 2, a + n + 1)
                faces.append(q[::-1] if front else q)
        me = bpy.data.meshes.new("LC_led")
        me.from_pydata(verts, [], faces)
        ob = bpy.data.objects.new("LC_led", me)
        bpy.context.scene.collection.objects.link(ob)
        m = self.mats.get(("led", color)) or _material("LC_led_" + color[1:], color, "plastico_brillo", light=color)
        self.mats[("led", color)] = m
        self.set_mat(ob, m)
        ob["role"] = "Body"
        self.added.append(ob)
        return 1

    def luz(self, o):
        color = o.get("color", "#fff4e0")
        if not HEX.match(color):
            raise ValueError("color inválido")
        m = self.mats.get(("luz", color)) or _material("LC_luz_" + color[1:], color, "plastico_brillo", light=color)
        self.mats[("luz", color)] = m
        n = 0
        for path in o["piezas"]:
            for p in self.by_path(path):
                self.set_mat(p, m)
                n += 1
        return n


def apply(pieces, answer, base_studs, wheelbase, log):
    """Ejecuta las órdenes. Devuelve la lista de piezas final. Las órdenes que no pasan la revisión se
    descartan con su motivo (el coche queda como estaba en esa parte)."""
    if not isinstance(answer, dict) or answer.get("formato") != FORMAT:
        raise ValueError("Respuesta de modelado inválida")
    orders = answer.get("ordenes")
    if not isinstance(orders, list) or len(orders) > MAX_ORDERS:
        raise ValueError("Lista de órdenes inválida")
    run = Run(pieces, answer, float(base_studs), float(wheelbase), log)
    ok = bad = 0
    for i, o in enumerate(orders, 1):
        kind = o.get("orden") if isinstance(o, dict) else None
        fn = getattr(run, kind, None) if kind in ("pintar", "quitar", "recolorear_zona", "tira_led", "luz") else None
        try:
            if not fn:
                raise ValueError("orden desconocida: " + str(kind))
            n = fn(o)
            if not n:
                raise ValueError("no encontró ninguna pieza o cara")
            ok += 1
        except (ValueError, KeyError, TypeError) as e:
            bad += 1
            log(f"  orden {i} ({kind}) descartada: {e}")
    for name in run.removed:
        ob = bpy.data.objects.get(name)
        if ob:
            bpy.data.objects.remove(ob)
    live = {o.name for o in bpy.data.objects}
    out = [p for p in pieces if p.name in live] + [p for p in run.added if p.name in live]
    log(f"Modelado: {ok} órdenes aplicadas, {bad} descartadas")
    return out
