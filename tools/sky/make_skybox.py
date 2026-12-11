#!/usr/bin/env python3
"""Fondo del cielo (skybox) a partir de una foto HDRI real de Poly Haven (CC0, colección Pure Skies).

Problema: una foto de cielo trae el sol y su resplandor en un sitio fijo, y en el juego el sol se mueve.
Solución: se mide el color real del cielo a cada altura (mediana de cada fila de la foto, que ignora
el sol y su halo) y se construye un cielo con ese perfil, igual en todas las direcciones. El halo del
sol y los colores del amanecer y del atardecer los pone la atmósfera de Roblox, que sí se mueve con
el sol; las nubes, las nubes dinámicas de Roblox.
Como el perfil solo depende de la altura, las 4 caras laterales son iguales y la de arriba es
simétrica: no puede haber costuras ni caras giradas.
"""
import json, os, sys, urllib.request
import numpy as np, cv2

NAME = sys.argv[1] if len(sys.argv) > 1 else "kloofendal_43d_clear_puresky"
SIZE = 512
OUT = "out"
os.makedirs(OUT, exist_ok=True)
UA = {"User-Agent": "lacity-sky-tool"}


def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120).read()


files = json.loads(get(f"https://api.polyhaven.com/files/{NAME}"))
path = f"/tmp/{NAME}_2k.hdr"
if not os.path.exists(path):
    open(path, "wb").write(get(files["hdri"]["2k"]["hdr"]["url"]))
hdr = cv2.imread(path, cv2.IMREAD_ANYDEPTH | cv2.IMREAD_COLOR)[..., ::-1].astype(np.float64)  # RGB
H = hdr.shape[0]

# perfil: mediana de cada fila del hemisferio superior (fila 0 = cénit, H/2 = horizonte)
rows = H // 2
prof = np.median(hdr[:rows], axis=1)  # (rows, 3)
elev = 90 - (np.arange(rows) + 0.5) / rows * 90  # grados
prof = cv2.GaussianBlur(prof.reshape(rows, 1, 3).astype(np.float32), (0, 0), sigmaX=0.1, sigmaY=4).reshape(rows, 3).astype(np.float64)

# exposición: horizonte casi blanco sin quemarse
lum = prof @ np.array([0.2126, 0.7152, 0.0722])
horizon = lum[-int(rows * 0.03)]
prof = prof * (0.82 / horizon)


def encode(x):
    x = np.clip(x, 0, None)
    x = x / (1 + 0.15 * x)  # hombro suave
    return np.clip(np.power(x, 1 / 2.2), 0, 1)


def color_at(e):
    """e: altura en grados (array). Bajo el horizonte: color del horizonte un poco más oscuro."""
    ee = np.clip(e, 0, 90)
    c = np.stack([np.interp(ee, elev[::-1], prof[::-1, i]) for i in range(3)], -1)
    below = np.clip(-e / 10, 0, 1)[..., None]
    return c * (1 - 0.25 * below)


u = (np.arange(SIZE) + 0.5) / SIZE * 2 - 1
U, V = np.meshgrid(u, u)
rng = np.random.default_rng(1)


def face(dirs):
    x, y, z = dirs
    e = np.degrees(np.arcsin(y / np.sqrt(x * x + y * y + z * z)))
    img = encode(color_at(e)) * 255 + rng.uniform(-0.5, 0.5, (SIZE, SIZE, 1))  # tramado anti-bandas
    return np.clip(img, 0, 255).astype(np.uint8)[..., ::-1]


side = face((np.ones_like(U), -V, U))  # cara lateral (y = arriba)
up = face((U, np.ones_like(U), V))
down = face((U, -np.ones_like(U), V))
cv2.imwrite(f"{OUT}/side.png", side)
cv2.imwrite(f"{OUT}/up.png", up)
cv2.imwrite(f"{OUT}/down.png", down)

# vista previa: cruz de 6 caras + foto original (tonemapping) para comparar
cross = np.zeros((SIZE * 3, SIZE * 4, 3), np.uint8)
cross[0:SIZE, SIZE : 2 * SIZE] = up
cross[2 * SIZE :, SIZE : 2 * SIZE] = down
for i in range(4):
    cross[SIZE : 2 * SIZE, i * SIZE : (i + 1) * SIZE] = side
cv2.imwrite(f"{OUT}/preview_cross.jpg", cv2.resize(cross, (1024, 768)))
photo = encode(hdr[:rows] * (0.82 / horizon))[..., ::-1] * 255
cv2.imwrite(f"{OUT}/preview_photo.jpg", cv2.resize(photo.astype(np.uint8), (1024, 256)))
json.dump({"hdri": NAME, "license": "CC0 (Poly Haven)", "zenith": encode(prof[0]).tolist(),
           "horizon": encode(prof[-1]).tolist()}, open(f"{OUT}/skybox.json", "w"), indent=1)
print("cénit", (encode(prof[0]) * 255).round(), "horizonte", (encode(prof[-1]) * 255).round())
