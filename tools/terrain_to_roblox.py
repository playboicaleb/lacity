#!/usr/bin/env python3
"""Convierte el relieve real de una zona de Los Ángeles en datos para el Terrain de Roblox.

Uso (Python 3.9+ y Pillow: pip install pillow):
    python tools/terrain_to_roblox.py --area santa-monica

Fuente de elevación: AWS Terrain Tiles (formato Terrarium), datos públicos de
USGS 3DEP, SRTM y GMTED entre otros. Incluye el fondo del mar cerca de la costa.
Crea src/server/MapData/<Zona>/TerrainInfo.luau y Heights_N.luau.
MapService los lee y esculpe colinas, playa y mar con Terrain:WriteVoxels.
"""

from __future__ import annotations

import argparse
import io
import json
import sys
import math
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from areas import AREAS, DEFAULT_SCALE, Projector, compress_for, module_name, parse_bbox

TILE_URL = "https://elevation-tiles-prod.s3.amazonaws.com/terrarium/{z}/{x}/{y}.png"
ZOOM = 14  # ~8 m por píxel en Los Ángeles

# Codificación compacta: 2 caracteres por altura, precisión 0.25 studs, de -64 a +960 studs.
ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
QUANTUM = 0.25
OFFSET = -64.0
MAX_CODE = 64 * 64 - 1
CHARS_PER_MODULE = 150_000


