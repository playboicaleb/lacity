"""Administrador de vehículos de LaCity: el "backend" del administrador web.

Lo ejecuta el workflow "Vehículos" cuando Caleb abre un issue desde el administrador web
(título "Vehículo: ...", cuerpo con PEDIDO-VEHICULO:<base64 deflate JSON> o un bloque ```json).
No usa IA ni guarda credenciales: la clave de Roblox solo existe dentro del workflow.

Archivos que mantiene (todo en el repo, se puede revertir con git):
  src/shared/Config/Vehiculos.json   BaseVehicle aprobado (lo lee el juego)
  src/shared/Config/ModKits.json     catálogo de piezas por categoría y por vehículo (ModKit)
  src/shared/Config/Accesorios.json  biblioteca de accesorios (tienda de Roblox)
  vehiculos/historial/<id>.json      versiones (asset de cada una) y eventos
  vehiculos/recetas/<id>/v<n>.json   receta del adaptador web de cada versión
  vehiculos/materiales/<id>/v<n>.json metadatos de materiales/shaders originales de cada versión
  vehiculos/pruebas/<id>/<nombre>.json PreviewConfig (pruebas): nunca llega al juego

Uso:
  gestionar.py pedido <cuerpo.txt> <pedido.json>      valida; imprime accion=, construir=, id=
  gestionar.py fuente <pedido.json> <carpeta>         baja la fuente; imprime sha= y duplicado=
  gestionar.py aplicar <pedido.json> [--asset N] [--sha S] [--informe f] [--issue N] [--miniatura URL]
  gestionar.py web <carpeta>                          catalogo.json para el administrador web
"""

import base64
import datetime
import hashlib
import json
import os
import re
import sys
import urllib.parse
import urllib.request
import zlib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
CONFIG = os.path.join(ROOT, "src", "shared", "Config")
DATA = os.path.join(ROOT, "vehiculos")
ACTIONS = {
    "publicar": True,  # vehículo nuevo: construye, sube y registra
    "actualizar": True,  # nueva versión del mismo vehículo (la anterior se conserva)
    "renombrar": False,
    "clasificar": False,
    "apariencia": False,  # pintura/acabado del BaseVehicle sin volver a subir el modelo
    "modkit": False,
    "ocultar": False,
    "restaurar": False,
    "revertir": False,  # vuelve a una versión anterior (su asset sigue en Roblox)
    "prueba": False,  # guarda una PreviewConfig
}
PROFILES = {f"LC0{i}" for i in range(1, 9)}
# marcas reales: los nombres de LaCity son inventados (AGENTS.md, regla 4)
BRANDS = (
    "lamborghini ferrari porsche bmw mercedes audi toyota nissan honda ford chevrolet chevy dodge bugatti "
    "mclaren koenigsegg pagani aston bentley rolls jaguar mazda subaru mitsubishi lexus tesla jeep hyundai "
    "kia volkswagen maserati alfa lotus cadillac lincoln chrysler pontiac buick gmc ducati yamaha kawasaki "
    "suzuki harley gallardo aventador huracan chiron skyline supra mustang camaro corvette"
).split()
HOSTS = {
    "drive.google.com",
    "drive.usercontent.google.com",
    "docs.google.com",
    "github.com",
    "raw.githubusercontent.com",
    "objects.githubusercontent.com",
}


class Error(Exception):
    pass


def read(path, default=None):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return default


def write(path, data):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent="\t")
        f.write("\n")


def today():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M")


def catalog():
    return read(os.path.join(CONFIG, "Vehiculos.json"), {"version": 2, "engines": {}, "vehicles": {}})


MODULES = ("geometry", "materials", "chassis", "physics", "sound", "modkit")


def module(v, name):
    return (v.get("modules") or {}).get(name) or {}


def bump(v, name, **changes):
    """Cambia un módulo y sube su versión; los demás módulos no se tocan."""
    mods = v.setdefault("modules", {})
    m = mods.setdefault(name, {"v": 0})
    m.update(changes)
    m["v"] = int(m.get("v", 0)) + 1
    return m


def kits():
    return read(os.path.join(CONFIG, "ModKits.json"))


