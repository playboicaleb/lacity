#!/usr/bin/env python3
"""Texturas PBR propias del terreno (arena, césped y tierra), hechas por código, sin descargas.

Genera, para cada material, mapas de 1024x1024 que se repiten sin costuras:
  <nombre>_color.png, <nombre>_normal.png (OpenGL, el formato de Roblox) y <nombre>_rough.png.

Uso: python3 tools/terrain/procedural.py <carpeta_salida> [semilla]
Solo necesita numpy y Pillow.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N = 1024
TAU = 2 * np.pi


# --- utilidades ----------------------------------------------------------------------------------


def noise(rng, n, beta, lo=1.0, hi=None):
    """Ruido periódico (se repite sin costuras) con espectro 1/f^beta entre las frecuencias lo-hi."""
    f = np.fft.fftfreq(n) * n
    fx, fy = np.meshgrid(f, f)
    r = np.hypot(fx, fy)
    amp = np.where(r >= lo, 1.0 / np.maximum(r, 1e-6) ** beta, 0.0)
    if hi is not None:
        amp *= np.exp(-((r / hi) ** 2))
    spec = amp * np.exp(1j * rng.uniform(0, TAU, (n, n)))
    out = np.real(np.fft.ifft2(spec))
    return (out - out.mean()) / (out.std() + 1e-9)


def blur(a, sigma):
    """Desenfoque gaussiano periódico por FFT."""
    n = a.shape[0]
    f = np.fft.fftfreq(n)
    fx, fy = np.meshgrid(f, f)
    g = np.exp(-2 * (np.pi * sigma) ** 2 * (fx**2 + fy**2))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def normal_map(h, strength):
    """Altura (en píxeles) -> normal tangente OpenGL (verde hacia arriba)."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    nx, ny, nz = -dx, dy, np.ones_like(h)  # imagen con Y hacia abajo -> OpenGL invierte dy
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    rgb = np.stack([nx / ln, ny / ln, nz / ln], -1) * 0.5 + 0.5
    return to8(rgb)


def to8(a):
    return np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8)


