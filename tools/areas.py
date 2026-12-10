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