def history(vid):
    return read(os.path.join(DATA, "historial", vid + ".json"), {"versions": [], "events": []})


def sha(data: bytes):
    return hashlib.sha256(data).hexdigest()[:16]


def decode(body: str) -> dict:
    m = re.search(r"PEDIDO-VEHICULO:([A-Za-z0-9+/=\s]+)", body)
    if m:
        raw = zlib.decompress(base64.b64decode(re.sub(r"\s", "", m.group(1))), -15)
        return json.loads(raw.decode("utf-8"))
    m = re.search(r"```json\s*(\{.*?\})\s*```", body, re.S)
    if m:
        return json.loads(m.group(1))
    raise Error("El issue no trae un PEDIDO-VEHICULO ni un bloque ```json.")


def clean_text(value, field, limit=32):
    if not isinstance(value, str) or not value.strip():
        raise Error(f"Falta {field}.")
    value = re.sub(r"\s+", " ", value).strip()
    if len(value) > limit or not re.fullmatch(r"[\w .'\-áéíóúñüÁÉÍÓÚÑÜ]+", value):
        raise Error(f"{field} no válido: {value!r} (máx. {limit} letras, números y espacios).")
    low = value.lower()
    for b in BRANDS:
        if re.search(r"\b" + b + r"\b", low):
            raise Error(f"{field} usa una marca o modelo real ({b}): elige un nombre inventado.")
    return value


def source_key(recipe):
    names = sorted(recipe["parts"], key=lambda s: s.encode("utf-16-be"))
    return sha(json.dumps([recipe.get("source"), names], ensure_ascii=False, separators=(",", ":")).encode())


def previous_source(ref, cat):
    if not isinstance(ref, dict) or not isinstance(ref.get("id"), str) or ref["id"] not in cat:
        raise Error("Coche de origen desconocido.")
    version = next((e for e in history(ref["id"])["versions"] if e["v"] == ref.get("version")), None)
    if not version or not version.get("receta") or not version.get("source_sha"):
        raise Error("Falta el archivo original. Usa el enlace del ZIP.")
    original = read(os.path.join(ROOT, version["receta"]))
    if not original:
        raise Error("No se encontró la receta original.")
    return version, original


def validate(p: dict) -> dict:
    action = p.get("action")
    if action not in ACTIONS:
        raise Error(f"Acción desconocida: {action!r}.")
    vid = p.get("id")
    if not isinstance(vid, str) or not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]{1,23}", vid):
        raise Error("id no válido (letra inicial, 2-24 letras, números o _).")
    cat = catalog()["vehicles"]
    k = kits()
    exists = vid in cat
    if action == "publicar" and exists:
        raise Error(f"{vid} ya existe: usa «actualizar» para subir una versión nueva.")
    if action != "publicar" and not exists:
        raise Error(f"{vid} no está en el catálogo.")
    out = {"action": action, "id": vid}
    if action in ("publicar", "renombrar") or "name" in p:
        out["name"] = clean_text(p.get("name"), "Nombre")
        out["brand"] = clean_text(p.get("brand") or "Taller", "Marca")
        for other, v in cat.items():
            if other != vid and v["name"].lower() == out["name"].lower() and v["brand"].lower() == out["brand"].lower():
                raise Error(f"Ya hay un vehículo «{v['brand']} {v['name']}» ({other}).")
    if action in ("publicar", "clasificar") or "category" in p:
        if p.get("category") not in k["categories"]:
            raise Error(f"Categoría no válida: {p.get('category')!r}.")
        out["category"] = p["category"]
        tags = p.get("tags") or []
        bad = [t for t in tags if t not in k["tags"]]
        if bad:
            raise Error(f"Etiquetas no válidas: {bad}.")
        out["tags"] = sorted(set(tags))
    if ACTIONS[action]:
        prof = p.get("profile") or module(cat.get(vid) or {}, "chassis").get("profile")
        if prof not in PROFILES:
            raise Error("Perfil de chasis no válido (LC01..LC08).")
        out["profile"] = prof
        recipe = p.get("receta")
        if isinstance(recipe, str) and recipe.startswith("RECETA-TALLER:"):
            recipe = json.loads(zlib.decompress(base64.b64decode(recipe.split(":", 1)[1]), -15))
        if not isinstance(recipe, dict) or not isinstance(recipe.get("parts"), dict) or not recipe["parts"]:
            raise Error("Falta la receta del adaptador (piezas).")
        if "cabin" in recipe:
            c = recipe["cabin"]
            if not isinstance(c, list) or len(c) != 4 or any(type(n) not in (float, int) or not -1.2 <= n <= 1.2 for n in c):
                raise Error("Anclajes de cabina fuera de rango")
        recipe["profile"] = prof
        out["receta"] = recipe
        if p.get("sourceRef"):
            origin, previous = previous_source(p["sourceRef"], cat)
            if source_key(previous) != source_key(recipe):
                raise Error("La fuente guardada no corresponde a las piezas de este coche.")
            out["source"] = source_url(origin["source"])
            out["expected_sha"] = origin["source_sha"]
        else:
            out["source"] = source_url(p.get("source"))
        out["license"] = p.get("license") if p.get("license") in ("propia", "libre", "privado") else "privado"
        out["marca"] = clean_brand(p.get("marca"))
    if action in ("publicar", "actualizar", "apariencia") and isinstance(p.get("appearance"), dict):
        out["appearance"] = appearance(p["appearance"])
    elif action == "apariencia":
        raise Error("Falta la apariencia.")
    if action == "revertir":
        versions = [x["v"] for x in history(vid)["versions"]]
        if p.get("version") not in versions:
            raise Error(f"Versión no válida. Hay: {versions}.")
        out["version"] = p["version"]
    if action == "modkit":
        out["modkit"] = modkit(p.get("modkit"), k)
    if action == "prueba":
        name = p.get("preset") or "prueba"
        if not re.fullmatch(r"[\w\-]{1,32}", name):
            raise Error("Nombre de prueba no válido.")
        if not isinstance(p.get("preview"), dict) or len(json.dumps(p["preview"])) > 20000:
            raise Error("Falta la prueba (PreviewConfig) o es demasiado grande.")
        out["preset"], out["preview"] = name, p["preview"]
    return out