def lerp(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return a + (np.asarray(b) - a) * t


def shade(h, sun=(0.55, -0.45, 0.70), strength=1.0):
    """Sombreado suave de la altura para dar volumen al color (como un horneado de AO/luz)."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    nz = 1 / np.sqrt(dx * dx + dy * dy + 1)
    d = (-dx * sun[0] + dy * sun[1] + sun[2]) * nz / np.linalg.norm(sun)
    return np.clip(d / (sun[2] / np.linalg.norm(sun)), 0, 1.6)


def strokes(img_rgb, img_h, items, width):
    """Dibuja trazos repitiendo en los bordes para que la textura no tenga costuras."""
    dc, dh = ImageDraw.Draw(img_rgb), ImageDraw.Draw(img_h)
    for x0, y0, x1, y1, col, hv in items:
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                xa, ya, xb, yb = x0 + ox, y0 + oy, x1 + ox, y1 + oy
                if max(xa, xb) < -4 or min(xa, xb) > N + 4 or max(ya, yb) < -4 or min(ya, yb) > N + 4:
                    continue
                dc.line((xa, ya, xb, yb), fill=col, width=width)
                dh.line((xa, ya, xb, yb), fill=hv, width=width)


def voronoi_edges(rng, n_cells, jitter_warp):
    """Distancia al borde de celda (F2-F1) de un Voronoi periódico: grietas de tierra seca."""
    pts = rng.uniform(0, 1, (n_cells, 2))
    y, x = np.mgrid[0:N, 0:N] / N
    x = x + jitter_warp[0]
    y = y + jitter_warp[1]
    f1 = np.full((N, N), 9.0)
    f2 = np.full((N, N), 9.0)
    for px, py in pts:
        dx = np.abs(x - px) % 1
        dx = np.minimum(dx, 1 - dx)
        dy = np.abs(y - py) % 1
        dy = np.minimum(dy, 1 - dy)
        d = np.sqrt(dx * dx + dy * dy)
        f2 = np.where(d < f1, f1, np.minimum(f2, d))
        f1 = np.minimum(f1, d)
    return (f2 - f1) * np.sqrt(n_cells)


# --- arena con ondas de viento -------------------------------------------------------------------


def sand(rng):
    y, x = np.mgrid[0:N, 0:N] / N
    warp = noise(rng, N, 2.6, lo=1, hi=12)
    warp2 = noise(rng, N, 2.2, lo=2, hi=30)
    h = np.zeros((N, N))
    # Tres familias de ondas (números enteros de ondas por baldosa para que se repita):
    # la principal casi perpendicular al viento, y dos más finas que se cruzan y se bifurcan.
    for (kx, ky), amp, wa in (((2, 16), 1.0, 0.55), ((-3, 23), 0.35, 0.45), ((4, 37), 0.15, 0.35)):
        phase = (kx * x + ky * y) + wa * warp + 0.35 * wa * warp2
        t = phase % 1.0
        # Perfil asimétrico de onda eólica: subida suave a barlovento, caída corta a sotavento.
        prof = np.where(t < 0.78, t / 0.78, 1 - (t - 0.78) / 0.22)
        prof = prof**1.4
        # La onda se desvanece en manchas (arena removida), como en dunas reales.
        fade = np.clip(0.75 + 0.45 * noise(rng, N, 2.4, lo=1, hi=8), 0.15, 1.0)
        h += amp * prof * fade
    h = blur(h, 1.2)
    big = noise(rng, N, 3.0, lo=1, hi=4)  # ondulación grande muy suave
    grain = noise(rng, N, 0.0, lo=1)  # grano de arena
    h_tot = h * 9.0 + big * 3.0 + grain * 0.35

    # Color: arena clara de California, con tonos cálidos, crestas más claras y valles algo más oscuros.
    base = np.array([0.82, 0.70, 0.53])
    warm = np.array([0.80, 0.64, 0.45])
    pale = np.array([0.91, 0.84, 0.70])
    tint = noise(rng, N, 2.0, lo=2, hi=30)
    col = lerp(np.broadcast_to(base, (N, N, 3)), warm, np.clip(0.5 + 0.35 * tint, 0, 1))
    hn = (h - h.min()) / (h.max() - h.min())
    col = lerp(col, pale, np.clip((hn - 0.55) * 1.2, 0, 0.45))
    col *= (0.86 + 0.14 * shade(h_tot, strength=0.55))[..., None]
    # Granos sueltos oscuros y claros (minerales).
    g = rng.uniform(0, 1, (N, N))
    col = np.where((g > 0.992)[..., None], col * 0.55, col)
    col = np.where((g < 0.006)[..., None], np.minimum(col * 1.25, 1), col)
    col *= (1 + 0.035 * grain)[..., None]

    rough = np.clip(0.88 - 0.06 * hn + 0.03 * grain, 0, 1)
    return to8(col), normal_map(h_tot, 0.9), to8(rough)


# --- arena de playa (pisoteada, clara) y arena mojada de la orilla -------------------------------


def _divots(rng, h, count, size, depth, rim):
    """Hoyos de pisadas y removido: cuenco hundido con un reborde de arena alrededor (periódico)."""
    R = int(size[1] * 1.6) + 2
    yy, xx = np.mgrid[-R : R + 1, -R : R + 1]
    for _ in range(count):
        x, y = rng.integers(0, N, 2)
        r = rng.uniform(*size)
        e = rng.uniform(0.45, 0.9)
        a = rng.uniform(0, np.pi)
        u = (xx * np.cos(a) + yy * np.sin(a)) / r
        v = (-xx * np.sin(a) + yy * np.cos(a)) / (r * e)
        d2 = u * u + v * v
        bowl = -np.clip(1 - d2, 0, 1) ** 1.5 * depth * rng.uniform(0.5, 1.2)
        ring = np.exp(-((np.sqrt(d2) - 1.15) ** 2) / 0.06) * rim * rng.uniform(0.5, 1.2)
        h[(yy + y) % N, (xx + x) % N] += bowl + ring


def beach(rng, wet=False):
    h = noise(rng, N, 2.2, lo=2, hi=40) * 1.2  # montículos suaves
    if not wet:
        _divots(rng, h, 420, (22, 50), 4.5, 1.8)  # pisadas grandes y removido
        _divots(rng, h, 1600, (6, 14), 1.4, 0.6)  # marcas pequeñas
        h = blur(h, 1.4)
    else:
        _divots(rng, h, 120, (12, 22), 1.0, 0.3)  # pocas pisadas, lisas
        h = blur(h, 2.5) * 0.6
    grain = noise(rng, N, 0.0, lo=1)
    h_tot = h + grain * 0.3
    if wet:
        base, var = np.array([0.76, 0.70, 0.60]), np.array([0.70, 0.64, 0.54])
    else:
        base, var = np.array([0.93, 0.89, 0.81]), np.array([0.86, 0.80, 0.70])
    tint = noise(rng, N, 2.0, lo=3, hi=40)
    col = lerp(np.broadcast_to(base, (N, N, 3)), var, np.clip(0.5 + 0.35 * tint, 0, 1))
    # Dentro de los hoyos la arena es algo más oscura (sombra y arena de debajo).
    col *= (1 + np.clip(h, -3, 1) * 0.025)[..., None]
    col *= (0.84 + 0.17 * shade(h_tot, strength=0.6))[..., None]
    g = rng.uniform(0, 1, (N, N))
    col = np.where((g > 0.993)[..., None], col * 0.6, col)  # granos oscuros
    if not wet:  # trocitos de concha blancos y alguna ramita seca
        img = Image.fromarray(to8(col))
        dc = ImageDraw.Draw(img)
        for _ in range(260):
            x, y = rng.uniform(0, N, 2)
            r = rng.uniform(1, 2.6)
            c = tuple(int(v) for v in np.array([250, 246, 236]) * rng.uniform(0.85, 1.0))
            for ox in (-N, 0, N):
                for oy in (-N, 0, N):
                    dc.ellipse((x - r + ox, y - r * 0.7 + oy, x + r + ox, y + r * 0.7 + oy), fill=c)
        for _ in range(40):
            x, y = rng.uniform(0, N, 2)
            ang, ln = rng.uniform(0, TAU), rng.uniform(5, 14)
            for ox in (-N, 0, N):
                for oy in (-N, 0, N):
                    dc.line((x + ox, y + oy, x + ox + np.cos(ang) * ln, y + oy + np.sin(ang) * ln), fill=(95, 75, 50), width=2)
        col = np.asarray(img).astype(np.float32) / 255
    rough = np.full((N, N), 0.35 if wet else 0.9) + 0.04 * grain
    return to8(col), normal_map(h_tot, 0.9 if not wet else 0.6), to8(np.clip(rough, 0, 1))


# --- césped (visto desde arriba: briznas de distintos verdes con algo de paja) -------------------

GRASS = {
    # Verde de parque, con manchas de paja.
    "parque": dict(
        green=[[0.20, 0.36, 0.10], [0.26, 0.44, 0.12], [0.33, 0.50, 0.16], [0.17, 0.30, 0.09]],
        dry=[[0.55, 0.50, 0.26], [0.62, 0.56, 0.32], [0.45, 0.43, 0.22]],
        p_dry=0.14, length=(6, 16), blades=26000, layers=6, flowers=0, clover=0,
    ),
    # Césped seco de California en verano: oliva y paja, tierra asomando.
    "california": dict(
        green=[[0.30, 0.36, 0.14], [0.36, 0.40, 0.17], [0.27, 0.31, 0.12]],
        dry=[[0.66, 0.58, 0.34], [0.72, 0.64, 0.40], [0.56, 0.48, 0.27], [0.62, 0.52, 0.30]],
        p_dry=0.55, length=(7, 18), blades=19000, layers=5, flowers=0, clover=0,
    ),
    # Césped cortado de jardín: corto, denso y uniforme.
    "jardin": dict(
        green=[[0.24, 0.44, 0.12], [0.29, 0.50, 0.15], [0.21, 0.40, 0.11], [0.33, 0.54, 0.18]],
        dry=[[0.45, 0.50, 0.22]],
        p_dry=0.05, length=(3, 7), blades=42000, layers=6, flowers=0, clover=0,
    ),
    # Pradera salvaje: hierba alta, tréboles y florecillas blancas y amarillas.
    "salvaje": dict(
        green=[[0.20, 0.34, 0.10], [0.28, 0.42, 0.13], [0.36, 0.46, 0.17], [0.16, 0.27, 0.08]],
        dry=[[0.58, 0.52, 0.30], [0.50, 0.45, 0.25]],
        p_dry=0.18, length=(9, 24), blades=20000, layers=6, flowers=900, clover=300,
    ),
    # Suelo de pradera (debajo de la hierba 3D): verde amarillento con flores amarillas.
    "pradera": dict(
        green=[[0.34, 0.46, 0.12], [0.42, 0.52, 0.15], [0.30, 0.40, 0.10], [0.48, 0.56, 0.18]],
        dry=[[0.60, 0.56, 0.28], [0.52, 0.50, 0.24]],
        p_dry=0.12, length=(8, 20), blades=22000, layers=6, flowers=700, clover=120,
        flower_colors=[(240, 205, 40), (250, 215, 60), (235, 190, 30)],
    ),
    # Césped de barrio al sol (como la referencia de GTA 6): corto, verde lima, algo irregular.
    "barrio": dict(
        green=[[0.40, 0.55, 0.12], [0.46, 0.60, 0.16], [0.34, 0.50, 0.10], [0.52, 0.62, 0.20]],
        dry=[[0.62, 0.60, 0.30], [0.55, 0.52, 0.26]],
        p_dry=0.16, length=(4, 10), blades=34000, layers=6, flowers=0, clover=220,
    ),
}


def grass(rng, style="parque"):
    cfg = GRASS[style]
    soil = noise(rng, N, 1.6, lo=1)
    base_h = blur(soil, 2) * 0.5
    soil_col = lerp(
        np.broadcast_to(np.array([0.22, 0.17, 0.10]), (N, N, 3)), [0.30, 0.24, 0.15], np.clip(0.5 + 0.3 * soil, 0, 1)
    )
    img = Image.fromarray(to8(soil_col))
    himg = Image.fromarray(np.clip(40 + base_h * 10, 0, 255).astype(np.uint8))
    patch = noise(rng, N, 2.0, lo=4, hi=24)  # manchas más secas / más verdes
    dry = noise(rng, N, 1.4, lo=6, hi=60)
    green, dryp = np.array(cfg["green"]), np.array(cfg["dry"])
    layers = cfg["layers"]
    for layer in range(layers):  # capas: las de arriba más claras (les da el sol)
        n_blades = cfg["blades"]
        xs = rng.uniform(0, N, n_blades)
        ys = rng.uniform(0, N, n_blades)
        ix, iy = xs.astype(int) % N, ys.astype(int) % N
        ang = rng.uniform(0, TAU, n_blades)
        ln = rng.uniform(*cfg["length"], n_blades) * (0.7 + 0.6 * layer / layers)
        light = 0.62 + 0.54 * layer / layers
        p_dry = np.clip(cfg["p_dry"] + 0.10 * patch[iy, ix] + 0.06 * dry[iy, ix], 0, 0.9)
        is_dry = rng.uniform(0, 1, n_blades) < p_dry
        pick_g = green[rng.integers(len(green), size=n_blades)]
        pick_d = dryp[rng.integers(len(dryp), size=n_blades)]
        cols = np.where(is_dry[:, None], pick_d, pick_g) * light * rng.uniform(0.85, 1.15, (n_blades, 1))
        cols = np.clip(cols * 255, 0, 255).astype(int)
        x1 = xs + np.cos(ang) * ln
        y1 = ys + np.sin(ang) * ln
        hv = (70 + layer * 180 / layers + rng.uniform(0, 20, n_blades)).astype(int)
        items = [(xs[i], ys[i], x1[i], y1[i], tuple(cols[i]), int(hv[i])) for i in range(n_blades)]
        strokes(img, himg, items, 2)
        if layer == layers - 2 and cfg["clover"]:  # matas de trébol (hojitas redondas)
            dc, dh = ImageDraw.Draw(img), ImageDraw.Draw(himg)
            for _ in range(cfg["clover"]):
                cx, cy = rng.uniform(0, N, 2)
                for _k in range(rng.integers(4, 10)):
                    lx, ly = cx + rng.normal(0, 9), cy + rng.normal(0, 9)
                    g = rng.uniform(0.8, 1.1)
                    c = (int(70 * g), int(125 * g), int(40 * g))
                    for j in range(3):
                        a = j * TAU / 3 + rng.uniform(0, 1)
                        px, py = lx + np.cos(a) * 2.6, ly + np.sin(a) * 2.6
                        for ox in (-N, 0, N):
                            for oy in (-N, 0, N):
                                box = (px - 2.6 + ox, py - 2.6 + oy, px + 2.6 + ox, py + 2.6 + oy)
                                dc.ellipse(box, fill=c)
                                dh.ellipse(box, fill=200)
    if cfg["flowers"]:  # florecillas por encima de todo
        dc, dh = ImageDraw.Draw(img), ImageDraw.Draw(himg)
        for _ in range(cfg["flowers"]):
            x, y = rng.uniform(0, N, 2)
            fc = cfg.get("flower_colors")
            c = fc[rng.integers(len(fc))] if fc else ((245, 240, 225) if rng.uniform() < 0.6 else (238, 200, 50))
            r = rng.uniform(1.8, 3.2)
            for ox in (-N, 0, N):
                for oy in (-N, 0, N):
                    dc.ellipse((x - r + ox, y - r + oy, x + r + ox, y + r + oy), fill=c)
                    dc.ellipse((x - 0.8 + ox, y - 0.8 + oy, x + 0.8 + ox, y + 0.8 + oy), fill=(225, 170, 40))
                    dh.ellipse((x - r + ox, y - r + oy, x + r + ox, y + r + oy), fill=255)
    col = np.asarray(img).astype(np.float32) / 255
    h = np.asarray(himg.filter(ImageFilter.GaussianBlur(0.8))).astype(np.float32) / 255 * 6
    col *= (0.80 + 0.22 * shade(h, strength=0.8))[..., None]
    rough = np.clip(0.78 + 0.12 * (1 - h / 6), 0, 1)
    return to8(col), normal_map(h, 1.3), to8(rough)


# --- tierra --------------------------------------------------------------------------------------

DIRT = {
    # Tierra seca agrietada con piedrecitas.
    "agrietada": dict(base=[0.47, 0.37, 0.26], light=[0.60, 0.49, 0.35], cracks=38, pebbles=650, size=(1.5, 4.5),
                      stone=[0.55, 0.50, 0.44], gravel=0, litter=0, clods=4.0),
    # Tierra rojiza de las colinas de California, suelta, sin grietas.
    "colina": dict(base=[0.55, 0.36, 0.24], light=[0.68, 0.48, 0.33], cracks=0, pebbles=420, size=(1.5, 5.0),
                   stone=[0.62, 0.55, 0.48], gravel=0, litter=0, clods=5.0),
    # Camino de tierra con grava: muchas piedrecitas claras.
    "grava": dict(base=[0.52, 0.45, 0.36], light=[0.63, 0.56, 0.46], cracks=0, pebbles=300, size=(2.0, 6.0),
                  stone=[0.60, 0.57, 0.52], gravel=5200, litter=0, clods=1.5),
    # Tierra oscura de jardín con hojas secas y ramitas.
    "bosque": dict(base=[0.24, 0.18, 0.12], light=[0.33, 0.25, 0.17], cracks=0, pebbles=160, size=(1.5, 4.0),
                   stone=[0.45, 0.42, 0.38], gravel=0, litter=900, clods=3.0),
}


def _stones(rng, hp, cp, count, size, stone, big_chance=0.1):
    """Piedras con volumen (cúpulas de altura) y color de roca variado."""
    yy, xx = np.mgrid[-14:15, -14:15]
    for _ in range(count):
        x, y = rng.integers(0, N, 2)
        r = rng.uniform(*size) * (1 if rng.uniform() > big_chance else 1.8)
        r = min(r, 13)
        e = rng.uniform(0.6, 1.0)
        a = rng.uniform(0, np.pi)
        u = (xx * np.cos(a) + yy * np.sin(a)) / r
        v = (-xx * np.sin(a) + yy * np.cos(a)) / (r * e)
        d = np.clip(1 - (u * u + v * v), 0, 1)
        dome = np.sqrt(d) * r * 0.9
        gcol = np.array(stone) * rng.uniform(0.7, 1.25) * rng.uniform(0.94, 1.06, 3)
        iy, ix = (yy + y) % N, (xx + x) % N
        m = dome > hp[iy, ix]
        hp[iy[m], ix[m]] = dome[m]
        cp[iy[m], ix[m]] = gcol


def dirt(rng, style="agrietada"):
    cfg = DIRT[style]
    lump = noise(rng, N, 1.9, lo=3)
    clods = blur(np.maximum(noise(rng, N, 0.6, lo=8), 1.4) - 1.4, 1.5)  # terrones
    h = lump * 1.4 + clods * cfg["clods"] + noise(rng, N, 0.2, lo=1) * 0.5
    col = lerp(
        np.broadcast_to(np.array(cfg["base"]), (N, N, 3)),
        cfg["light"],
        np.clip(0.5 + 0.25 * noise(rng, N, 2.0, lo=3, hi=40), 0, 1),
    )
    if cfg["cracks"]:
        w = (noise(rng, N, 2.4, lo=1, hi=16) * 0.015, noise(rng, N, 2.4, lo=1, hi=16) * 0.015)
        edges = voronoi_edges(rng, cfg["cracks"], w)
        cracks = np.clip(1 - edges / 0.035, 0, 1) ** 1.5  # 1 en la grieta, finas
        cracks *= np.clip(0.3 + 0.8 * noise(rng, N, 2.2, lo=1, hi=8), 0, 1)  # grietas que se cortan
        h -= cracks * 3.0
        col = lerp(col, np.array(cfg["base"]) * 0.6, cracks * 0.7)
    g = rng.uniform(0, 1, (N, N))
    col = np.where((g > 0.985)[..., None], col * 0.6, col)
    col *= (1 + 0.06 * noise(rng, N, 0.3, lo=1))[..., None]
    if cfg["litter"]:  # hojas secas (elipses planas) y ramitas
        img = Image.fromarray(to8(col))
        himg = Image.fromarray(np.clip(128 + h * 6, 0, 255).astype(np.uint8))
        leaves = [(0.55, 0.38, 0.18), (0.48, 0.30, 0.14), (0.62, 0.48, 0.25), (0.36, 0.25, 0.12)]
        for _ in range(cfg["litter"]):
            x, y = rng.uniform(0, N, 2)
            ln, wd, a = rng.uniform(5, 13), rng.uniform(2.5, 5), rng.uniform(0, np.pi)
            c = tuple(int(v * 255 * rng.uniform(0.8, 1.15)) for v in leaves[rng.integers(4)])
            leaf = Image.new("L", (32, 32), 0)
            ImageDraw.Draw(leaf).ellipse((16 - ln, 16 - wd, 16 + ln, 16 + wd), fill=255)
            leaf = leaf.rotate(np.degrees(a))
            for ox in (-N, 0, N):
                for oy in (-N, 0, N):
                    pos = (int(x - 16 + ox), int(y - 16 + oy))
                    img.paste(c, pos, leaf)
                    himg.paste(int(150 + rng.uniform(0, 60)), pos, leaf)
        dc, dh = ImageDraw.Draw(img), ImageDraw.Draw(himg)
        for _ in range(140):
            x, y = rng.uniform(0, N, 2)
            a, ln = rng.uniform(0, TAU), rng.uniform(10, 30)
            items = (x, y, x + np.cos(a) * ln, y + np.sin(a) * ln)
            for ox in (-N, 0, N):
                for oy in (-N, 0, N):
                    q = (items[0] + ox, items[1] + oy, items[2] + ox, items[3] + oy)
                    dc.line(q, fill=(70, 50, 32), width=2)
                    dh.line(q, fill=220, width=2)
        col = np.asarray(img).astype(np.float32) / 255
        h = (np.asarray(himg).astype(np.float32) - 128) / 6
    hp = np.zeros((N, N))
    cp = np.zeros((N, N, 3))
    if cfg["gravel"]:
        _stones(rng, hp, cp, cfg["gravel"], (1.0, 2.6), cfg["stone"], big_chance=0.02)
    _stones(rng, hp, cp, cfg["pebbles"], cfg["size"], cfg["stone"])
    stone = hp > 0
    col = np.where(stone[..., None], cp, col)
    h = h + hp
    col *= (0.75 + 0.28 * shade(h, strength=0.7))[..., None]
    rough = np.clip(0.93 - 0.2 * stone, 0, 1)
    return to8(col), normal_map(h, 0.9), to8(rough)


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    seed = int(sys.argv[2]) if len(sys.argv) > 2 else 7
    out.mkdir(parents=True, exist_ok=True)
    jobs = [("sand", sand), ("beach", beach), ("beach_wet", lambda r: beach(r, wet=True))]
    jobs += [(f"grass_{k}", lambda r, k=k: grass(r, k)) for k in GRASS]
    jobs += [(f"dirt_{k}", lambda r, k=k: dirt(r, k)) for k in DIRT]
    only = sys.argv[3:]  # opcional: solo estos nombres
    for name, fn in jobs:
        if only and name not in only:
            continue
        c, n, r = fn(np.random.default_rng(seed))
        Image.fromarray(c).save(out / f"lacity_{name}_color.png")
        Image.fromarray(n).save(out / f"lacity_{name}_normal.png")
        Image.fromarray(r).save(out / f"lacity_{name}_rough.png")
        print("ok", name)


if __name__ == "__main__":
    main()
