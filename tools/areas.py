"""Zonas del Los Ángeles real que sabemos importar, y la proyección compartida.

Las calles (osm_to_roblox.py) y el relieve (terrain_to_roblox.py) usan la MISMA
proyección, así que todo lo que se genere para una zona encaja en el mismo sitio.
"""

from __future__ import annotations

import math

# sur, oeste, norte, este (grados)
AREAS = {
    # Costa oeste: Santa Mónica, Venice y Marina del Rey. Zona principal del juego.
    "westside": (33.962, -118.525, 34.040, -118.435),
    # Playa, muelle, acantilados de Palisades y el cañón de Santa Mónica
    "santa-monica": (34.005, -118.515, 34.040, -118.478),
    "downtown": (34.035, -118.268, 34.060, -118.235),
    "hollywood-hills": (34.095, -118.350, 34.125, -118.315),
}

DEFAULT_SCALE = 1.5  # studs por metro (tamaño de calles, edificios y alturas: escala humana)

# Compresión de distancias por zona: (compresión en el centro, distancia de caída en metros).
# Regla tomada de los análisis de ciudades de mundo abierto: ~10:1 en área para la ciudad
# entera, y más compresión cuanto más lejos del centro (las afueras se encogen más).
# Fórmula: distancia_juego = c0 * d / (1 + d / D)
#   - cerca del centro cada metro real vale c0 metros de juego
#   - a la distancia D, la escala local ya es c0 / 4 (las afueras casi desaparecen)
# Calles, edificios y colinas mantienen su tamaño real: solo se acercan entre sí.
AREA_COMPRESS = {
    "westside": (0.6, 6000.0),
}


def compress_for(area: str | None, override: float | None, falloff: float | None):
    if override is not None:
        return override, falloff
    return AREA_COMPRESS.get(area or "", (1.0, None))


class Projector:
    """Proyección plana centrada en la zona. Este = +X, Norte = -Z (como en Roblox).

    compress acerca los puntos entre sí; con falloff (metros) la compresión crece con la
    distancia al centro: d_juego = compress * d / (1 + d / falloff). `scale` (studs por metro)
    no cambia: se usa para anchos de calle, alturas y relieve.
    """

    def __init__(self, bbox, scale: float, compress: float = 1.0, falloff: float | None = None):
        s, w, n, e = bbox
        self.bbox = bbox
        self.lat0 = (s + n) / 2
        self.lon0 = (w + e) / 2
        self.mx = 111_320 * math.cos(math.radians(self.lat0))  # metros por grado
        self.mz = 110_540.0
        self.scale = scale
        self.compress = compress
        self.falloff = falloff

    def _factor(self, d: float) -> float:
        if self.falloff:
            return self.compress / (1 + d / self.falloff)
        return self.compress

    def __call__(self, lat: float, lon: float) -> tuple[float, float]:
        dx = (lon - self.lon0) * self.mx
        dz = -(lat - self.lat0) * self.mz
        f = self._factor(math.hypot(dx, dz)) * self.scale
        return dx * f, dz * f

    def inverse(self, x: float, z: float) -> tuple[float, float]:
        dg = math.hypot(x, z) / self.scale  # metros de juego desde el centro
        if self.falloff:
            denom = max(self.compress - dg / self.falloff, 1e-6)
            d = dg / denom
        else:
            d = dg / self.compress
        k = (d / dg) / self.scale if dg > 0 else 0.0
        return self.lat0 - (z * k) / self.mz, self.lon0 + (x * k) / self.mx

    def bounds(self) -> tuple[float, float, float, float]:
        """x_min, z_min, x_max, z_max de la zona ya proyectada (con compresión radial no es un rectángulo)."""
        s, w, n, e = self.bbox
        pts = []
        for t in range(201):
            f = t / 200
            pts += [self(s, w + (e - w) * f), self(n, w + (e - w) * f), self(s + (n - s) * f, w), self(s + (n - s) * f, e)]
        xs, zs = [p[0] for p in pts], [p[1] for p in pts]
        return min(xs), min(zs), max(xs), max(zs)


def module_name(area: str) -> str:
    """santa-monica -> SantaMonica"""
    return "".join(part.capitalize() for part in area.split("-"))


def parse_bbox(text: str) -> tuple[float, float, float, float]:
    values = tuple(float(v) for v in text.split(","))
    if len(values) != 4:
        raise ValueError("bbox debe ser sur,oeste,norte,este")
    return values  # type: ignore[return-value]


# Diseño de juego por zona: dónde hay edificios, dónde hay torres y los puntos de interés.
# Como en las ciudades de mundo abierto: contraste entre un centro denso y alto, barrios
# ralos y espacios abiertos, y pocos lugares reconocibles que sirven para orientarse.
#   density: fracción de edificios que se quedan (0 = zona abierta, 1 = todos)
#   towers:  multiplica la altura de los edificios grandes (skyline)
#   radius:  metros reales; la zona se funde con lo de alrededor en el borde
# Los nombres de los puntos son provisionales: los elige Caleb.
AREA_DESIGN = {
    "westside": {
        "base_density": 0.35,
        # ciudad continua hasta ~coast_studs[0] del mar; desde ahí baja hasta "inland" en coast_studs[1]
        "coast_studs": (350, 2200),
        "inland": 0.2,
        "edge_m": 900,
        "zones": [
            {"name": "centro", "lat": 34.0165, "lon": -118.4950, "radius": 700, "density": 1.0, "towers": 5.0},
            {"name": "muelle", "lat": 34.0092, "lon": -118.4970, "radius": 500, "density": 0.8, "towers": 1.0},
            {"name": "paseo", "lat": 33.9870, "lon": -118.4735, "radius": 900, "density": 0.85, "towers": 1.0},
            {"name": "marina", "lat": 33.9790, "lon": -118.4480, "radius": 800, "density": 0.4, "towers": 2.0},
            {"name": "colinas", "lat": 34.0360, "lon": -118.5150, "radius": 900, "density": 0.0, "towers": 1.0},
        ],
        "pois": [
            {"id": "muelle", "label": "Muelle y feria", "lat": 34.0087, "lon": -118.4985},
            {"id": "centro", "label": "Centro", "lat": 34.0165, "lon": -118.4950},
            {"id": "paseo", "label": "Paseo de la playa", "lat": 33.9870, "lon": -118.4745},
            {"id": "marina", "label": "Marina", "lat": 33.9790, "lon": -118.4480},
            {"id": "mirador", "label": "Mirador", "lat": 34.0370, "lon": -118.5160, "road": True},
        ],
    },
}


def design_at(design: dict, lat: float, lon: float, mx: float, mz: float = 110_540.0) -> tuple[float, float]:
    """(densidad, multiplicador de torres) en un punto real, mezclando zonas con borde suave."""
    density, towers, best = design["base_density"], 1.0, 0.0
    for zone in design["zones"]:
        d = math.hypot((lon - zone["lon"]) * mx, (lat - zone["lat"]) * mz)
        w = 1.0 - d / zone["radius"]
        if w <= 0:
            continue
        w = min(1.0, w * 2)  # la mitad interior es zona pura
        if w > best:
            best = w
            density = design["base_density"] + (zone["density"] - design["base_density"]) * w
            towers = 1.0 + (zone["towers"] - 1.0) * w
    return density, towers
