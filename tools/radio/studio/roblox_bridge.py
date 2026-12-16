"""Short GitHub Actions handoff for Assets API calls, never audio inference."""
import argparse
import json
import os
import re
import subprocess
import tempfile
import time
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def bridge(digest, route="asset", **data):
    origin = os.environ["RADIO_BRIDGE_URL"].rstrip("/")
    url = urlsplit(origin)
    if url.scheme != "https" or not url.hostname or url.username or url.path or url.query or url.fragment:
        raise ValueError("RADIO_BRIDGE_URL debe ser un origen HTTPS")
    body = json.dumps(data).encode() if data else None
    request = Request(f"{origin}/bridge/{route}/{digest}", data=body,
                      headers={"Content-Type": "application/json", "Authorization": "Bearer " + os.environ["RADIO_BRIDGE_TOKEN"]})
    with build_opener(NoRedirect()).open(request, timeout=45) as response:
        raw = response.read(20_100_000)
        return raw if route == "audio" else json.loads(raw)


def roblox(method, endpoint, args=()):
    key = os.environ["ROBLOX_API_KEY"]
    output = subprocess.run(["curl", "-sS", "--max-time", "90", "-w", "\n%{http_code}",
                             "-X", method, "-H", "x-api-key: " + key,
                             "https://apis.roblox.com/" + endpoint, *args], capture_output=True)
    if output.returncode:
        return 0, {}
    raw, code = output.stdout.rsplit(b"\n", 1)
    try:
        return int(code), json.loads(raw)
    except (ValueError, TypeError):
        return int(code), {}


def checkpoint(digest, action, **fields):
    for attempt in range(5):
        try:
            return bridge(digest, action=action, **fields)
        except (OSError, ValueError):
            if attempt == 4:
                raise
            time.sleep(2 ** attempt)


def start_upload(digest, title):
    try:
        with tempfile.TemporaryDirectory() as folder:
            original = Path(folder) / "input"
            original.write_bytes(bridge(digest, "audio"))
            upload = Path(folder) / "audio.mp3"
            subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-protocol_whitelist", "file",
                            "-i", str(original), "-map", "0:a:0", "-ar", "44100", "-b:a", "256k", str(upload)],
                           check=True, timeout=90)
            body = {
                "assetType": "Audio", "displayName": title, "description": "LaCity Radio Studio",
                "creationContext": {"creator": {"userId": "402034317"}},
            }
            status, result = roblox("POST", "assets/v1/assets",
                                    ("--form-string", "request=" + json.dumps(body, ensure_ascii=False),
                                     "-F", f"fileContent=@{upload};type=audio/mpeg"))
    except (OSError, ValueError, subprocess.SubprocessError):
        checkpoint(digest, "retryable", error="La transferencia previa a Roblox falló. Reintenta preparar la publicación.")
        return None
    operation = result.get("path", "")
    if 200 <= status < 300 and re.fullmatch(r"operations/[a-zA-Z0-9_-]+", operation):
        print("Operación Roblox:", operation, flush=True)
        checkpoint(digest, "operation", operation=operation)
        return operation
    if status in {400, 401, 403, 413, 415, 422, 429}:
        checkpoint(digest, "retryable",
                   error=f"Roblox rechazó la subida (HTTP {status}). Revisa la cuota, la clave o el archivo antes de reintentar.")
    else:
        checkpoint(digest, "uncertain",
                   error="Roblox no confirmó la subida. Comprueba si creó un asset antes de registrar su ID.")
    return None


def complete(digest, operation):
    for _ in range(23):
        status, result = roblox("GET", "assets/v1/" + operation)
        if status == 200 and result.get("done"):
            asset = str(result.get("response", {}).get("assetId", ""))
            if re.fullmatch(r"[1-9][0-9]{0,19}", asset):
                print("Audio creado:", asset, flush=True)
                checkpoint(digest, "uploaded", asset="rbxassetid://" + asset)
                return asset
            checkpoint(digest, "failed", error="Roblox terminó la operación sin crear el audio. Revisa su respuesta.")
            return None
        time.sleep(5)
    return None


def moderation(digest, asset):
    status, info = roblox("GET", "assets/v1/assets/" + asset + "?readMask=moderationResult")
    raw = info.get("moderationResult", {}).get("moderationState", "") if status == 200 else ""
    value = {
        "Approved": "approved", "APPROVED": "approved", "MODERATION_STATE_APPROVED": "approved",
        "Rejected": "rejected", "REJECTED": "rejected", "MODERATION_STATE_REJECTED": "rejected",
        "Reviewing": "pending", "REVIEWING": "pending", "MODERATION_STATE_PENDING": "pending",
    }.get(raw)
    if value:
        checkpoint(digest, "moderation", moderation=value)


def grant(digest, asset):
    # Only assets created by this bridge may get permission, and only for LaCity.
    if os.environ.get("RADIO_GRANT_PERMISSION") != "1":
        return
    body = json.dumps({"subjectType": "Universe", "subjectId": "8161362986", "action": "Use",
                       "requests": [{"assetId": int(asset)}]})
    status, result = roblox("PATCH", "asset-permissions-api/v1/assets/permissions",
                            ("-H", "Content-Type: application/json", "--data-binary", body))
    if 200 <= status < 300 and any(str(value) == asset for value in result.get("successAssetIds") or []):
        checkpoint(digest, "permission", permission="granted")
    elif status:
        checkpoint(digest, "permission", permission="unknown")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("digest")
    parser.add_argument("mode", choices=["upload", "refresh"])
    args = parser.parse_args()
    if not re.fullmatch(r"[a-f0-9]{64}", args.digest):
        raise ValueError("Identificador inválido")
    row = bridge(args.digest, action="claim" if args.mode == "upload" else "status")
    asset, operation = row.get("asset"), row.get("operation")
    if row.get("claimed"):
        operation = start_upload(args.digest, row["title"])
    if asset:
        asset_id = asset.split("://", 1)[1]
        moderation(args.digest, asset_id)
        grant(args.digest, asset_id)
    elif operation and row["state"] != "failed":
        created = complete(args.digest, operation)
        if created:
            moderation(args.digest, created)
            grant(args.digest, created)


if __name__ == "__main__":
    try:
        main()
    except (HTTPError, OSError, KeyError, ValueError) as error:
        print("Falló la integración de Radio Studio:", type(error).__name__)
        raise SystemExit(1)
