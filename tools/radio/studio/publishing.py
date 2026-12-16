"""Server-side GitHub publishing. Roblox credentials stay in GitHub Actions."""
import base64
import hashlib
import json
import os
import re
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import HTTPRedirectHandler, Request, build_opener

import gestionar as radio
import library
from store import Conflict, dump, unpack

REPO = "playboicaleb/lacity"
CATALOG = "tools/radio/catalog.json"
DIAL = "src/shared/RadioDial.luau"
RELEASE_BRANCH = "codex/radio-studio-publish-"
ROLES = {"write", "maintain", "admin"}


class RemoteError(ValueError):
    def __init__(self, status, message):
        super().__init__(message)
        self.status = status


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def request(url, headers, method="GET", body=None):
    engine = build_opener(NoRedirect())
    encoded = dump(body).encode() if body is not None else None
    if encoded:
        headers = {**headers, "Content-Type": "application/json"}
    try:
        with engine.open(Request(url, data=encoded, headers=headers, method=method), timeout=25) as response:
            raw = response.read(5_000_000)
            return json.loads(raw) if raw else {}
    except HTTPError as error:
        messages = {
            401: "La sesión o la integración con GitHub caducó.",
            403: "GitHub denegó el permiso o aplicó un límite. Comprueba el acceso de la cuenta y las reglas de publicación.",
            404: "GitHub no encontró el recurso. Revisa la configuración de la integración.",
            405: "El PR aún no se puede publicar. Comprueba las revisiones y las verificaciones requeridas.",
            409: "GitHub detectó un conflicto. Revisa los cambios antes de reintentar.",
            422: "GitHub rechazó la operación. Comprueba las reglas de la rama y el estado del pedido.",
            429: "GitHub está limitando solicitudes. Intenta nuevamente en unos minutos.",
        }
        raise RemoteError(error.code, messages.get(error.code, f"GitHub respondió con el código {error.code}.")) from None
    except (URLError, TimeoutError, json.JSONDecodeError):
        raise RemoteError(503, "GitHub no confirmó la operación. Consulta su estado antes de reintentar.") from None


def oauth(code, client_id, secret):
    return request("https://github.com/login/oauth/access_token", {"Accept": "application/json"}, "POST",
                   {"code": code, "client_id": client_id, "client_secret": secret})


class GitHub:
    def __init__(self, token):
        self.token = token

    def query(self, path, method="GET", body=None):
        return request("https://api.github.com" + path, {
            "Authorization": "Bearer " + self.token, "Accept": "application/vnd.github+json",
            "User-Agent": "LaCity-Radio-Studio", "X-GitHub-Api-Version": "2022-11-28",
        }, method, body)

    def repo(self, path, method="GET", body=None):
        return self.query("/repos/" + REPO + "/" + path, method, body)

    def permission(self, actor):
        if not re.fullmatch(r"[a-zA-Z0-9-]{1,39}", actor):
            return False
        try:
            return self.repo("collaborators/" + actor + "/permission")["permission"] in ROLES
        except RemoteError as error:
            if error.status == 404:
                return False
            raise

    def content(self, path, tree):
        result = self.repo("contents/" + path + "?" + urlencode({"ref": tree}))
        return result["sha"], base64.b64decode(result["content"]).decode()

    def main(self):
        return self.repo("git/ref/heads/main")["object"]["sha"]

    def dispatch_audio(self, digest, mode):
        return self.repo("actions/workflows/radio-audio.yml/dispatches", "POST",
                         {"ref": "main", "inputs": {"file": digest, "mode": mode}})


def projected_document(db, draft):
    document = draft["document"]
    for track in document["songs"].values():
        for variant in (track["original"], track["clean"]):
            if variant.get("file"):
                asset = db.execute("SELECT * FROM assets WHERE hash=?", (variant["file"],)).fetchone()
                if asset and asset["asset"]:
                    variant.update(asset=asset["asset"], moderation=asset["moderation"])
    return document