def clean_brand(value):
    if value in (None, "", "-"):
        return None
    if not re.fullmatch(r"[A-Za-z][A-Za-z \-]{1,30}", value):
        raise Error("Marca a quitar no válida.")
    return value


def appearance(a: dict) -> dict:
    out = {}
    for key in ("paint", "paint2"):
        if a.get(key) is not None:
            if not re.fullmatch(r"#[0-9a-fA-F]{6}", str(a[key])):
                raise Error(f"Color no válido en {key}.")
            out[key] = a[key].lower()
    if a.get("finish") is not None:
        if a["finish"] not in kits()["slots"]["finish"]["options"]:
            raise Error("Acabado no válido.")
        out["finish"] = a["finish"]
    return out


def modkit(m, k) -> dict:
    if not isinstance(m, dict):
        raise Error("Falta el modkit.")
    slots = k["slots"]
    out = {}
    for key in ("allow", "deny"):
        vals = m.get(key) or []
        if any(v not in slots for v in vals):
            raise Error(f"Ranura desconocida en {key}.")
        out[key] = sorted(set(vals))
    anchors = {}
    for slot, a in (m.get("anchors") or {}).items():
        if slot not in slots or not isinstance(a, dict):
            raise Error(f"Anclaje no válido: {slot}.")
        vec = lambda v, n=3: [round(float(x), 3) for x in (v or [0] * n)][:n]  # noqa: E731
        anchors[slot] = {"p": vec(a.get("p")), "r": vec(a.get("r")), "s": round(float(a.get("s", 1)), 3)}
    out["anchors"] = anchors
    out["replaces"] = {s: [str(x) for x in v] for s, v in (m.get("replaces") or {}).items() if s in slots}
    lib = {i["key"] for i in read(os.path.join(CONFIG, "Accesorios.json"))["items"]}
    parts = {}
    for slot, keys in (m.get("parts") or {}).items():
        if slot not in slots or any(x not in lib for x in keys):
            raise Error(f"Accesorio desconocido en {slot}.")
        parts[slot] = list(keys)
    out["parts"] = parts
    return out