def tile_xy(lat: float, lon: float, z: int) -> tuple[float, float]:
    n = 2**z
    x = (lon + 180) / 360 * n
    y = (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n
    return x, y


class Elevation:
    """Lee las teselas necesarias y devuelve la altura (m) con interpolación bilineal."""

    def __init__(self, bbox, cache: Path):
        from PIL import Image  # solo se necesita aquí

        s, w, n, e = bbox
        x0, y0 = tile_xy(n, w, ZOOM)
        x1, y1 = tile_xy(s, e, ZOOM)
        self.tx0, self.ty0 = int(x0), int(y0)
        tx1, ty1 = int(x1), int(y1)
        cols, rows = tx1 - self.tx0 + 1, ty1 - self.ty0 + 1
        self.w, self.h = cols * 256, rows * 256
        self.data = [0.0] * (self.w * self.h)
        cache.mkdir(parents=True, exist_ok=True)
        for ty in range(self.ty0, ty1 + 1):
            for tx in range(self.tx0, tx1 + 1):
                path = cache / f"{ZOOM}_{tx}_{ty}.png"
                if not path.exists():
                    url = TILE_URL.format(z=ZOOM, x=tx, y=ty)
                    req = urllib.request.Request(url, headers={"User-Agent": "lacity-map-tool/1.0"})
                    with urllib.request.urlopen(req, timeout=60) as resp:
                        path.write_bytes(resp.read())
                img = Image.open(io.BytesIO(path.read_bytes())).convert("RGB")
                px = img.load()
                ox, oy = (tx - self.tx0) * 256, (ty - self.ty0) * 256
                for j in range(256):
                    row = (oy + j) * self.w + ox
                    for i in range(256):
                        r, g, b = px[i, j]
                        self.data[row + i] = r * 256 + g + b / 256 - 32768

    def at(self, lat: float, lon: float) -> float:
        x, y = tile_xy(lat, lon, ZOOM)
        fx = (x - self.tx0) * 256 - 0.5
        fy = (y - self.ty0) * 256 - 0.5
        i, j = int(math.floor(fx)), int(math.floor(fy))
        u, v = fx - i, fy - j
        i = max(0, min(self.w - 2, i))
        j = max(0, min(self.h - 2, j))
        d, w = self.data, self.w
        a = d[j * w + i] * (1 - u) + d[j * w + i + 1] * u
        b = d[(j + 1) * w + i] * (1 - u) + d[(j + 1) * w + i + 1] * u
        return a * (1 - v) + b * v


def coast_barrier(osm: dict, project, x_min: float, z_min: float, cell: float, nx: int, nz: int) -> list[bool]:
    """Marca las celdas que cruza la línea de costa de OSM. El mar no puede atravesarlas al inundar."""
    barrier = [False] * (nx * nz)
    for el in osm.get("elements", []):
        if el.get("tags", {}).get("natural") != "coastline" or "geometry" not in el:
            continue
        pts = [project(g["lat"], g["lon"]) for g in el["geometry"]]
        for (ax, az), (bx, bz) in zip(pts, pts[1:]):
            steps = max(1, int(math.hypot(bx - ax, bz - az) / (cell * 0.25)))
            for t in range(steps + 1):
                x = ax + (bx - ax) * t / steps
                z = az + (bz - az) * t / steps
                i, j = round((x - x_min) / cell), round((z - z_min) / cell)
                if 0 <= i < nx and 0 <= j < nz:
                    barrier[j * nx + i] = True
    return barrier


def clean_coast(
    heights: list[float], nx: int, nz: int, scale: float, sea_m: float = 0.5, barrier: list[bool] | None = None
) -> int:
    """Arregla la costa: los datos públicos ponen el mar a ~0 m y dejan charcos falsos en la playa.

    - Mar = celdas a <= 0.5 m conectadas con el borde del mapa. Se les da una pendiente
      submarina suave según la distancia a la orilla.
    - Celdas bajas que no son mar se suben a 1 m para que no haya charcos en tierra.
    Devuelve cuántas celdas son mar.
    """
    from collections import deque

    low = sea_m * scale
    ocean = [False] * (nx * nz)
    queue: deque[int] = deque()
    if barrier:
        # con costa de OSM basta una semilla segura: el punto más bajo del mapa (fondo del mar)
        seed = min(range(nx * nz), key=lambda k: heights[k])
        ocean[seed] = True
        queue.append(seed)
    else:
        for k in range(nx * nz):
            i, j = k % nx, k // nx
            if (i in (0, nx - 1) or j in (0, nz - 1)) and heights[k] <= low:
                ocean[k] = True
                queue.append(k)
    # Con la costa de OSM el mar se extiende hasta la línea de costa (puertos incluidos), sin mirar alturas.
    limit = math.inf if barrier else low
    while queue:
        k = queue.popleft()
        i, j = k % nx, k // nx
        for ni, nj in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
            if 0 <= ni < nx and 0 <= nj < nz:
                nk = nj * nx + ni
                if not ocean[nk] and heights[nk] <= limit and not (barrier and barrier[nk]):
                    ocean[nk] = True
                    queue.append(nk)

    # Agua interior (puertos deportivos, lagunas): los datos de elevación dejan su superficie
    # perfectamente plana y baja. Zonas grandes y planas por debajo de 3 m se convierten en agua.
    # Con costa de OSM no hace falta (y daría falsos positivos en barrios llanos).
    flat = [False] * (nx * nz)
    for k in range(nx * nz):
        i, j = k % nx, k // nx
        if barrier or ocean[k] or heights[k] > 3.0 * scale or i in (0, nx - 1) or j in (0, nz - 1):
            continue
        around = [heights[(j + dj) * nx + i + di] for di in (-1, 0, 1) for dj in (-1, 0, 1)]
        flat[k] = max(around) - min(around) < 0.08 * scale
    seen = [False] * (nx * nz)
    for start in range(nx * nz):
        if not flat[start] or seen[start]:
            continue
        comp = [start]
        seen[start] = True
        queue.append(start)
        while queue:
            k = queue.popleft()
            i, j = k % nx, k // nx
            for ni, nj in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
                nk = nj * nx + ni
                if 0 <= ni < nx and 0 <= nj < nz and flat[nk] and not seen[nk]:
                    seen[nk] = True
                    comp.append(nk)
                    queue.append(nk)
        if len(comp) >= 60:
            for k in comp:
                ocean[k] = True
            # incluye el borde de un píxel alrededor, que la prueba de planitud deja fuera
            for k in comp:
                i, j = k % nx, k // nx
                for ni, nj in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
                    nk = nj * nx + ni
                    if 0 <= ni < nx and 0 <= nj < nz and heights[nk] <= heights[k] + 0.1 * scale:
                        ocean[nk] = True

    # Islas falsas: toda tierra que no esté unida a la masa de tierra principal pasa a ser mar.
    label = [0] * (nx * nz)
    sizes = {}
    for start in range(nx * nz):
        if ocean[start] or label[start]:
            continue
        comp = len(sizes) + 1
        label[start] = comp
        queue.append(start)
        count = 0
        while queue:
            k = queue.popleft()
            count += 1
            i, j = k % nx, k // nx
            for ni, nj in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
                if 0 <= ni < nx and 0 <= nj < nz:
                    nk = nj * nx + ni
                    if not ocean[nk] and not label[nk]:
                        label[nk] = comp
                        queue.append(nk)
        sizes[comp] = count
    if sizes:
        main_land = max(sizes, key=sizes.get)
        for k in range(nx * nz):
            if not ocean[k] and label[k] != main_land:
                ocean[k] = True

    # distancia (en celdas) desde la orilla, para la pendiente del fondo
    dist = [-1] * (nx * nz)
    queue = deque()
    for k in range(nx * nz):
        if ocean[k]:
            i, j = k % nx, k // nx
            for ni, nj in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
                if 0 <= ni < nx and 0 <= nj < nz and not ocean[nj * nx + ni]:
                    dist[k] = 0
                    queue.append(k)
                    break
    while queue:
        k = queue.popleft()
        i, j = k % nx, k // nx
        for ni, nj in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
            if 0 <= ni < nx and 0 <= nj < nz:
                nk = nj * nx + ni
                if ocean[nk] and dist[nk] < 0:
                    dist[nk] = dist[k] + 1
                    queue.append(nk)

    for k in range(nx * nz):
        if ocean[k]:
            d = dist[k] if dist[k] >= 0 else 999
            heights[k] = -min(15.0, 1.0 + 0.6 * d) * scale
        elif heights[k] < 1.0 * scale:
            heights[k] = 1.0 * scale
    return sum(ocean)


def remove_bumps(heights: list[float], nx: int, nz: int, scale: float, radius: int = 3) -> int:
    """Quita bultos estrechos del modelo de elevación (terraplenes de autopista, pasos elevados,
    errores del DEM) que en el juego salen como "colinas de la nada". Un bulto es una celda que
    sobresale de la mediana de alrededor y que casi no tiene vecinas a su altura; los acantilados
    y las colinas de verdad tienen muchas vecinas a la misma altura y no se tocan."""
    limit = 2.0 * scale
    fixed = 0
    for _ in range(2):
        src = heights[:]
        for k in range(radius, nz - radius):
            for i in range(radius, nx - radius):
                v = src[k * nx + i]
                if v <= 0:
                    continue
                nb = [src[(k + b) * nx + i + a] for a in range(-radius, radius + 1) for b in range(-radius, radius + 1)]
                nb.sort()
                med = nb[len(nb) // 2]
                if v - med <= limit:
                    continue
                same = sum(1 for w in nb if abs(w - v) <= limit)
                if same <= len(nb) // 4:
                    heights[k * nx + i] = med
                    fixed += 1
    return fixed


def encode(height: float) -> str:
    code = round((height - OFFSET) / QUANTUM)
    code = max(0, min(MAX_CODE, code))
    return ALPHABET[code // 64] + ALPHABET[code % 64]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--area", choices=sorted(AREAS), help="zona predefinida")
    parser.add_argument("--bbox", help="sur,oeste,norte,este en grados (requiere --name)")
    parser.add_argument("--name", help="nombre de la carpeta para --bbox, p. ej. Venice")
    parser.add_argument("--scale", type=float, default=DEFAULT_SCALE, help="studs por metro (horizontal y vertical)")
    parser.add_argument("--cell", type=float, default=12.0, help="separación de la malla de alturas en studs")
    parser.add_argument("--vertical", type=float, default=None, help="exagerar el relieve (por defecto 1.3 si hay compresión)")
    parser.add_argument("--compress", type=float, default=None, help="acercar distancias (0.5 = mitad); por defecto el de la zona")
    parser.add_argument("--falloff", type=float, default=None, help="metros: más compresión lejos del centro")
    parser.add_argument("--sea-m", type=float, default=1.2, help="altura (m) por debajo de la cual una zona unida al mar es agua")
    parser.add_argument("--osm", type=Path, help="extracto OSM de la zona: su línea de costa marca el mar y los puertos")
    parser.add_argument("--cache", type=Path, default=Path(".cache/elevation"))
    parser.add_argument("--out-dir", type=Path, default=Path("src/server/MapData"))
    args = parser.parse_args()

    if args.bbox:
        if not args.name:
            parser.error("--bbox necesita --name")
        bbox, name = parse_bbox(args.bbox), args.name
    elif args.area:
        bbox, name = AREAS[args.area], module_name(args.area)
    else:
        parser.error("indica --area o --bbox")

    compress, falloff = compress_for(args.area, args.compress, args.falloff)
    vertical = args.vertical if args.vertical is not None else (1.3 if compress < 1 else 1.0)
    project = Projector(bbox, args.scale, compress, falloff)
    x_min, z_min, x_max, z_max = project.bounds()
    nx = int((x_max - x_min) // args.cell) + 1
    nz = int((z_max - z_min) // args.cell) + 1

    print(f"Descargando relieve de {name} (compresión {compress}, caída {falloff} m, relieve x{vertical})...")
    elev = Elevation(bbox, args.cache)

    heights, outside = [], []
    s_, w_, n_, e_ = bbox
    for k in range(nz):
        z = z_min + k * args.cell
        for i in range(nx):
            x = x_min + i * args.cell
            lat, lon = project.inverse(x, z)
            outside.append(not (s_ <= lat <= n_ and w_ <= lon <= e_))
            heights.append(elev.at(lat, lon) * args.scale * vertical)
    barrier = None
    if args.osm:
        from osm_to_roblox import load_input

        barrier = coast_barrier(load_input(args.osm), project, x_min, z_min, args.cell, nx, nz)
        print(f"Costa de OSM: {sum(barrier)} celdas de orilla")
        # fuera de la zona no hay línea de costa: esas celdas no dejan pasar la inundación
        barrier = [b or o for b, o in zip(barrier, outside)]
    sea = clean_coast(heights, nx, nz, args.scale * vertical, args.sea_m, barrier)
    for k, out_of_area in enumerate(outside):
        # esquinas fuera de la zona real: mar si están bajas, si no se quedan como tierra
        if out_of_area and heights[k] <= 2.0 * args.scale * vertical:
            heights[k] = -15.0 * args.scale
    bumps = remove_bumps(heights, nx, nz, args.scale * vertical)
    print(f"Bultos del relieve quitados: {bumps} celdas")
    lo, hi = min(heights), max(heights)
    text = "".join(encode(h) for h in heights)
    out = args.out_dir / name
    out.mkdir(parents=True, exist_ok=True)
    for old in out.glob("Heights_*.luau"):
        old.unlink()
    parts = [text[i : i + CHARS_PER_MODULE] for i in range(0, len(text), CHARS_PER_MODULE)]
    for n, part in enumerate(parts, 1):
        (out / f"Heights_{n}.luau").write_text(
            "-- Generado por tools/terrain_to_roblox.py. No editar a mano.\n" f'return "{part}"\n',
            encoding="utf-8",
        )

    info = {
        "attribution": "Elevación: AWS Terrain Tiles (USGS 3DEP, SRTM, GMTED y otros)",
        "originX": round(x_min, 2),
        "originZ": round(z_min, 2),
        "cell": args.cell,
        "nx": nx,
        "nz": nz,
        "parts": len(parts),
        "quantum": QUANTUM,
        "offset": OFFSET,
        "alphabet": ALPHABET,
        "seaLevel": 0,
        "scale": args.scale,
        "compress": compress,
        "falloff": falloff,
        "vertical": vertical,
    }
    (out / "TerrainInfo.luau").write_text(
        "-- Generado por tools/terrain_to_roblox.py. No editar a mano.\n"
        f"return [==[{json.dumps(info, separators=(',', ':'))}]==]\n",
        encoding="utf-8",
    )
    print(f"Malla {nx} x {nz} ({nx * args.cell:.0f} x {nz * args.cell:.0f} studs) -> {out}")
    print(f"Altura mínima {lo:.0f} studs, máxima {hi:.0f} studs (nivel del mar = 0)")
    print(f"Mar: {100 * sea / len(heights):.0f}% del área")


if __name__ == "__main__":
    main()