def dispatch_audio(store, git, document):
    pending = []
    for sid in document["order"]:
        station = document["stations"][sid]
        if station["status"] != "active":
            continue
        for tid in station["songs"]:
            track = document["songs"][tid]
            if track["archived"] or not radio.in_rotation(document, track):
                continue
            variant = library.selected(track)
            if not variant.get("asset") and variant.get("file"):
                pending.append((variant["file"], track["track"]))
    for digest, title in dict(pending).items():
        with store.connect(True) as db:
            row = db.execute("SELECT * FROM assets WHERE hash=?", (digest,)).fetchone()
            if row and row["state"] in {"posting", "uncertain"}:
                raise Conflict(f'Roblox aún no confirmó la subida de «{title}». Consulta su estado antes de repetirla.')
            if row and row["state"] in {"queued", "operation"} and time.time() - row["updated"] < 60:
                continue
            if row and row["state"] in {"rejected", "failed"}:
                raise Conflict(f'«{title}»: {row["error"] or "Roblox rechazó el audio."}')
            if not row:
                db.execute("INSERT INTO assets(hash,state,updated) VALUES(?,'queued',?)", (digest, time.time()))
            else:
                db.execute("UPDATE assets SET updated=? WHERE hash=?", (time.time(), digest))
        try:
            git.dispatch_audio(digest, "upload")
        except RemoteError:
            # The dispatch is safe to repeat. The workflow must claim the upload before POSTing.
            with store.connect(True) as db:
                db.execute("UPDATE assets SET updated=0 WHERE hash=? AND state IN ('queued','operation')", (digest,))
            raise
    return bool(pending)


def prepare(store, git, actor):
    with store.connect() as db:
        draft = store.draft(db)
        document = projected_document(db, draft)
    target = git.main()
    base, current_catalog = git.content(CATALOG, target)
    if base != draft["base"]:
        raise Conflict("El catálogo cambió fuera del taller. Actualiza el borrador desde Publicación antes de continuar.")
    # Validate the complete draft before letting Roblox reserve any new asset.
    library.published_catalog(document, require_assets=False)
    if dispatch_audio(store, git, document):
        return {"stage": "audio", "message": "Se solicitó la subida de los audios pendientes. Puedes cerrar esta pantalla."}
    catalog = library.published_catalog(document)
    current_sha, luau = git.content(DIAL, target)
    before, rest = luau.split(radio.BEGIN, 1)
    _, after = rest.split(radio.END, 1)
    new_dial = before + radio.BEGIN + radio.render(catalog) + radio.END + after
    normalized = json.dumps(catalog, ensure_ascii=False, indent=2) + "\n"
    publication_id = hashlib.sha256(dump([base, current_sha, catalog]).encode()).hexdigest()[:28]
    with store.connect(True) as db:
        latest = store.draft(db)
        if latest["revision"] != draft["revision"]:
            raise Conflict("El borrador cambió mientras se preparaba. Vuelve a revisar los cambios.")
        if json.loads(current_catalog) == catalog and new_dial == luau:
            db.execute("UPDATE draft SET published=? WHERE id=1", (dump(document),))
            return {"stage": "no_game_changes", "message": "El borrador quedó guardado. El juego ya contiene este catálogo."}
        db.execute("""INSERT INTO publications(id,base,snapshot,actor,revision,stage,updated)
                      VALUES(?,?,?,?,?,'preparing',?) ON CONFLICT DO NOTHING""",
                   (publication_id, base, dump(document), actor, draft["revision"], time.time()))
        saved = db.execute("SELECT * FROM publications WHERE id=?", (publication_id,)).fetchone()
    if saved["pr"]:
        return dict(saved) | {"snapshot": None}

    branch = RELEASE_BRANCH + publication_id
    existing = git.repo("pulls?" + urlencode({"state": "all", "head": REPO.split("/")[0] + ":" + branch}))
    if not existing:
        commit = git.repo("git/commits/" + target)
        git_tree = git.repo("git/trees", "POST", {
            "base_tree": commit["tree"]["sha"],
            "tree": [{"path": name, "mode": "100644", "type": "blob", "content": contents}
                     for name, contents in ((CATALOG, normalized), (DIAL, new_dial))],
        })
        new_commit = git.repo("git/commits", "POST", {"tree": git_tree["sha"], "parents": [target],
                                                     "message": "Radio Studio: actualizar catálogo"})
        try:
            git.repo("git/refs", "POST", {"ref": "refs/heads/" + branch, "sha": new_commit["sha"]})
        except RemoteError as error:
            if error.status != 422:
                raise
            git.repo("git/ref/heads/" + branch)
        try:
            existing = [git.repo("pulls", "POST", {"head": branch, "base": "main",
                                                   "title": "Radio Studio: actualizar catálogo",
                                                   "body": "Catálogo preparado desde el taller. Revisar los cambios antes de publicar."})]
        except RemoteError as error:
            existing = git.repo("pulls?" + urlencode({"state": "all", "head": REPO.split("/")[0] + ":" + branch}))
            if not existing:
                raise error
    pr = existing[0]
    for path, wanted in ((CATALOG, normalized), (DIAL, new_dial)):
        # Never merge a PR whose branch was edited outside this publication.
        if git.content(path, pr["head"]["sha"])[1] != wanted:
            raise Conflict("La rama de publicación cambió fuera del taller. Revisa el PR.")
    with store.connect(True) as db:
        db.execute("UPDATE publications SET stage='review',pr=?,head=?,error=NULL,updated=? WHERE id=?",
                   (pr["number"], pr["head"]["sha"], time.time(), publication_id))
        store.audit(db, actor, "prepare · PR #" + str(pr["number"]))
        return dict(db.execute("SELECT id,stage,pr,updated FROM publications WHERE id=?", (publication_id,)).fetchone())