def source_url(url):
    if not isinstance(url, str) or not url:
        raise Error("Falta la fuente (enlace de Drive o ruta del repo).")
    if not url.startswith("http"):
        path = os.path.normpath(url)
        if path.startswith("..") or os.path.isabs(path) or not os.path.isfile(os.path.join(ROOT, path)):
            raise Error("La ruta de la fuente no existe en el repo.")
        return path
    u = urllib.parse.urlparse(url)
    if u.scheme != "https" or u.hostname not in HOSTS:
        raise Error("Fuente no permitida: usa un enlace de Google Drive o de GitHub.")
    m = re.search(r"/file/d/([\w-]+)", u.path) or re.search(r"[?&]id=([\w-]+)", url)
    if u.hostname.endswith("google.com") and m:
        return f"https://drive.usercontent.google.com/download?id={m.group(1)}&export=download&confirm=t"
    return url


def fetch(p: dict, folder: str):
    os.makedirs(folder, exist_ok=True)
    dest = os.path.join(folder, "fuente.zip")
    src = p["source"]
    if src.startswith("http"):
        req = urllib.request.Request(src, headers={"User-Agent": "lacity-vehiculos"})
        with urllib.request.urlopen(req, timeout=300) as r, open(dest, "wb") as f:
            total = 0
            while chunk := r.read(1 << 20):
                total += len(chunk)
                if total > 1024 << 20:
                    raise Error("La fuente pasa de 1 GB.")
                f.write(chunk)
    else:
        with open(os.path.join(ROOT, src), "rb") as a, open(dest, "wb") as b:
            b.write(a.read())
    with open(dest, "rb") as source:
        data = source.read(12)
        source.seek(0)
        hasher = hashlib.sha256()
        while chunk := source.read(1 << 20):
            hasher.update(chunk)
    if data.startswith(b"glTF"):
        os.rename(dest, os.path.join(folder, "fuente.glb"))
    elif data.startswith(b"sc6969"):
        os.rename(dest, os.path.join(folder, "fuente.kn5"))
    elif not data.startswith((b"PK\x03\x04", b"PK\x05\x06")):
        if data.lstrip().startswith(b"<"):
            raise Error("Drive devolvió una página. Verifica que el enlace permita descargar sin iniciar sesión.")
        raise Error("El archivo descargado debe ser ZIP, GLB o KN5.")
    digest = hasher.hexdigest()[:16]
    if p.get("expected_sha") and digest != p["expected_sha"]:
        raise Error("El archivo original cambió. Revisa la fuente antes de publicar.")
    recipe = sha(json.dumps(p["receta"], sort_keys=True).encode())
    last = (history(p["id"])["versions"] or [{}])[-1]
    # una mejora del convertidor (cabina, logos, luces...) también cuenta como cambio: se vuelve a generar
    dup = last.get("source_sha") == digest and last.get("receta_sha") == recipe and last.get("taller_sha") == taller_sha()
    with open(os.path.join(folder, "receta.json"), "w", encoding="utf-8") as f:
        json.dump(p["receta"], f, ensure_ascii=False)
    return digest, dup


def taller_sha() -> str:
    """Huella del convertidor (tools/taller/ac/*.py)."""
    h = hashlib.sha256()
    folder = os.path.join(ROOT, "tools", "taller", "ac")
    for name in sorted(os.listdir(folder)):
        if name.endswith(".py"):
            with open(os.path.join(folder, name), "rb") as f:
                h.update(name.encode() + f.read())
    return h.hexdigest()[:16]


