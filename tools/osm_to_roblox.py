#!/usr/bin/env python3
"""Convierte calles y edificios reales de OpenStreetMap en datos para Roblox.

Uso (Python 3.9+, sin dependencias extra):
    python tools/osm_to_roblox.py --area santa-monica
    python tools/osm_to_roblox.py --area santa-monica --input santa-monica.json   (JSON bajado a mano)

Crea src/server/MapData/<Zona>/Streets.luau, alineado con el relieve de terrain_to_roblox.py.

Genera un ModuleScript que devuelve un JSON con:
  - roads: polilíneas con ancho y tipo
  - buildings: rectángulos orientados con altura
No se copian nombres de calles ni de lugares: los nombres del juego son propios.

Datos (c) colaboradores de OpenStreetMap, licencia ODbL. Hay que citarlo en los créditos del juego.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
import math
import urllib.parse
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from terrain_grid import Grid, densify
from areas import AREA_DESIGN, AREAS, DEFAULT_SCALE, design_at, Projector, compress_for, module_name, parse_bbox

OVERPASS_URL = "https://overpass-api.de/api/interpreter"

# Ancho de calle en metros por tipo de vía. Las vías que no están aquí se ignoran.
ROAD_WIDTH_M = {
    "motorway": 22,
    "trunk": 18,
    "primary": 16,
    "secondary": 13,
    "tertiary": 11,
    "residential": 9,
    "unclassified": 8,
    "living_street": 7,
    "motorway_link": 9,
    "trunk_link": 8,
    "primary_link": 8,
    "secondary_link": 7,
    "service": 5,
}

# Niveles de detalle de calles. Con compresión, quitar calles menores evita manzanas diminutas.
DROP_BY_DETAIL = {
    "alto": set(),
    "medio": {"service", "living_street", "unclassified"},
    "bajo": {"service", "living_street", "unclassified", "residential"},
    # "juego": como hacen las ciudades de mundo abierto, avenidas principales y solo las calles
    # residenciales largas (las que estructuran el barrio); el resto de la trama desaparece.
    "juego": {"service", "living_street", "unclassified"},
}
# Con detalle "juego" las calles que quedan se ensanchan: menos calles, pero buenas para manejar.
ROAD_WIDTH_GAME_M = {
    "motorway": 30,
    "trunk": 26,
    "primary": 24,
    "secondary": 19,
    "tertiary": 15,
    "residential": 11,
    "motorway_link": 11,
    "trunk_link": 10,
    "primary_link": 10,
    "secondary_link": 9,
}
BLOCK_STUDS = 64  # celda de planificación: cada una es ciudad (calles y casas) o campo
URBAN_THRESHOLD = 0.5
URBAN_NOISE = 0.25  # irregularidad de los bordes de la ciudad (que no salgan cuadrados)
NOISE_STUDS = 320
MIN_DISTRICT_BLOCKS = 10  # trozos de ciudad más pequeños que esto se quitan (islas sueltas)
BLOCK_FILTERED_ROADS = {"residential", "tertiary"}
MIN_PIECE_STUDS = 80
MIN_RESIDENTIAL_DESIGN_M = 300  # las avenidas se quedan siempre; las calles de barrio, solo si hay barrio
MAX_GAP_TO_ROAD_STUDS = 20  # con diseño de juego, todo edificio tiene una calle a la vista
TOWER_MIN_FOOTPRINT_M2 = 300  # solo los edificios grandes se convierten en torres
TOWER_MAX_HEIGHT_M = 140
MIN_RESIDENTIAL_BY_DETAIL = {"medio": 200, "juego": 700}  # metros reales
SIDEWALK_STUDS = 3  # espacio libre entre calle y edificio
BUILDING_SHRINK_MIN = 0.75  # los edificios se encogen como mucho a este factor aunque las distancias se compriman más

LEVEL_HEIGHT_M = 3.5
DEFAULT_BUILDING_HEIGHT_M = 8.0
MIN_BUILDING_SIDE_M = 3.0


def overpass_query(bbox: tuple[float, float, float, float]) -> str:
    s, w, n, e = bbox
    b = f"{s},{w},{n},{e}"
    return (
        f'[out:json][timeout:180];(way["highway"]({b});way["building"]({b});'
        f'way["natural"="water"]({b});relation["natural"="water"]({b});way["leisure"="marina"]({b}););out geom;'
    )


def fetch_osm(bbox: tuple[float, float, float, float]) -> dict:
    data = urllib.parse.urlencode({"data": overpass_query(bbox)}).encode()
    req = urllib.request.Request(OVERPASS_URL, data=data, headers={"User-Agent": "lacity-map-tool/1.0"})
    with urllib.request.urlopen(req, timeout=180) as resp:
        return json.load(resp)


def load_input(path: Path) -> dict:
    """Lee JSON de Overpass, GeoJSON de overpass-turbo u OSM XML (.osm o .osm.gz, p. ej. de extract.bbbike.org)."""
    import gzip

    with open(path, "rb") as f:
        head = f.read(2)
    opener = gzip.open if head == b"\x1f\x8b" else open
    with opener(path, "rb") as f:
        start = f.read(64).lstrip()
    if start.startswith(b"<"):
        with opener(path, "rb") as f:
            return osm_xml_to_overpass(f)
    with opener(path, "rb") as f:
        return json.loads(f.read().decode("utf-8"))


WANTED_RELATION = {"natural": "water"}


def osm_xml_to_overpass(stream) -> dict:
    """Lee OSM XML en streaming (los extractos pesan cientos de MB) y guarda solo lo que usamos."""
    import xml.etree.ElementTree as ET

    nodes: dict[str, tuple[float, float]] = {}
    ways_geom: dict[str, list] = {}
    elements = []
    for _, el in ET.iterparse(stream, events=("end",)):
        tag = el.tag
        if tag == "node":
            nodes[el.get("id")] = (float(el.get("lat")), float(el.get("lon")))
            el.clear()
        elif tag == "way":
            tags = {t.get("k"): t.get("v") for t in el.iter("tag")}
            pts = [nodes[nd.get("ref")] for nd in el.iter("nd") if nd.get("ref") in nodes]
            geom = [{"lat": a, "lon": b} for a, b in pts]
            useful = "highway" in tags or "building" in tags or tags.get("leisure") == "marina"
            if tags.get("natural") == "water" or not tags:
                ways_geom[el.get("id")] = geom  # puede ser parte de un lago o puerto (relación)
            if (useful or tags.get("natural") in ("water", "coastline")) and len(geom) >= 2:
                elements.append({"type": "way", "tags": tags, "geometry": geom})
            el.clear()
        elif tag == "relation":
            tags = {t.get("k"): t.get("v") for t in el.iter("tag")}
            if tags.get("natural") == "water":
                members = [
                    {"role": m.get("role"), "geometry": ways_geom[m.get("ref")]}
                    for m in el.iter("member")
                    if m.get("type") == "way" and m.get("ref") in ways_geom
                ]
                elements.append({"type": "relation", "tags": tags, "members": members})
            el.clear()
    return {"elements": elements}


def geojson_to_overpass(fc: dict) -> dict:
    """Convierte el GeoJSON que exporta overpass-turbo al formato de Overpass que usa convert()."""

    def geom(coords):
        return [{"lat": c[1], "lon": c[0]} for c in coords]

    elements = []
    for f in fc.get("features", []):
        g = f.get("geometry") or {}
        props = f.get("properties") or {}
        tags = props.get("tags") if isinstance(props.get("tags"), dict) else props
        tags = {k: v for k, v in tags.items() if not k.startswith("@") and isinstance(v, str)}
        kind, coords = g.get("type"), g.get("coordinates")
        if kind == "LineString":
            elements.append({"type": "way", "tags": tags, "geometry": geom(coords)})
        elif kind == "MultiLineString":
            for line in coords:
                elements.append({"type": "way", "tags": tags, "geometry": geom(line)})
        elif kind == "Polygon":
            elements.append({"type": "way", "tags": tags, "geometry": geom(coords[0])})
        elif kind == "MultiPolygon":
            for poly in coords:
                elements.append({"type": "way", "tags": tags, "geometry": geom(poly[0])})
    return {"elements": elements}


def convex_hull(points: list[tuple[float, float]]) -> list[tuple[float, float]]:
    pts = sorted(set(points))
    if len(pts) <= 2:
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


def min_area_rect(points: list[tuple[float, float]]):
    """Rectángulo orientado de área mínima: (cx, cz, ancho, largo, ángulo en grados)."""
    hull = convex_hull(points)
    if len(hull) < 3:
        return None
    best = None
    for i in range(len(hull)):
        x1, z1 = hull[i]
        x2, z2 = hull[(i + 1) % len(hull)]
        angle = math.atan2(z2 - z1, x2 - x1)
        c, s = math.cos(-angle), math.sin(-angle)
        xs = [x * c - z * s for x, z in hull]
        zs = [x * s + z * c for x, z in hull]
        area = (max(xs) - min(xs)) * (max(zs) - min(zs))
        if best is None or area < best[0]:
            mx, mz = (max(xs) + min(xs)) / 2, (max(zs) + min(zs)) / 2
            cb, sb = math.cos(angle), math.sin(angle)
            cx, cz = mx * cb - mz * sb, mx * sb + mz * cb
            best = (area, cx, cz, max(xs) - min(xs), max(zs) - min(zs), angle)
    _, cx, cz, sx, sz, angle = best
    return cx, cz, sx, sz, math.degrees(angle)


def building_height_m(tags: dict) -> float:
    try:
        if "height" in tags:
            return max(3.0, float(tags["height"].split()[0]))
        if "building:levels" in tags:
            return max(1.0, float(tags["building:levels"])) * LEVEL_HEIGHT_M
    except ValueError:
        pass
    return DEFAULT_BUILDING_HEIGHT_M


def simplify_line(pts: list[tuple[float, float]], tol: float) -> list[tuple[float, float]]:
    """Douglas-Peucker: quita vértices que no cambian la forma más de `tol` studs."""
    if len(pts) < 3:
        return pts
    if pts[0] == pts[-1]:
        # anillo cerrado: se simplifica en dos mitades para no colapsarlo
        mid = len(pts) // 2
        return simplify_line(pts[: mid + 1], tol)[:-1] + simplify_line(pts[mid:], tol)
    ax, az = pts[0]
    bx, bz = pts[-1]
    dx, dz = bx - ax, bz - az
    length = math.hypot(dx, dz) or 1e-9
    best, index = -1.0, 0
    for i in range(1, len(pts) - 1):
        px, pz = pts[i]
        d = abs(dz * (px - ax) - dx * (pz - az)) / length
        if d > best:
            best, index = d, i
    if best <= tol:
        return [pts[0], pts[-1]]
    return simplify_line(pts[: index + 1], tol)[:-1] + simplify_line(pts[index:], tol)


def line_length(pts: list[tuple[float, float]]) -> float:
    return sum(math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]) for i in range(1, len(pts)))


class SegmentIndex:
    """Rejilla para buscar rápido las calles cercanas a un punto."""

    def __init__(self, cell: float = 64.0):
        self.cell = cell
        self.grid: dict[tuple[int, int], list[tuple[float, float, float, float, float]]] = {}

    def add(self, a, b, half_width: float) -> None:
        x0, x1 = sorted((a[0], b[0]))
        z0, z1 = sorted((a[1], b[1]))
        for gx in range(int(x0 // self.cell) - 1, int(x1 // self.cell) + 2):
            for gz in range(int(z0 // self.cell) - 1, int(z1 // self.cell) + 2):
                self.grid.setdefault((gx, gz), []).append((a[0], a[1], b[0], b[1], half_width))

    def clearance(self, x: float, z: float) -> float:
        """Distancia desde (x, z) al borde de la calle más cercana (negativa si está encima)."""
        best = math.inf
        for seg in self.grid.get((int(x // self.cell), int(z // self.cell)), ()):
            ax, az, bx, bz, hw = seg
            dx, dz = bx - ax, bz - az
            t = 0.0
            denom = dx * dx + dz * dz
            if denom > 0:
                t = max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / denom))
            d = math.hypot(x - (ax + t * dx), z - (az + t * dz)) - hw
            best = min(best, d)
        return best


def clip_to_blocks(pts, inside, step: float = 16.0):
    """Trozos de la línea que caen dentro de bloques que se quedan (se muestrea cada `step` studs)."""
    dense = [pts[0]]
    for a, b in zip(pts, pts[1:]):
        n = max(1, int(math.dist(a, b) // step))
        dense += [(a[0] + (b[0] - a[0]) * t / n, a[1] + (b[1] - a[1]) * t / n) for t in range(1, n + 1)]
    pieces, cur = [], []
    for p in dense:
        if inside(*p):
            cur.append(p)
        elif cur:
            pieces.append(cur)
            cur = []
    if cur:
        pieces.append(cur)
    return [p for p in pieces if len(p) >= 2]


def _noise(x: float, z: float) -> float:
    """Ruido suave entre -1 y 1 (interpolación de valores al azar en una rejilla)."""
    fx, fz = x / NOISE_STUDS, z / NOISE_STUDS
    i, k = math.floor(fx), math.floor(fz)
    u, v = fx - i, fz - k
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    r = lambda a, b: _rand(f"ruido{a},{b}") * 2 - 1  # noqa: E731
    return (r(i, k) * (1 - u) + r(i + 1, k) * u) * (1 - v) + (r(i, k + 1) * (1 - u) + r(i + 1, k + 1) * u) * v


def urban_level(design: dict, project, grid, x: float, z: float) -> float:
    """Cuánto de ciudad hay en un punto (0 = campo, 1 = ciudad), por diseño:
    la ciudad se pega a la costa y al centro, se abre hacia el interior, las colinas y los bordes."""
    s, w, n, e = project.bbox
    lat, lon = project.inverse(x, z)
    if not (s < lat < n and w < lon < e):
        return 0.0
    edge_m = min((lat - s) * project.mz, (n - lat) * project.mz, (lon - w) * project.mx, (e - lon) * project.mx)
    level = min(1.0, edge_m / design.get("edge_m", 900))
    if grid is not None:
        h = grid.at(x, z)
        if h <= 0.5:
            return 0.0
        coast = grid.sea_distance(x, z)
        near, far = design.get("coast_studs", (500, 3000))
        inland = design.get("inland", 0.35)
        level *= 1.0 if coast < near else max(inland, 1 - (1 - inland) * (coast - near) / (far - near))
        level *= min(1.0, max(0.0, 1 - (h - 60) / 60))  # por encima de ~60 studs, colinas sin casas
    for zone in design["zones"]:
        d = math.hypot((lon - zone["lon"]) * project.mx, (lat - zone["lat"]) * project.mz)
        wgt = min(1.0, max(0.0, (1 - d / zone["radius"]) * 2))
        if wgt <= 0:
            continue
        if zone["density"] <= 0:
            level *= 1 - wgt
        else:
            level = max(level, zone["density"] * wgt + level * (1 - wgt))
    return level + _noise(x, z) * URBAN_NOISE


def plan_blocks(osm: dict, project, design: dict, grid, drop) -> set[tuple[int, int]]:
    """Celdas que son ciudad. Las islas de ciudad sin avenida que llegue se quitan."""
    x0, z0, x1, z1 = project.bounds()
    cells = set()
    for a in range(int(x0 // BLOCK_STUDS), int(x1 // BLOCK_STUDS) + 1):
        for b in range(int(z0 // BLOCK_STUDS), int(z1 // BLOCK_STUDS) + 1):
            if urban_level(design, project, grid, (a + 0.5) * BLOCK_STUDS, (b + 0.5) * BLOCK_STUDS) > URBAN_THRESHOLD:
                cells.add((a, b))
    avenue_cells = set()
    for el in osm.get("elements", []):
        kind = el.get("tags", {}).get("highway")
        if el.get("type") != "way" or "geometry" not in el or kind not in ROAD_WIDTH_M:
            continue
        if kind in drop or kind in BLOCK_FILTERED_ROADS:
            continue
        for g in el["geometry"]:
            x, z = project(g["lat"], g["lon"])
            avenue_cells.add((int(x // BLOCK_STUDS), int(z // BLOCK_STUDS)))
    kept, seen = set(), set()
    for start in cells:
        if start in seen:
            continue
        part, todo = [], [start]
        seen.add(start)
        while todo:
            c = todo.pop()
            part.append(c)
            for d in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                q = (c[0] + d[0], c[1] + d[1])
                if q in cells and q not in seen:
                    seen.add(q)
                    todo.append(q)
        if len(part) >= MIN_DISTRICT_BLOCKS and any(c in avenue_cells for c in part):
            kept.update(part)
    return kept


def _rand(key: str) -> float:
    """Número estable entre 0 y 1 por elemento (el mapa sale igual en cada ejecución)."""
    return int(hashlib.md5(key.encode()).hexdigest()[:8], 16) / 0xFFFFFFFF


def convert(
    osm: dict,
    bbox,
    scale: float,
    compress: float = 1.0,
    detail: str = "alto",
    falloff: float | None = None,
    design: dict | None = None,
    grid=None,
) -> dict:
    project = Projector(bbox, scale, compress, falloff)
    real = Projector(bbox, scale)  # sin comprimir, para medir tamaños reales de edificios
    drop = DROP_BY_DETAIL[detail]
    kept_blocks = plan_blocks(osm, project, design, grid, drop) if design else None

    def block_kept(x: float, z: float) -> bool:
        return kept_blocks is None or (int(x // BLOCK_STUDS), int(z // BLOCK_STUDS)) in kept_blocks

    roads, buildings, candidates = [], [], []
    index = SegmentIndex()
    water = []
    for el in osm.get("elements", []):
        tags = el.get("tags", {})
        if tags.get("natural") == "water" or tags.get("leisure") == "marina":
            # agua interior (puertos deportivos, lagos): polígonos que MapService rellena de agua
            if el.get("type") == "way" and "geometry" in el:
                rings = [el["geometry"]]
            else:
                outer = [m["geometry"] for m in el.get("members", []) if m.get("role") == "outer" and "geometry" in m]
                closed = [g for g in outer if g[0] == g[-1]]
                rest = [pt for g in outer if g[0] != g[-1] for pt in g]
                rings = closed + ([rest] if len(rest) >= 3 else [])
            for ring in rings:
                pts = simplify_line([project(g["lat"], g["lon"]) for g in ring], 2.0)
                if len(pts) >= 3:
                    water.append([round(v, 1) for p in pts for v in p])
            continue
        if el.get("type") != "way" or "geometry" not in el:
            continue
        tags = el.get("tags", {})
        pts = [project(g["lat"], g["lon"]) for g in el["geometry"]]
        kind = tags.get("highway")
        if tags.get("tunnel") in ("yes", "building_passage"):
            continue  # los túneles quedan para más adelante
        if kind in ROAD_WIDTH_M and len(pts) >= 2:
            if kind in drop:
                continue
            min_len = MIN_RESIDENTIAL_BY_DETAIL.get(detail)
            if design:
                min_len = MIN_RESIDENTIAL_DESIGN_M  # con diseño, los barrios deciden; solo se quitan los callejones
            if min_len and kind == "residential":
                real_len = line_length([real(g["lat"], g["lon"]) for g in el["geometry"]]) / scale
                if real_len < min_len:
                    continue
            pieces = [pts]
            if design and kind in BLOCK_FILTERED_ROADS:
                # la calle solo existe dentro de los barrios que se quedan; en los vacíos desaparece
                pieces = [p for p in clip_to_blocks(pts, block_kept) if line_length(p) >= MIN_PIECE_STUDS]
            widths = ROAD_WIDTH_GAME_M if detail == "juego" else ROAD_WIDTH_M
            width = widths.get(kind, ROAD_WIDTH_M[kind]) * scale
            for piece in pieces:
                piece = simplify_line(piece, 1.5)
                road = {"k": kind, "w": round(width, 1), "p": [round(v, 1) for p in piece for v in p]}
                if tags.get("bridge") == "yes":
                    road["b"] = 1
                roads.append(road)
                for i in range(1, len(piece)):
                    index.add(piece[i - 1], piece[i], width / 2)
        elif "building" in tags:
            rect = min_area_rect(pts)
            real_rect = min_area_rect([real(g["lat"], g["lon"]) for g in el["geometry"]])
            if not rect or not real_rect:
                continue
            h = building_height_m(tags) * scale
            if design:
                lat = sum(g["lat"] for g in el["geometry"]) / len(el["geometry"])
                lon = sum(g["lon"] for g in el["geometry"]) / len(el["geometry"])
                density, towers = design_at(design, lat, lon, real.mx)
                key = f"{el.get('type')}{el.get('id', lat)}"
                if not block_kept(rect[0], rect[1]):
                    continue  # barrio que se queda vacío
                footprint_m2 = real_rect[2] * real_rect[3] / (scale * scale)
                if towers > 1 and footprint_m2 >= TOWER_MIN_FOOTPRINT_M2:
                    tower = towers * (0.5 + _rand(key + "h")) * 12
                    h = min(max(h, tower * scale), TOWER_MAX_HEIGHT_M * scale)
            candidates.append((rect, real_rect, h))

    # Carreteras de montaña hasta los puntos de interés que piden una (el mirador): se trazan por el
    # relieve buscando poca pendiente, así que salen con curvas en lugar de subir en línea recta.
    if design and grid is not None:
        avenues = [r for r in roads if r["k"] not in BLOCK_FILTERED_ROADS and not r.get("b")]
        for poi in design.get("pois", []):
            if not poi.get("road"):
                continue
            goal = project(poi["lat"], poi["lon"])
            start = min(
                ((r["p"][j], r["p"][j + 1]) for r in avenues for j in range(0, len(r["p"]), 2)),
                key=lambda q: math.dist(q, goal),
                default=None,
            )
            path = grid.route(start, goal) if start else None
            if not path:
                print(f"Aviso: no se pudo trazar la carretera a {poi['label']}")
                continue
            path = simplify_line([start] + path[1:-1] + [goal], 4.0)
            width = ROAD_WIDTH_GAME_M["tertiary"] * scale
            roads.append({"k": "mountain", "w": round(width, 1), "p": [round(v, 1) for q in path for v in q]})
            for i in range(1, len(path)):
                index.add(path[i - 1], path[i], width / 2)

    if grid is not None:
        # puntos cada 40 studs como mucho: el asfalto sigue el terreno aplanado sin cortar cuestas
        for r in roads:
            q = [(r["p"][j], r["p"][j + 1]) for j in range(0, len(r["p"]), 2)]
            r["p"] = [round(v, 1) for pt in densify(q, 40.0) for v in pt]

    # Edificios: posición comprimida, pero tamaño cercano al real (escala humana).
    # Se encogen lo justo para no invadir la calle y se descartan si chocan con otro.
    factor = max(compress, BUILDING_SHRINK_MIN)
    occupied: dict[tuple[int, int], list[tuple[float, float, float, float]]] = {}
    for rect, real_rect, h in sorted(candidates, key=lambda c: -c[1][2] * c[1][3]):
        cx, cz, _, _, rot = rect
        sx, sz = real_rect[2] * factor, real_rect[3] * factor
        room = index.clearance(cx, cz) - SIDEWALK_STUDS
        if room <= 0:
            continue
        # la media diagonal no puede pasar del espacio libre hasta la calle
        half_diag = math.hypot(sx, sz) / 2
        if design and room - half_diag > MAX_GAP_TO_ROAD_STUDS:
            continue  # edificio suelto en medio de la nada: sin calle que llegue a él
        if half_diag > room:
            k = room / half_diag
            sx, sz = sx * k, sz * k
        if min(sx, sz) < MIN_BUILDING_SIDE_M * scale:
            continue
        r = math.hypot(sx, sz) / 2
        box = (cx - r * 0.8, cz - r * 0.8, cx + r * 0.8, cz + r * 0.8)
        cells = [(gx, gz) for gx in range(int(box[0] // 64), int(box[2] // 64) + 1) for gz in range(int(box[1] // 64), int(box[3] // 64) + 1)]
        hit = any(
            o[0] < box[2] and box[0] < o[2] and o[1] < box[3] and box[1] < o[3] for c in cells for o in occupied.get(c, ())
        )
        if hit:
            continue
        for c in cells:
            occupied.setdefault(c, []).append(box)
        buildings.append([round(cx, 1), round(cz, 1), round(sx, 1), round(sz, 1), round(rot, 1), round(h, 1)])

    x0, z0, x1, z1 = project.bounds()
    return {
        "attribution": "Datos de mapa (c) colaboradores de OpenStreetMap, ODbL",
        "scale": scale,
        "compress": compress,
        "falloff": falloff,
        "detail": detail,
        "size": [round(x1 - x0, 1), round(z1 - z0, 1)],
        "roads": roads,
        "buildings": buildings,
        "water": water,
        "pois": [
            {"id": p["id"], "label": p["label"], "p": [round(v, 1) for v in project(p["lat"], p["lon"])]}
            for p in (design or {}).get("pois", [])
        ],
    }


def write_module(result: dict, out: Path) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    payload = json.dumps(result, separators=(",", ":"))
    out.write_text(
        "-- Generado por tools/osm_to_roblox.py. No editar a mano.\n"
        f"-- {result['attribution']}\n"
        f"return [==[{payload}]==]\n",
        encoding="utf-8",
    )


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--area", choices=sorted(AREAS), help="zona predefinida")
    parser.add_argument("--bbox", help="sur,oeste,norte,este en grados (requiere --name)")
    parser.add_argument("--name", help="nombre de la carpeta para --bbox, p. ej. Venice")
    parser.add_argument("--scale", type=float, default=DEFAULT_SCALE, help="studs por metro")
    parser.add_argument("--input", type=Path, help="JSON de Overpass ya descargado (sin internet)")
    parser.add_argument("--compress", type=float, default=None, help="acercar distancias (0.5 = mitad); por defecto el de la zona")
    parser.add_argument("--falloff", type=float, default=None, help="metros: más compresión lejos del centro")
    parser.add_argument("--detail", choices=sorted(DROP_BY_DETAIL), default=None, help="calles: alto, medio, juego o bajo")
    parser.add_argument("--no-design", action="store_true", help="sin zonas de densidad, torres ni puntos de interés")
    parser.add_argument("--out-dir", type=Path, default=Path("src/server/MapData"))
    parser.add_argument("--print-url", action="store_true", help="solo muestra el enlace para bajar el JSON")
    args = parser.parse_args()

    if args.bbox:
        if not args.name:
            parser.error("--bbox necesita --name")
        bbox, name = parse_bbox(args.bbox), args.name
    elif args.area:
        bbox, name = AREAS[args.area], module_name(args.area)
    else:
        parser.error("indica --area o --bbox")

    if args.print_url:
        print(OVERPASS_URL + "?" + urllib.parse.urlencode({"data": overpass_query(bbox)}))
        return
    args.out = args.out_dir / name / "Streets.luau"

    osm = load_input(args.input) if args.input else fetch_osm(bbox)
    if osm.get("type") == "FeatureCollection":
        osm = geojson_to_overpass(osm)
    compress, falloff = compress_for(args.area, args.compress, args.falloff)
    detail = args.detail or ("juego" if compress < 1 else "alto")
    design = None if args.no_design else AREA_DESIGN.get(args.area or "")
    grid = Grid.load(args.out_dir / name) if design else None
    if design and grid is None:
        print("Aviso: sin relieve generado (terrain_to_roblox.py) la ciudad no sabe dónde está la costa")
    result = convert(osm, bbox, args.scale, compress, detail, falloff, design, grid)
    if grid is not None:
        changed = grid.grade_roads(result["roads"])
        grid.grade_roads(result["roads"])  # segunda pasada: empalma mejor los cruces
        grid.save()
        print(f"Terreno aplanado bajo las calles: {changed} celdas")
    write_module(result, args.out)
    print(f"{len(result['roads'])} calles, {len(result['buildings'])} edificios y {len(result['water'])} zonas de agua -> {args.out}")
    print(f"{len(result['pois'])} puntos de interés")
    print(f"Tamaño del área: {result['size'][0]:.0f} x {result['size'][1]:.0f} studs")


if __name__ == "__main__":
    main()
