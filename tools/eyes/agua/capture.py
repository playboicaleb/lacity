"""Fotos del agua: guarda la rama como versión (no publicada), exporta la playa y escribe out/agua.json."""
import base64
import json
import os
import time
from pathlib import Path
from urllib.parse import quote

import requests
import zstandard

root = "https://apis.roblox.com"
universe = os.environ["ROBLOX_UNIVERSE"]
place_id = os.environ["ROBLOX_PLACE"]
place = f"universes/{universe}/places/{place_id}"
http = requests.Session()


def call(method, path, **kwargs):
    for attempt in range(5):
        response = http.request(method, root + path, timeout=120, **kwargs)
        if response.status_code in (409, 429, 500, 502, 503) and attempt < 4:
            time.sleep(30)
            continue
        response.raise_for_status()
        return response.json()


def run(place, version, t, part, blocks):
    script = Path("tools/eyes/agua/export.luau").read_text().replace(
        "__CONFIG__", "{t=%r, part=%r}" % (t, part))
    task = call("POST", f"/cloud/v2/{place}/versions/{version}/luau-execution-session-tasks",
                json={"script": script, "timeout": "290s"})
    path = "/cloud/v2/" + task["path"]
    for _ in range(70):
        time.sleep(5)
        state = call("GET", path)
        if state["state"] in ("COMPLETE", "FAILED", "CANCELLED"):
            break
    token = ""
    while True:
        page = call("GET", path + "/logs?maxPageSize=10000&pageToken=" + quote(token, safe=""))
        for entry in page.get("luauExecutionSessionTaskLogs", []):
            for line in entry.get("messages", []):
                if not line.startswith("EYE:"):
                    print(line[:300], flush=True)
                    continue
                _, key, i, n, chunk = line.split(":", 4)
                block = blocks.setdefault(key, [None] * int(n))
                if block[int(i)] is None:
                    block[int(i)] = chunk
        token = page.get("nextPageToken")
        if not token:
            break
    print("Ejecución", part, state["state"], state.get("error"), flush=True)
    return state


def main():
    http.headers["x-api-key"] = os.environ["KEY"]
    t = float(os.environ.get("T") or 1797616003.0)
    version = call("POST", f"/universes/v1/{universe}/places/{place_id}/versions?versionType=Saved",
                   data=Path("build.rbxl").read_bytes(),
                   headers={"Content-Type": "application/octet-stream"})["versionNumber"]
    print("Versión guardada", version, flush=True)
    blocks = {}
    for part in ("city", "rest"):
        state = run(place, version, t, part, blocks)
    result = {"version": version, "t": t, "commit": os.environ.get("GITHUB_SHA", "")}
    for key, chunks in blocks.items():
        if all(chunks):
            raw = base64.b64decode("".join(chunks), validate=True)
            result[key] = json.loads(zstandard.ZstdDecompressor().decompress(raw, max_output_size=256000000))
    for key, chunks in blocks.items():
        lost = sum(1 for c in chunks if c is None)
        print(f"Bloque {key}: {len(chunks)} trozos, {lost} perdidos", flush=True)
    missing = [k for k in ("city", "lab", "textures", "lighting") if k not in result]
    if missing:
        raise RuntimeError(f"Faltan bloques: {missing}")
    Path("out").mkdir(exist_ok=True)
    Path("out/agua.json").write_text(json.dumps(result, separators=(",", ":")))


if __name__ == "__main__":
    main()