def apply(p: dict, asset=None, digest=None, informe=None, issue=None, thumb=None) -> str:
    vid, action = p["id"], p["action"]
    cat = catalog()
    hist = history(vid)
    v = cat["vehicles"].get(vid)
    note = ""
    if ACTIONS[action]:
        if not asset:
            raise Error("No hay asset: la subida a Roblox falló.")
        n = max([x["v"] for x in hist["versions"]] or [0]) + 1
        if v is None:
            v = cat["vehicles"][vid] = {
                "name": p["name"],
                "brand": p["brand"],
                "category": p["category"],
                "tags": p["tags"],
                "status": "publicado",
                "license": p["license"],
                "modules": {
                    "materials": {"v": 1, "paint": p["receta"].get("paint"), "finish": "Metálico"},
                    "physics": {"v": 1, "tune": {}},
                    "sound": {"v": 1, "preset": "stock"},
                    "modkit": {"v": 1},
                },
            }
        v["license"] = p["license"]
        # color de fábrica = el de la receta (la pintura del modelo va blanca y el juego la tiñe)
        main = (p["receta"].get("modelado") or {}).get("pintura") or p["receta"].get("paint")
        if isinstance(main, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", main):
            mat = module(v, "materials")
            if mat.get("paint") != main.lower():
                bump(v, "materials", paint=main.lower())
        v["madeForLaCity"] = p["receta"].get("design") == "lacity-pur-v1" or p["receta"].get("madeForLaCity") is True
        if module(v, "chassis").get("profile") != p["profile"]:
            bump(v, "chassis", profile=p["profile"])
        for key in ("name", "brand", "category", "tags"):
            if key in p:
                v[key] = p[key]
        rec = f"vehiculos/recetas/{vid}/v{n}.json"
        write(os.path.join(ROOT, rec), p["receta"])
        entry = {
            "v": n,
            "asset": int(asset),
            "date": today(),
            "source": p["source"],
            "source_sha": digest,
            "receta_sha": sha(json.dumps(p["receta"], sort_keys=True).encode()),
            "taller_sha": taller_sha(),
            "receta": rec,
            "madeForLaCity": v["madeForLaCity"],
            "issue": issue,
        }
        if informe and os.path.isfile(informe) and p["license"] != "privado":
            # sin licencia: los metadatos del mod no se guardan en el repo (es público), solo en el workflow
            rep = read(informe)
            mats = f"vehiculos/materiales/{vid}/v{n}.json"
            write(os.path.join(ROOT, mats), {"materiales": rep.get("materiales_originales", []), "lod": rep.get("lod")})
            entry["materiales"] = mats
            entry["tris"] = (rep.get("lod") or {}).get("A", {}).get("tris")
        if thumb:
            entry["thumb"] = thumb
        geo = {"asset": int(asset), "scale": 4.8, "version": n}
        if informe and os.path.isfile(informe):
            rep = read(informe)
            geo["wheelbase_m"], geo["track_m"] = rep.get("batalla_m"), rep.get("via_m")
            if rep.get("batalla_m"):
                # batalla en studs a la escala realista del avatar R15 (4,8 studs/m): sin ella el coche
                # se escala a la batalla del perfil LC0x y queda pequeño (cabeza y pelo atraviesan el techo)
                geo["wheelbase"] = round(rep["batalla_m"] * geo["scale"], 2)
            cab = rep.get("cabina")
            if cab and cab.get("cojin_m") is not None:
                # cojín del conductor y suelo de la cabina medidos en la malla, en studs sobre el suelo:
                # el juego sienta al R15 ahí y no deja que los pies bajen del suelo
                geo["seat"] = entry["seat"] = [round(cab["cojin_m"] * geo["scale"], 2), round(cab["suelo_m"] * geo["scale"], 2)]
            if rep.get("logos"):
                # sitios donde había logos (en metros, marco del coche): para poner los de LaCity más adelante
                entry["logos"] = rep["logos"]
            bump(v, "materials", set=entry.get("materiales"))
        entry["cabin"] = geo["cabin"] = p["receta"].get("cabin")
        bump(v, "geometry", **geo)
        hist["versions"].append(entry)
        note = f"versión {n}, Model {asset}"
    elif action == "renombrar":
        v["name"], v["brand"] = p["name"], p["brand"]
        note = f"ahora «{v['brand']} {v['name']}»"
    elif action == "clasificar":
        v["category"], v["tags"] = p["category"], p["tags"]
        note = f"{v['category']} {' '.join(v['tags'])}".strip()
    elif action == "ocultar":
        v["status"] = "oculto"
        note = "oculto (archivos, modelo y configuración intactos)"
    elif action == "restaurar":
        v["status"] = "publicado"
        note = "visible otra vez"
    elif action == "revertir":
        old = next(x for x in hist["versions"] if x["v"] == p["version"])
        v["madeForLaCity"] = old.get("madeForLaCity", False)
        bump(v, "geometry", asset=old["asset"], version=old["v"], cabin=old.get("cabin"), seat=old.get("seat"))
        note = f"vuelve a la versión {old['v']} (Model {old['asset']})"
    elif action == "modkit":
        k = kits()
        k["vehicles"][vid] = p["modkit"]
        write(os.path.join(CONFIG, "ModKits.json"), k)
        bump(v, "modkit")
        note = "mod kit guardado"
    elif action == "prueba":
        write(os.path.join(DATA, "pruebas", vid, p["preset"] + ".json"), p["preview"])
        note = f"prueba «{p['preset']}» guardada (no llega al juego)"
    if "appearance" in p:
        if action == "apariencia":
            bump(v, "materials", **p["appearance"])
            note = "materiales actualizados sin volver a subir el modelo"
        else:
            v.setdefault("modules", {}).setdefault("materials", {"v": 1}).update(p["appearance"])
    hist["events"].append({"date": today(), "action": action, "issue": issue, "detail": note})
    write(os.path.join(CONFIG, "Vehiculos.json"), cat)
    write(os.path.join(DATA, "historial", vid + ".json"), hist)
    return f"{vid}: {action} · {note}"


def web(folder: str, online=False):
    cat = catalog()
    for vid, v in cat["vehicles"].items():
        h = history(vid)
        g = module(v, "geometry")
        v.update(asset=g.get("asset"), version=g.get("version", g.get("v")), profile=module(v, "chassis").get("profile"))
        v["appearance"] = module(v, "materials")
        if h["versions"]:
            try:
                _, original = previous_source({"id": vid, "version": v["version"]}, cat["vehicles"])
                v["sourceKey"] = source_key(original)
            except (Error, KeyError, FileNotFoundError):
                pass
        v["versions"] = [{k: x.get(k) for k in ("v", "asset", "date", "thumb", "tris", "issue")} for x in h["versions"]]
        v["events"] = h["events"][-8:]
        if online and v.get("asset"):
            v["thumb"] = thumbnail(v["asset"])
        v["previews"] = sorted(f[:-5] for f in os.listdir(os.path.join(DATA, "pruebas", vid))) if os.path.isdir(
            os.path.join(DATA, "pruebas", vid)
        ) else []
    out = {
        "updated": today(),
        "engines": cat.get("engines"),
        "vehicles": cat["vehicles"],
        "modkits": kits(),
        "accessories": read(os.path.join(CONFIG, "Accesorios.json"))["items"],
    }
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, "catalogo.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))


def thumbnail(asset):
    url = f"https://thumbnails.roblox.com/v1/assets?assetIds={int(asset)}&size=420x420&format=Png"
    try:
        with urllib.request.urlopen(url, timeout=20) as r:
            data = json.load(r)["data"][0]
        return data.get("imageUrl") if data.get("state") == "Completed" else None
    except Exception:
        return None


def main(argv):
    cmd = argv[0]
    if cmd == "pedido":
        p = validate(decode(open(argv[1], encoding="utf-8").read()))
        write(argv[2], p)
        print(f"accion={p['action']}\nconstruir={int(ACTIONS[p['action']])}\nid={p['id']}")
        if ACTIONS[p["action"]]:
            print(f"perfil={p['profile']}\nskin={p['receta'].get('skin') or ''}\nmarca={p.get('marca') or ''}")
    elif cmd == "fuente":
        digest, dup = fetch(read(argv[1]), argv[2])
        print(f"sha={digest}\nduplicado={int(dup)}")
    elif cmd == "aplicar":
        opts = dict(zip(argv[2::2], argv[3::2]))
        print(
            apply(
                read(argv[1]),
                asset=opts.get("--asset") or None,
                digest=opts.get("--sha"),
                informe=opts.get("--informe"),
                issue=int(opts["--issue"]) if opts.get("--issue") else None,
                thumb=opts.get("--miniatura") or None,
            )
        )
    elif cmd == "web":
        web(argv[1], online="--miniaturas" in argv)
    elif cmd == "miniatura":
        print(thumbnail(argv[1]) or "")
    else:
        raise Error("Orden desconocida.")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except Error as e:
        print(f"ERROR: {e}")
        sys.exit(2)
