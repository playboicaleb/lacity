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


# --- césped (visto desde arriba: briznas de distintos verdes con algo de paja) -------------------


def grass(rng):
    soil = noise(rng, N, 1.6, lo=1)
    base_h = blur(soil, 2) * 0.5
    soil_col = lerp(
        np.broadcast_to(np.array([0.22, 0.17, 0.10]), (N, N, 3)), [0.30, 0.24, 0.15], np.clip(0.5 + 0.3 * soil, 0, 1)
    )
    img = Image.fromarray(to8(soil_col))
    himg = Image.fromarray(np.clip(40 + base_h * 10, 0, 255).astype(np.uint8))
    patch = noise(rng, N, 2.0, lo=4, hi=24)  # manchas más secas / más verdes
    dry = noise(rng, N, 1.4, lo=6, hi=60)
    palette_green = np.array([[0.20, 0.36, 0.10], [0.26, 0.44, 0.12], [0.33, 0.50, 0.16], [0.17, 0.30, 0.09]])
    palette_dry = np.array([[0.55, 0.50, 0.26], [0.62, 0.56, 0.32], [0.45, 0.43, 0.22]])
    for layer in range(6):  # capas: las de arriba más claras (les da el sol)
        n_blades = 26000
        xs = rng.uniform(0, N, n_blades)
        ys = rng.uniform(0, N, n_blades)
        ix, iy = xs.astype(int) % N, ys.astype(int) % N
        ang = rng.uniform(0, TAU, n_blades)
        ln = rng.uniform(6, 16, n_blades) * (0.7 + 0.12 * layer)
        items = []
        light = 0.62 + 0.09 * layer
        for i in range(n_blades):
            p_dry = np.clip(0.14 + 0.10 * patch[iy[i], ix[i]] + 0.06 * dry[iy[i], ix[i]], 0, 0.5)
            pal = palette_dry if rng.uniform() < p_dry else palette_green
            c = pal[rng.integers(len(pal))] * light * rng.uniform(0.85, 1.15)
            c = tuple(int(v) for v in np.clip(c * 255, 0, 255))
            x1 = xs[i] + np.cos(ang[i]) * ln[i]
            y1 = ys[i] + np.sin(ang[i]) * ln[i]
            hv = int(70 + layer * 30 + rng.uniform(0, 20))
            items.append((xs[i], ys[i], x1, y1, c, hv))
        strokes(img, himg, items, 2)
    col = np.asarray(img).astype(np.float32) / 255
    h = np.asarray(himg.filter(ImageFilter.GaussianBlur(0.8))).astype(np.float32) / 255 * 6
    col *= (0.80 + 0.22 * shade(h, strength=0.8))[..., None]
    rough = np.clip(0.78 + 0.12 * (1 - h / 6), 0, 1)
    return to8(col), normal_map(h, 1.3), to8(rough)


# --- tierra seca con grietas y piedrecitas -------------------------------------------------------


def dirt(rng):
    w = (noise(rng, N, 2.4, lo=1, hi=16) * 0.015, noise(rng, N, 2.4, lo=1, hi=16) * 0.015)
    edges = voronoi_edges(rng, 38, w)
    cracks = np.clip(1 - edges / 0.035, 0, 1) ** 1.5  # 1 en la grieta, finas
    cracks *= np.clip(0.3 + 0.8 * noise(rng, N, 2.2, lo=1, hi=8), 0, 1)  # grietas que se cortan
    lump = noise(rng, N, 1.9, lo=3)
    clods = blur(np.maximum(noise(rng, N, 0.6, lo=8), 1.4) - 1.4, 1.5)  # terrones
    h = lump * 1.4 - cracks * 3.0 + clods * 4 + noise(rng, N, 0.2, lo=1) * 0.5
    col = lerp(
        np.broadcast_to(np.array([0.47, 0.37, 0.26]), (N, N, 3)),
        [0.60, 0.49, 0.35],
        np.clip(0.5 + 0.25 * noise(rng, N, 2.0, lo=3, hi=40), 0, 1),
    )
    col = lerp(col, [0.28, 0.21, 0.14], cracks * 0.7)
    g = rng.uniform(0, 1, (N, N))
    col = np.where((g > 0.985)[..., None], col * 0.6, col)
    col *= (1 + 0.06 * noise(rng, N, 0.3, lo=1))[..., None]
    # Piedrecitas con volumen (cúpulas de altura, color de roca variado)
    hp = np.zeros((N, N))
    cp = np.zeros((N, N, 3))
    yy, xx = np.mgrid[-12:13, -12:13]
    for _ in range(650):
        x, y = rng.integers(0, N, 2)
        r = rng.uniform(1.5, 4.5) * (1 if rng.uniform() > 0.1 else 2.0)
        e = rng.uniform(0.6, 1.0)
        a = rng.uniform(0, np.pi)
        u = (xx * np.cos(a) + yy * np.sin(a)) / r
        v = (-xx * np.sin(a) + yy * np.cos(a)) / (r * e)
        d = np.clip(1 - (u * u + v * v), 0, 1)
        dome = np.sqrt(d) * r * 0.9
        gcol = np.array([0.55, 0.50, 0.44]) * rng.uniform(0.7, 1.25)
        iy, ix = (yy + y) % N, (xx + x) % N
        m = dome > hp[iy, ix]
        hp[iy[m], ix[m]] = dome[m]
        cp[iy[m], ix[m]] = gcol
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
    for name, fn in (("sand", sand), ("grass", grass), ("dirt", dirt)):
        c, n, r = fn(np.random.default_rng(seed))
        Image.fromarray(c).save(out / f"lacity_{name}_color.png")
        Image.fromarray(n).save(out / f"lacity_{name}_normal.png")
        Image.fromarray(r).save(out / f"lacity_{name}_rough.png")
        print("ok", name)


if __name__ == "__main__":
    main()
