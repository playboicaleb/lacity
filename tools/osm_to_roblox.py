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
import json
import math
import urllib.parse
import urllib.request
from pathlib import Path

from areas import AREAS, DEFAULT_SCALE, Projector, module_name, parse_bbox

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

LEVEL_HEIGHT_M = 3.5
DEFAULT_BUILDING_HEIGHT_M = 8.0
MIN_BUILDING_SIDE_M = 3.0


def overpass_query(bbox: tuple[float, float, float, float]) -> str:
    s, w, n, e = bbox
    b = f"{s},{w},{n},{e}"
    return f'[out:json][timeout:180];(way["highway"]({b});way["building"]({b}););out geom;'


def fetch_osm(bbox: tuple[float, float, float, float]) -> dict:
    data = urllib.parse.urlencode({"data": overpass_query(bbox)}).encode()
    req = urllib.request.Request(OVERPASS_URL, data=data, headers={"User-Agent": "lacity-map-tool/1.0"})
    with urllib.request.urlopen(req, timeout=180) as resp:
        return json.load(resp)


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


def convert(osm: dict, bbox, scale: float) -> dict:
    project = Projector(bbox, scale)
    roads, buildings = [], []
    for el in osm.get("elements", []):
        if el.get("type") != "way" or "geometry" not in el:
            continue
        tags = el.get("tags", {})
        pts = [project(g["lat"], g["lon"]) for g in el["geometry"]]
        kind = tags.get("highway")
        if tags.get("tunnel") in ("yes", "building_passage"):
            continue  # los túneles quedan para más adelante
        if kind in ROAD_WIDTH_M and len(pts) >= 2:
            flat = [round(v, 1) for p in pts for v in p]
            road = {"k": kind, "w": round(ROAD_WIDTH_M[kind] * scale, 1), "p": flat}
            if tags.get("bridge") == "yes":
                road["b"] = 1
            roads.append(road)
        elif "building" in tags:
            rect = min_area_rect(pts)
            if not rect:
                continue
            cx, cz, sx, sz, rot = rect
            if min(sx, sz) < MIN_BUILDING_SIDE_M * scale:
                continue
            h = building_height_m(tags) * scale
            buildings.append([round(cx, 1), round(cz, 1), round(sx, 1), round(sz, 1), round(rot, 1), round(h, 1)])

    sw = project(bbox[0], bbox[1])
    ne = project(bbox[2], bbox[3])
    return {
        "attribution": "Datos de mapa (c) colaboradores de OpenStreetMap, ODbL",
        "scale": scale,
        "size": [round(abs(ne[0] - sw[0]), 1), round(abs(ne[1] - sw[1]), 1)],
        "roads": roads,
        "buildings": buildings,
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

    osm = json.loads(args.input.read_text()) if args.input else fetch_osm(bbox)
    result = convert(osm, bbox, args.scale)
    write_module(result, args.out)
    print(f"{len(result['roads'])} calles y {len(result['buildings'])} edificios -> {args.out}")
    print(f"Tamaño del área: {result['size'][0]:.0f} x {result['size'][1]:.0f} studs")


if __name__ == "__main__":
    main()
