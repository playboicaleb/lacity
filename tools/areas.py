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

# Compresión de distancias por zona: 0.5 = todo queda a la mitad de distancia que en la vida real,
# pero calles, edificios y colinas mantienen su tamaño. Es la regla principal para que una ciudad
# enorme quepa en un mapa jugable sin sentirse pequeña.
AREA_COMPRESS = {
    "westside": 0.5,
}


class Projector:
    """Proyección plana centrada en la zona. Este = +X, Norte = -Z (como en Roblox).

    compress < 1 acerca los puntos entre sí (distancias), sin cambiar `scale`, que se usa
    para anchos de calle, alturas de edificios y relieve.
    """

    def __init__(self, bbox: tuple[float, float, float, float], scale: float, compress: float = 1.0):
        s, w, n, e = bbox
        self.lat0 = (s + n) / 2
        self.lon0 = (w + e) / 2
        self.kx = 111_320 * math.cos(math.radians(self.lat0)) * scale * compress
        self.kz = 110_540 * scale * compress

    def __call__(self, lat: float, lon: float) -> tuple[float, float]:
        return (lon - self.lon0) * self.kx, -(lat - self.lat0) * self.kz

    def inverse(self, x: float, z: float) -> tuple[float, float]:
        return self.lat0 - z / self.kz, self.lon0 + x / self.kx


def module_name(area: str) -> str:
    """santa-monica -> SantaMonica"""
    return "".join(part.capitalize() for part in area.split("-"))


def parse_bbox(text: str) -> tuple[float, float, float, float]:
    values = tuple(float(v) for v in text.split(","))
    if len(values) != 4:
        raise ValueError("bbox debe ser sur,oeste,norte,este")
    return values  # type: ignore[return-value]
