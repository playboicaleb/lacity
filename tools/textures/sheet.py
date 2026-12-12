# Hoja "antes / propuesta": una fila por superficie, la textura actual del pack y las candidatas.
import json, sys, os
from PIL import Image, ImageDraw, ImageFont
cur = json.load(open("out/current.json")) if os.path.exists("out/current.json") else {}
rows = [l.rstrip("\n").split("|") for l in open("candidates.txt") if l.strip() and not l.startswith("#")]
T, P, LW = 230, 14, 230
font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 17)
small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 14)
W = LW + 5 * (T + P) + P
H = len(rows) * (T + 46) + 20
img = Image.new("RGB", (W, H), (24, 24, 28))
d = ImageDraw.Draw(img)
for r, (name, current, cands) in enumerate(rows):
    y = 10 + r * (T + 46)
    d.text((P, y + T // 2 - 20), name, fill="white", font=font)
    tiles = [("ACTUAL", cur.get(current))] + [(c, f"out/prev/{c}.jpg") for c in cands.split()]
    for i, (label, path) in enumerate(tiles):
        x = LW + P + i * (T + P)
        if path and os.path.exists(path):
            img.paste(Image.open(path).convert("RGB").resize((T, T)), (x, y))
        else:
            d.rectangle((x, y, x + T, y + T), outline=(90, 90, 90))
            d.text((x + 10, y + T // 2), "no disponible", fill=(150, 150, 150), font=small)
        n = "actual (pack tienda)" if label == "ACTUAL" else f"{i}. {label.split(':')[1]}"
        d.text((x, y + T + 4), n, fill=(255, 210, 120) if label == "ACTUAL" else "white", font=small)
img.save("out/texturas-comparacion.png")
print("hoja", img.size)
