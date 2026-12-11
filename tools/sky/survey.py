#!/usr/bin/env python3
"""Ronda 1 del cielo: lista los HDRI de Poly Haven de la colección Pure Skies (CC0),
los baja a 1k y hace una hoja de contacto (tonemapping simple) para elegir cuáles usar."""
import json, os, sys, urllib.request
import numpy as np, cv2

OUT = "out"
os.makedirs(f"{OUT}/thumbs", exist_ok=True)
UA = {"User-Agent": "lacity-sky-tool"}

def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60).read()

assets = json.loads(get("https://api.polyhaven.com/assets?t=hdris"))
pure = {k: v for k, v in assets.items() if k.endswith("_puresky") or "pure skies" in [c.lower() for c in v.get("categories", [])]}
print("Pure Skies:", len(pure))
info = []
for name, a in sorted(pure.items()):
    info.append({"name": name, "categories": a.get("categories"), "tags": a.get("tags"),
                 "evs": a.get("evs_cap"), "whitebalance": a.get("whitebalance"), "authors": list(a.get("authors", {}).keys())})
json.dump(info, open(f"{OUT}/puresky.json", "w"), indent=1)

def tonemap(hdr, ev=0.0):
    x = hdr * (2 ** ev)
    x = x / (1 + x)  # Reinhard
    return np.clip(x ** (1 / 2.2) * 255, 0, 255).astype(np.uint8)

tiles = []
for i, it in enumerate(info):
    name = it["name"]
    try:
        files = json.loads(get(f"https://api.polyhaven.com/files/{name}"))
        url = files["hdri"]["1k"]["hdr"]["url"]
        path = f"/tmp/{name}.hdr"
        if not os.path.exists(path):
            open(path, "wb").write(get(url))
        hdr = cv2.imread(path, cv2.IMREAD_ANYDEPTH | cv2.IMREAD_COLOR)
        sky = hdr[: hdr.shape[0] // 2]  # solo la mitad de arriba (cielo)
        lum = 0.2126 * sky[..., 2] + 0.7152 * sky[..., 1] + 0.0722 * sky[..., 0]
        med = float(np.median(lum))
        img = tonemap(sky, ev=np.log2(0.18 / max(med, 1e-6)))
        img = cv2.resize(img, (512, 128), interpolation=cv2.INTER_AREA)
        cv2.putText(img, f"{i}:{name}", (4, 14), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (0, 0, 0), 2)
        cv2.putText(img, f"{i}:{name}", (4, 14), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (255, 255, 255), 1)
        it["sun_peak"] = float(lum.max() / max(med, 1e-6))
        tiles.append(img)
        print(i, name, "pico del sol x%.0f" % it["sun_peak"])
    except Exception as e:  # noqa
        print("fallo", name, e)
json.dump(info, open(f"{OUT}/puresky.json", "w"), indent=1)
for s in range(0, len(tiles), 12):
    sheet = np.vstack(tiles[s : s + 12])
    cv2.imwrite(f"{OUT}/hoja_{s // 12}.jpg", sheet, [cv2.IMWRITE_JPEG_QUALITY, 80])
