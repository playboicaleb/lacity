#!/usr/bin/env python3
"""Texturas PBR propias de la calle (asfalto, hormigón, pintura, acera), hechas por código.

Mismo método que tools/terrain/procedural.py (arena y césped): nada descargado.
Cada material sale en 1024x1024, sin costuras: <nombre>_color.png, _normal.png (OpenGL) y _rough.png.

Modelos de calle (Caleb elige):
  nuevo    asfalto negro-gris recién echado, árido fino, pintura nítida
  gastado  asfalto de California oxidado al sol: árido a la vista, grietas selladas con brea
  costero  asfalto muy claro, blanqueado y con polvo de arena junto al mar
  hormigon losas de hormigón con juntas, como las autopistas de Los Ángeles

Uso: python3 tools/calles/texturas.py <carpeta_salida> [semilla]
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "terrain"))
from procedural import N, blur, noise, normal_map, shade, to8  # noqa: E402


def save(out, name, color, height, rough, strength):
    Image.fromarray(to8(np.clip(color, 0, 1))).save(out / f"{name}_color.png")
    Image.fromarray(normal_map(height, strength)).save(out / f"{name}_normal.png")
    Image.fromarray(to8(np.clip(rough, 0, 1))).save(out / f"{name}_rough.png")


def wrap_draw(draw_fn, x, y, r):
    """Llama draw_fn(x, y) también en las copias del otro lado si toca un borde (sin costuras)."""
    for ox in (-N, 0, N):
        if not (-r <= x + ox <= N + r):
            continue
        for oy in (-N, 0, N):
            if -r <= y + oy <= N + r:
                draw_fn(x + ox, y + oy)


def aggregate(rng, count, rmin, rmax, palette):
    """Piedrecitas del árido: altura (0-1) y color (RGB 0-1) de cada piedra, dibujadas en capas."""
    h = Image.new("L", (N, N), 0)
    c = Image.new("RGB", (N, N), (0, 0, 0))
    m = Image.new("L", (N, N), 0)
    dh, dc, dm = ImageDraw.Draw(h), ImageDraw.Draw(c), ImageDraw.Draw(m)
    pal = np.asarray(palette, float)
    for _ in range(count):
        r = rmin + (rmax - rmin) * rng.random() ** 2.2
        rx, ry = r * rng.uniform(0.7, 1.3), r * rng.uniform(0.7, 1.3)
        x, y = rng.uniform(0, N, 2)
        col = pal[rng.integers(len(pal))] * rng.uniform(0.8, 1.15)
        col8 = tuple(int(v) for v in np.clip(col * 255, 0, 255))
        hv = int(120 + 135 * rng.random())

        def one(px, py, rx=rx, ry=ry, col8=col8, hv=hv):
            box = (px - rx, py - ry, px + rx, py + ry)
            dh.ellipse(box, fill=hv)
            dc.ellipse(box, fill=col8)
            dm.ellipse(box, fill=255)

        wrap_draw(one, x, y, rmax * 1.4)
    hh = np.asarray(h, float) / 255
    hh = blur(hh, 0.9)  # cantos redondeados
    return hh, np.asarray(c, float) / 255, np.asarray(m, float) / 255


def cracks(rng, count, length, width, wiggle=0.35):
    """Grietas largas y quebradas (paseo aleatorio), repetidas en los bordes. Devuelve máscara 0-1."""
    img = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(img)
    for _ in range(count):
        x, y = rng.uniform(0, N, 2)
        a = rng.uniform(0, 2 * np.pi)
        pts = [(x, y)]
        for _ in range(length):
            a += rng.normal(0, wiggle)
            step = rng.uniform(6, 14)
            x, y = x + np.cos(a) * step, y + np.sin(a) * step
            pts.append((x, y))
            if rng.random() < 0.03:  # rama
                b = a + rng.choice([-1, 1]) * rng.uniform(0.6, 1.3)
                bx, by = x, y
                branch = [(bx, by)]
                for _ in range(rng.integers(4, 12)):
                    b += rng.normal(0, wiggle)
                    bx, by = bx + np.cos(b) * 8, by + np.sin(b) * 8
                    branch.append((bx, by))
                for ox in (-N, 0, N):
                    for oy in (-N, 0, N):
                        d.line([(p[0] + ox, p[1] + oy) for p in branch], fill=200, width=max(1, width - 2))
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                d.line([(p[0] + ox, p[1] + oy) for p in pts], fill=255, width=width, joint="curve")
    return blur(np.asarray(img, float) / 255, 1.2)


# --- asfaltos -----------------------------------------------------------------------------------

ASPHALT = {
    # binder = color de la brea, stones = paleta del árido, expose = cuánto árido asoma (0-1).
    # Las grietas grandes y los parches NO van en la tesela (se repetirían cada pocos studs): los pone
    # el sistema de desgaste (piezas Wear de Config/Asphalt). Aquí solo hay microgrietas.
    "nuevo": dict(
        binder=(0.30, 0.30, 0.305),
        stones=[(0.40, 0.40, 0.40), (0.35, 0.35, 0.36), (0.45, 0.44, 0.43)],
        expose=0.30,
        mottle=0.025,
        stones_n=70000,
        size=(0.9, 3.2),
        rough=0.74,
        cracks=0,
        dust=0.0,
        strength=1.2,
    ),
    "gastado": dict(
        binder=(0.40, 0.395, 0.39),
        stones=[(0.58, 0.565, 0.54), (0.50, 0.49, 0.47), (0.64, 0.62, 0.58), (0.47, 0.44, 0.41)],
        expose=0.62,
        mottle=0.05,
        stones_n=70000,
        size=(1.0, 3.8),
        rough=0.90,
        cracks=3,
        dust=0.04,
        strength=1.8,
    ),
    "costero": dict(
        binder=(0.50, 0.49, 0.47),
        stones=[(0.68, 0.66, 0.62), (0.60, 0.58, 0.55), (0.73, 0.70, 0.64)],
        expose=0.70,
        mottle=0.06,
        stones_n=70000,
        size=(1.0, 3.6),
        rough=0.94,
        cracks=5,
        dust=0.16,
        strength=1.6,
    ),
}


def asphalt(rng, p):
    hs, cs, ms = aggregate(rng, p["stones_n"], *p["size"], p["stones"])
    fine = noise(rng, N, 0.4, lo=180)  # grano de la arena del aglomerado
    big = noise(rng, N, 2.2, lo=1, hi=8)  # manchas grandes (tono), suaves para que no se note el mosaico
    mid = noise(rng, N, 1.6, lo=6, hi=60)
    binder = np.asarray(p["binder"])[None, None, :] * (1 + 0.06 * fine[..., None])
    # el árido asoma más donde el betún se gastó (zonas al azar)
    wear = np.clip(p["expose"] + 0.07 * mid + 0.06 * noise(rng, N, 0.8, lo=40, hi=200), 0, 1)
    vis = (ms * wear)[..., None]
    color = binder * (1 - vis) + cs * vis
    height = hs * (0.4 + 0.8 * wear) + 0.05 * fine
    # poros entre piedras: más oscuros
    pores = np.clip(-noise(rng, N, 0.2, lo=200) - 1.4, 0, 1)
    color *= (1 - 0.35 * pores)[..., None]
    height -= 0.4 * pores
    color *= (1 + p["mottle"] * big + 0.04 * mid)[..., None]
    rough = np.full((N, N), p["rough"]) - 0.08 * (1 - vis[..., 0]) + 0.03 * fine
    # microgrietas abiertas (finas, oscuras y algo hundidas)
    if p["cracks"]:
        cm = cracks(rng, p["cracks"], 45, 2, 0.45)
        color *= (1 - 0.35 * cm)[..., None]
        height -= 1.0 * cm
    if p["dust"]:
        dmask = np.clip(0.5 + 0.6 * noise(rng, N, 1.8, lo=2, hi=20), 0, 1) * p["dust"]
        sand = np.array([0.80, 0.74, 0.62])
        color = color * (1 - dmask[..., None]) + sand * dmask[..., None]
    color *= shade(height, strength=1.5)[..., None] ** 0.25
    return color, height, rough, p["strength"]


def concrete(rng, joints=True, tone=(0.70, 0.69, 0.66), stains=0.12, broom=True):
    """Hormigón: cepillado transversal, poros, manchas y junta en un borde (la losa = una tesela)."""
    y, x = np.mgrid[0:N, 0:N] / N
    fine = noise(rng, N, 0.3, lo=150)
    mid = noise(rng, N, 1.5, lo=3, hi=50)
    big = noise(rng, N, 2.2, lo=1, hi=6)
    broomed = np.zeros((N, N))
    if broom:  # estrías del cepillo, transversales a la marcha (varían a lo largo de y)
        col = noise(rng, N, 0.5, lo=30)[:, :1]
        broomed = np.repeat(col, N, 1) * (0.7 + 0.3 * fine) * 0.6
    _, cs, ms = aggregate(rng, 9000, 0.8, 2.4, [(0.6, 0.58, 0.55), (0.75, 0.73, 0.70)])
    color = np.asarray(tone)[None, None, :] * (1 + 0.04 * fine + 0.025 * mid + 0.02 * big)[..., None]
    color = color * (1 - 0.25 * ms[..., None]) + cs * 0.25 * ms[..., None]
    height = 0.25 * fine + 0.3 * broomed + 0.2 * mid
    pores = np.clip(-noise(rng, N, 0.1, lo=250) - 2.0, 0, 1)
    color *= (1 - 0.4 * pores)[..., None]
    height -= 0.8 * pores
    st = np.clip(noise(rng, N, 2.0, lo=2, hi=24) - 0.6, 0, 1) * stains
    color *= (1 - st)[..., None]
    rough = 0.88 + 0.05 * fine - 0.1 * st
    if joints:  # junta serrada en el borde de la tesela (x=0 y y=0)
        dj = np.minimum(np.minimum(x, 1 - x), np.minimum(y, 1 - y)) * N
        j = np.clip(1 - (dj - 2.5) / 2.5, 0, 1)
        color *= (1 - 0.6 * j)[..., None]
        height -= 2.0 * j
        # borde de la losa un poco desconchado y más oscuro
        edge = np.clip(1 - dj / 30, 0, 1) * (0.5 + 0.5 * mid.clip(-1, 1))
        color *= (1 - 0.08 * edge)[..., None]
    color *= shade(height, strength=2.0)[..., None] ** 0.3
    return color, height, rough, 1.6


def paint(rng, worn):
    """Pintura vial (blanca: el Color de la pieza la tiñe de amarillo o verde). Gris donde se gastó."""
    fine = noise(rng, N, 0.3, lo=150)
    mid = noise(rng, N, 1.0, lo=20, hi=260)
    _, _, ms = aggregate(rng, 60000, 0.9, 3.2, [(1, 1, 1)])
    # la pintura cubre el árido; en la gastada asoma la piedra y se ve el asfalto entre medias
    gone = np.clip((-mid - (1.8 if not worn else 0.7)) * 1.5, 0, 1)
    gone = np.maximum(gone, (1 - ms) * (0.04 if not worn else 0.22))
    asphalt = 0.32 if worn else 0.25
    v = 0.93 * (1 - gone) + asphalt * gone
    v *= 1 + 0.03 * fine
    color = np.repeat(v[..., None], 3, -1)
    height = ms * 0.7 + 0.05 * fine - 0.3 * gone
    rough = 0.62 + 0.25 * gone
    return color, height, rough, 1.3


def main():
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "calles-tex")
    seed = int(sys.argv[2]) if len(sys.argv) > 2 else 27
    out.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(seed)
    for name, p in ASPHALT.items():
        save(out, f"lacity_asfalto_{name}", *asphalt(rng, p))
        print("asfalto", name)
    save(out, "lacity_hormigon_losa", *concrete(rng, True, (0.72, 0.71, 0.68), 0.10))
    save(out, "lacity_acera", *concrete(rng, True, (0.78, 0.77, 0.74), 0.05))
    save(out, "lacity_acera_gastada", *concrete(rng, True, (0.70, 0.68, 0.64), 0.14))
    save(out, "lacity_bordillo", *concrete(rng, False, (0.80, 0.79, 0.76), 0.08))
    save(out, "lacity_pintura_nueva", *paint(rng, False))
    save(out, "lacity_pintura_gastada", *paint(rng, True))
    print("listo", out)


if __name__ == "__main__":
    main()
