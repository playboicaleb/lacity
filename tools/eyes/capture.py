"""Captura de una versión guardada. Solo el paso de captura recibe la clave."""
import base64
import json
import os
import time
from pathlib import Path
from urllib.parse import quote

import requests
import zstandard

root = "https://apis.roblox.com"
place = "universes/%s/places/%s" % (os.environ.get("ROBLOX_UNIVERSE", "10791107789"), os.environ.get("ROBLOX_PLACE", "92105548457971"))
http = requests.Session()


def call(method, path, **kwargs):
    response = http.request(method, root + path, timeout=90, **kwargs)
    response.raise_for_status()
    return response.json()


def export(version, config):
    args = "{" + ",".join(f"{k}={json.dumps(v)}" for k, v in config.items()) + "}"
    script = Path("tools/eyes/export.luau").read_text().replace("__CONFIG__", args)
    task = call("POST", f"/cloud/v2/{place}/versions/{version}/luau-execution-session-tasks",
                json={"script": script, "timeout": "290s"})
    path = "/cloud/v2/" + task["path"]
    for _ in range(70):
        time.sleep(5)
        state = call("GET", path)
        if state["state"] == "COMPLETE":
            break
        if state["state"] in ("FAILED", "CANCELLED"):
            raise RuntimeError(state.get("error", state["state"]))
    else:
        raise TimeoutError(path)
    blocks = {}
    token = ""
    while True:
        page = call("GET", path + "/logs?maxPageSize=10000&pageToken=" + quote(token, safe=""))
        for entry in page.get("luauExecutionSessionTaskLogs", []):
            for line in entry.get("messages", []):
                if "T1_CHECK" in line:
                    print(line[:200])
                if not line.startswith("EYE:"):
                    continue
                _, key, i, n, chunk = line.split(":", 4)
                chunks = blocks.setdefault(key, [None] * int(n))
                chunks[int(i)] = chunk
        token = page.get("nextPageToken")
        if not token:
            break
    print("Bloques recibidos", {k: (sum(bool(c) for c in v), len(v)) for k,v in blocks.items()}, flush=True)
    result = {}
    for key, chunks in blocks.items():
        if all(chunks):
            raw = base64.b64decode("".join(chunks), validate=True)
            result[key] = json.loads(zstandard.ZstdDecompressor().decompress(raw, max_output_size=64000000))
    return result


def main():
    http.headers["x-api-key"] = os.environ["KEY"]
    cfg = json.loads(Path("tools/eyes/zone.json").read_text())
    for key in ("x", "z", "size", "interval"):
        cfg[key] = int(os.environ.get(key.upper()) or cfg[key])
    if not (64 <= cfg["size"] <= 2000 and cfg["size"] % 4 == 0 and cfg["interval"] >= 20):
        raise ValueError(cfg)
    version = call("POST", f"/universes/v1/{place.removeprefix('universes/')}/versions?versionType=Saved",
                   data=Path("build.rbxl").read_bytes(),
                   headers={"Content-Type": "application/octet-stream"})["versionNumber"]
    print("Versión guardada", version, cfg, flush=True)
    cfg["preview"] = os.environ.get("T1_PREVIEW") == "1"
    if os.environ.get("LAYOUT") == "reforma":
        cfg["layout"] = "reforma"
    last = cfg["size"] // 4
    blocks = export(version, dict(cfg, parts=True, first=0, last=last))
    if "parts" not in blocks:
        blocks.update(export(version, dict(cfg, parts=True, first=1, last=0)))
    rows = []
    for j in range(0, last + 1, 32):
        if str(j) not in blocks:
            blocks.update(export(version, dict(cfg, parts=False, first=j, last=min(last, j+31))))
        rows.extend(blocks[str(j)])
    scene = blocks["parts"]
    if len(rows) != last+1 or any(len(row) != last+1 for row in rows) or not scene["parts"]:
        raise ValueError("Escena incompleta")
    scene.update(cfg, terrain=rows, version=version, commit=os.environ["GITHUB_SHA"])
    for key in ("parts", "junctions", "issues"):
        scene[key] = scene[key] or []
        print(key, len(scene[key]))
    Path("out").mkdir(exist_ok=True)
    if cfg["preview"]:
        from collections import Counter
        import math
        groups = {}
        for kind, (x, _, z) in scene["issues"]:
            i = min(range(len(scene["junctions"])), key=lambda i: math.hypot(
                x-scene["junctions"][i][0], z-scene["junctions"][i][2]))
            groups.setdefault(i, {}).setdefault(kind, []).append([round(x), round(z)])
        summary = dict(total=Counter(t for t, _ in scene["issues"]), cruces=groups)
        Path("out/resumen.json").write_text(json.dumps(summary))
    Path("out/scene.json").write_text(json.dumps(scene, separators=(",", ":")))


if __name__ == "__main__":
    main()