def mark_merged(store, git, saved, merged):
    base, _ = git.content(CATALOG, merged)
    with store.connect(True) as db:
        db.execute("UPDATE publications SET merged=?,stage='building',error=NULL,updated=? WHERE id=?",
                   (merged, time.time(), saved["id"]))
        # Ignore a stale response for a previous publication.
        db.execute("UPDATE draft SET base=?,published=? WHERE id=1 AND base=?",
                   (base, saved["snapshot"], saved["base"]))


def publish(store, git, actor, pid):
    with store.connect() as db:
        saved = db.execute("SELECT * FROM publications WHERE id=?", (pid,)).fetchone()
    if not saved or not saved["pr"]:
        raise ValueError("Prepara la revisión antes de publicar.")
    pr = git.repo("pulls/" + str(saved["pr"]))
    if pr["merged"]:
        if not saved["merged"]:
            mark_merged(store, git, saved, pr["merge_commit_sha"])
        return
    if pr["state"] != "open" or pr["head"]["sha"] != saved["head"]:
        raise Conflict("El PR cambió fuera del taller. Revisa el pedido.")
    # GitHub protection rules remain authoritative. Reject any non-radio file in the PR.
    files = git.repo("pulls/" + str(saved["pr"]) + "/files")
    if not files or any(row["filename"] not in {CATALOG, DIAL} for row in files):
        raise Conflict("El PR contiene archivos fuera del catálogo de radio.")
    base, _ = git.content(CATALOG, git.main())
    if base != saved["base"]:
        raise Conflict("El catálogo de radio cambió desde la revisión. Actualiza el borrador.")
    merged = git.repo("pulls/" + str(saved["pr"]) + "/merge", "PUT",
                      {"sha": saved["head"], "merge_method": "squash"})
    if not merged.get("merged"):
        raise Conflict("GitHub no confirmó la publicación. Revisa las verificaciones del PR.")
    mark_merged(store, git, saved, merged["sha"])
    with store.connect(True) as db:
        store.audit(db, actor, "publish · PR #" + str(saved["pr"]))


def status(store, git, pid):
    with store.connect() as db:
        saved = db.execute("SELECT * FROM publications WHERE id=?", (pid,)).fetchone()
    if not saved:
        raise ValueError("Publicación desconocida.")
    if not saved["merged"] and saved["pr"]:
        pr = git.repo("pulls/" + str(saved["pr"]))
        if pr["merged"]:
            mark_merged(store, git, saved, pr["merge_commit_sha"])
            return status(store, git, pid)
    stage, error, version = saved["stage"], saved["error"], saved["version"]
    if saved["merged"] and stage != "deployed":
        runs = git.repo("actions/workflows/publish.yml/runs?" + urlencode({"head_sha": saved["merged"]}))["workflow_runs"]
        if runs:
            run = runs[0]
            for job in git.repo("actions/runs/" + str(run["id"]) + "/jobs")["jobs"]:
                step = next((step for step in job["steps"] if step["name"] == "Publicar"), None)
                if not step:
                    continue
                if step["conclusion"] == "success":
                    stage, error, version = "deployed", None, str(run["id"])
                elif job["status"] == "completed":
                    stage, error, version = "failed", "Roblox no confirmó la publicación. Verifica la clave y vuelve a ejecutar la publicación.", str(run["id"])
            with store.connect(True) as db:
                db.execute("UPDATE publications SET stage=?,error=?,version=?,updated=? WHERE id=?",
                           (stage, error, version, time.time(), pid))
    return {"id": pid, "stage": stage, "error": error, "run": version, "pr": saved["pr"]}


def retry_release(store, git, pid):
    entry = status(store, git, pid)
    if entry["stage"] != "failed" or not entry["run"]:
        raise Conflict("Solo se puede reintentar una ejecución que falló.")
    with store.connect() as db:
        saved = db.execute("SELECT merged FROM publications WHERE id=?", (pid,)).fetchone()
    if git.main() != saved["merged"]:
        raise Conflict("Hay una versión de main más reciente. Volver a ejecutar esta publicación podría reemplazarla.")
    git.repo("actions/runs/" + entry["run"] + "/rerun-failed-jobs", "POST", {})
    with store.connect(True) as db:
        db.execute("UPDATE publications SET stage='building',updated=? WHERE id=?", (time.time(), pid))


def import_catalog(store, git, actor):
    ref = git.main()
    base, raw = git.content(CATALOG, ref)
    with store.connect(True) as db:
        old = store.draft(db)
        if old["base"] == base:
            return
        # Preserve the full local state and refuse to guess in a concurrent external edit.
        if library.published_catalog(old["document"], require_assets=False) != library.published_catalog(old["published"], require_assets=False):
            raise Conflict("Hay borradores y cambios externos simultáneos. Exporta una copia y coordina la reconciliación con el administrador.")
        current = library.migrate(json.loads(raw))
        document = old["document"]
        tracks_by_asset = {variant["asset"]: tid for tid, track in document["songs"].items()
                           for variant in (track["original"], track["clean"]) if variant.get("asset")}
        song_keys = {}
        for tid, item in current["songs"].items():
            actual = tracks_by_asset.get(item["original"]["asset"], tid)
            song_keys[tid] = actual
            if actual in document["songs"]:
                previous = document["songs"][actual]
                for key in ("track", "artist", "duration", "gain", "startAt", "endAt", "enabled"):
                    if key in item:
                        previous[key] = item[key]
                    else:
                        previous.pop(key, None)
                previous["archived"] = False
            else:
                document["songs"][actual] = item
        station_keys = {s["name"].casefold(): sid for sid, s in document["stations"].items()}
        active = []
        for sid in current["order"]:
            item = current["stations"][sid]
            actual = station_keys.get(item["name"].casefold(), sid)
            active.append(actual)
            item["songs"] = [song_keys[tid] for tid in item["songs"]]
            document["stations"][actual] = item
        for sid in document["order"]:
            if sid not in active and document["stations"][sid]["status"] == "active":
                document["stations"][sid]["status"] = "archived"
        document.update(order=active + [sid for sid in document["order"] if sid not in active],
                        volume=current["volume"], hiddenArtists=current["hiddenArtists"])
        record = dump(document)
        db.execute("UPDATE draft SET base=?,document=?,published=?,revision=revision+1 WHERE id=1",
                   (base, record, record))
        store.audit(db, actor, "import_catalog")
