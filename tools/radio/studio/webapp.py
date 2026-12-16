"""Same-origin API and mobile UI. The browser receives only an opaque session."""
import functools
import hashlib
import hmac
import json
import os
import re
import secrets
import sys
import tempfile
import time
from pathlib import Path
from urllib.parse import urlencode, urlsplit

from flask import Flask, g, jsonify, redirect, request, send_file
from werkzeug.exceptions import HTTPException

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import gestionar as radio
import library
import media
import publishing
from store import Conflict, MAX_UPLOAD, Store, dump, remaining_attempts, unpack

WEB = Path(__file__).resolve().parent / "web"
HEX = re.compile(r"[a-f0-9]{32}\Z")
HASH = re.compile(r"[a-f0-9]{64}\Z")
COOKIE = "lacity_radio_sid"
SESSION_SECONDS = 8 * 3600


def create_app(config=None):
    app = Flask(__name__, static_folder=None)
    app.config.update(
        MAX_CONTENT_LENGTH=MAX_UPLOAD + 65_536,
        RADIO_DATA=os.environ.get("RADIO_DATA"),
        RADIO_ORIGIN=os.environ.get("RADIO_ORIGIN", ""),
        RADIO_GITHUB_TOKEN=os.environ.get("RADIO_GITHUB_TOKEN", ""),
        RADIO_GITHUB_CLIENT=os.environ.get("RADIO_GITHUB_CLIENT", ""),
        RADIO_GITHUB_SECRET=os.environ.get("RADIO_GITHUB_SECRET", ""),
        RADIO_BRIDGE_TOKEN=os.environ.get("RADIO_BRIDGE_TOKEN", ""),
        RADIO_CLEANER_ENABLED=os.environ.get("RADIO_CLEANER_ENABLED") == "1",
    )
    if config:
        app.config.update(config)
    if not app.config["RADIO_DATA"]:
        raise RuntimeError("Set RADIO_DATA to a persistent private directory.")
    origin = app.config["RADIO_ORIGIN"].rstrip("/")
    if not app.testing and (urlsplit(origin).scheme != "https" or not urlsplit(origin).hostname or urlsplit(origin).path):
        raise RuntimeError("Set RADIO_ORIGIN to the HTTPS origin of Radio Studio.")
    store = Store(app.config["RADIO_DATA"])
    github = app.config.get("GITHUB_CLIENT") or publishing.GitHub(app.config["RADIO_GITHUB_TOKEN"])
    app.extensions["radio_store"] = store
    auth_cache = {}

    def set_cookie(response, name, value, ttl):
        response.set_cookie(name, value, max_age=ttl, secure=not app.testing, httponly=True,
                            samesite="Lax", path="/")
        return response

    def authorize(actor):
        entry = auth_cache.get(actor)
        if entry and entry[1] > time.monotonic():
            return entry[0]
        if len(auth_cache) >= 512:
            auth_cache.clear()
        result = github.permission(actor)
        auth_cache[actor] = (result, time.monotonic() + 45)
        return result

    @app.after_request
    def headers(response):
        response.headers.update({
            "Cache-Control": "no-store",
            "X-Content-Type-Options": "nosniff",
            "Referrer-Policy": "no-referrer",
            "Content-Security-Policy": "default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self'; "
                                       "media-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'",
        })
        return response

    def member(function):
        @functools.wraps(function)
        def authorized(*args, **kwargs):
            raw = request.cookies.get(COOKIE, "")
            if len(raw) != 43:
                return jsonify(error="Inicia sesión para entrar al taller."), 401
            with store.connect() as db:
                g.session = db.execute("SELECT * FROM sessions WHERE id=? AND expires>?",
                                       (hashlib.sha256(raw.encode()).hexdigest(), time.time())).fetchone()
            if not g.session:
                return jsonify(error="La sesión expiró. Vuelve a iniciar sesión."), 401
            g.actor = g.session["actor"]
            if not authorize(g.actor):
                return jsonify(error="Tu cuenta necesita permiso de escritura en LaCity."), 403
            if request.method == "POST" and request.headers.get("Origin") != origin:
                return jsonify(error="La solicitud debe iniciarse dentro del taller."), 403
            return function(*args, **kwargs)
        return authorized

    @app.errorhandler(ValueError)
    @app.errorhandler(KeyError)
    @app.errorhandler(TypeError)
    def invalid(error):
        if isinstance(error, publishing.RemoteError):
            code = 502 if error.status >= 500 else 409
        elif isinstance(error, Conflict):
            code = 409
        else:
            code = 400
        return jsonify(error=str(error) if isinstance(error, ValueError) else "Revisa los campos de la solicitud."), code

    @app.errorhandler(HTTPException)
    def http_exception(error):
        messages = {413: "El archivo debe pesar menos de 20 MB.", 404: "No encontramos lo que solicitaste."}
        return jsonify(error=messages.get(error.code, "La solicitud no es válida.")), error.code

    def read_body():
        data = request.get_json()
        radio.require(isinstance(data, dict), "Formato de solicitud inválido")
        return data

    def request_id(data):
        key = data["request"]
        radio.require(isinstance(key, str) and HEX.fullmatch(key), "Falta el identificador de la solicitud")
        return key

    @app.get("/")
    def home():
        return send_file(WEB / "index.html")

    @app.get("/app.js")
    def javascript():
        return send_file(WEB / "app.js", mimetype="text/javascript")

    @app.get("/style.css")
    def stylesheet():
        return send_file(WEB / "style.css")

    @app.get("/healthz")
    def health():
        return jsonify(ok=True)

    @app.get("/login")
    def login():
        client = app.config["RADIO_GITHUB_CLIENT"]
        if not client or not app.config["RADIO_GITHUB_SECRET"] or not app.config["RADIO_GITHUB_TOKEN"]:
            return jsonify(error="Falta configurar el acceso de colaboradores en el servidor."), 503
        state = secrets.token_urlsafe(32)
        params = urlencode({"client_id": client, "scope": "public_repo", "state": state,
                            "redirect_uri": origin + "/oauth/callback"})
        return set_cookie(redirect("https://github.com/login/oauth/authorize?" + params), "radio_oauth", state, 600)

    @app.get("/oauth/callback")
    def callback():
        state = request.args.get("state", "")
        expected = request.cookies.get("radio_oauth", "")
        if not state or not expected or not hmac.compare_digest(state, expected) or not request.args.get("code"):
            return jsonify(error="La sesión de inicio expiró. Vuelve al taller y repite el acceso."), 400
        token = publishing.oauth(request.args["code"], app.config["RADIO_GITHUB_CLIENT"],
                                 app.config["RADIO_GITHUB_SECRET"]).get("access_token")
        if not token:
            return jsonify(error="GitHub no autorizó la sesión."), 401
        actor = publishing.GitHub(token).query("/user")["login"]
        if not authorize(actor):
            return jsonify(error="Tu cuenta necesita permiso de escritura en LaCity."), 403
        raw = secrets.token_urlsafe(32)
        with store.connect(True) as db:
            db.execute("INSERT INTO sessions VALUES(?,?,?,?)",
                       (hashlib.sha256(raw.encode()).hexdigest(), actor, token, time.time() + SESSION_SECONDS))
        response = set_cookie(redirect("/"), COOKIE, raw, SESSION_SECONDS)
        response.delete_cookie("radio_oauth")
        return response

    @app.post("/api/logout")
    @member
    def logout():
        with store.connect(True) as db:
            db.execute("DELETE FROM sessions WHERE id=?", (g.session["id"],))
        response = jsonify(ok=True)
        response.delete_cookie(COOKIE)
        return response

    @app.get("/api/state")
    @member
    def state():
        with store.connect() as db:
            seeded = db.execute("SELECT 1 FROM draft").fetchone()
        if not seeded:
            base, raw = github.content(publishing.CATALOG, github.main())
            store.seed(json.loads(raw), base)
        with store.connect() as db:
            draft = store.draft(db)
            projected = publishing.projected_document(db, {"document": json.loads(dump(draft["document"]))})
            published = library.published_catalog(draft["published"], require_assets=False)
            pending = library.published_catalog(projected, require_assets=False)
            history = [dict(row) for row in db.execute("SELECT at,actor,action FROM history ORDER BY id DESC LIMIT 50")]
            jobs = [dict(row) for row in db.execute("SELECT id,track,kind,state,stage,actor,error,updated,created "
                                                    "FROM jobs ORDER BY created DESC LIMIT 100")]
            releases = [dict(row) for row in db.execute("SELECT id,stage,pr,error,updated FROM publications ORDER BY updated DESC LIMIT 30")]
            files = {row["hash"]: json.loads(row["metadata"]) for row in db.execute("SELECT hash,metadata FROM files")}
            assets = {row["hash"]: dict(row) for row in db.execute(
                "SELECT a.hash,a.state,a.asset,a.error,a.moderation,p.status AS permission FROM assets a "
                "LEFT JOIN asset_permissions p ON p.hash=a.hash")}
            quota = remaining_attempts(db)
            runtime = db.execute("SELECT * FROM runtime_checks ORDER BY checked DESC LIMIT 1").fetchone()
            availability = unpack(runtime, "result") if runtime else None
        heartbeat = store.root / "worker.heartbeat"
        worker = app.config["RADIO_CLEANER_ENABLED"] and heartbeat.exists() and time.time() - heartbeat.stat().st_mtime < 15
        return jsonify(actor=g.actor, revision=draft["revision"], library=draft["document"], history=history,
                       jobs=jobs, releases=releases, files=files, assets=assets, availability=availability, clean_online=worker, cleaner_quota=quota,
                       pending=(pending != published or draft["document"]["dictionary"] != draft["published"]["dictionary"]
                                or set(draft["document"]["songs"]) != set(draft["published"]["songs"])),
                       previous=published, projected=pending)

    @app.post("/api/change")
    @member
    def change():
        data = read_body()
        action = dict(data["action"])
        action.pop("file", None)
        return jsonify(store.change(g.actor, request_id(data), data["revision"], action))

    @app.post("/api/upload")
    @member
    def upload():
        data = json.loads(request.form["request"])
        key = request_id(data)
        action = dict(data["action"])
        radio.require(action.get("type") == "save_track" and data.get("rights") is True,
                      "Confirma que puedes usar el audio en LaCity.")
        media_file = request.files["audio"]
        extension = Path(media_file.filename).suffix.lower().lstrip(".")
        with tempfile.TemporaryDirectory(dir=store.tmp) as folder:
            path = Path(folder) / "audio"
            media_file.save(path)
            radio.require(0 < path.stat().st_size <= MAX_UPLOAD, "El archivo debe pesar menos de 20 MB.")
            metadata = media.probe(path, extension, loudness=True)
            return jsonify(store.change(g.actor, key, data["revision"], action, (path, extension, metadata)))

    def audio_response(digest, download=False):
        radio.require(HASH.fullmatch(digest), "Archivo inválido")
        path, info = store.file(digest)
        return send_file(path, mimetype=media.TYPES[info["ext"]][1], conditional=True,
                         as_attachment=download, download_name="LaCity." + info["ext"])

    @app.get("/api/audio/<digest>")
    @member
    def audio(digest):
        return audio_response(digest, request.args.get("download") == "1")

    @app.get("/api/jobs/<jid>")
    @member
    def job_detail(jid):
        with store.connect() as db:
            row = db.execute("SELECT * FROM jobs WHERE id=?", (jid,)).fetchone()
            radio.require(row is not None, "No se encuentra el trabajo.")
            return jsonify(unpack(row, "payload", "result"))

    @app.post("/api/jobs")
    @member
    def job_create():
        data = read_body()
        key = request_id(data)
        radio.require(app.config["RADIO_CLEANER_ENABLED"], "Song Cleaner aún no está conectado al servidor de procesamiento.")
        with store.connect(True) as db:
            previous = db.execute("SELECT result FROM history WHERE request=? AND actor=?", (key, g.actor)).fetchone()
            if previous:
                return jsonify(json.loads(previous["result"]))
            draft = store.draft(db)
            recipe = draft["document"]
            tid = data["song"]
            track = recipe["songs"].get(tid)
            radio.require(track and not track["archived"] and track["original"].get("file"),
                          "Añade el archivo original autorizado a la canción.")
            digest = track["original"]["file"]
            kind = data["kind"]
            if kind == "analyze":
                lang = data.get("language", "mixed")
                radio.require(lang in {"es", "en", "mixed", "auto"}, "Idioma inválido")
                payload = {"file": digest, "language": lang, "dictionary": recipe["dictionary"]}
            else:
                radio.require(kind == "render", "Tipo de trabajo inválido")
                row = db.execute("SELECT * FROM jobs WHERE id=? AND track=? AND kind='analyze' AND state='done'",
                                 (data["analysis"], tid)).fetchone()
                radio.require(row and json.loads(row["payload"])["file"] == digest, "Analiza primero este audio.")
                mode = data.get("mode", "mute")
                radio.require(mode in {"mute", "bleep"}, "Modo inválido")
                duration = json.loads(row["result"])["duration"]
                intervals = data["intervals"]
                radio.require(isinstance(intervals, list) and len(intervals) <= 500, "Máximo 500 fragmentos.")
                clean_intervals = []
                for interval in intervals:
                    start = radio.number(interval["start"], 0, duration)
                    end = radio.number(interval["end"], 0, duration + 0.01)
                    radio.require(end > start and type(interval["selected"]) is bool, "Revisa el inicio y el final del fragmento.")
                    clean_intervals.append({"text": radio.string(interval["text"], 120, empty=True),
                                            "start": start, "end": end, "selected": interval["selected"]})
                radio.require(any(x["selected"] for x in clean_intervals), "Selecciona al menos un fragmento para censurar.")
                payload = {"analysis": row["id"], "file": digest, "intervals": clean_intervals, "mode": mode}
            jid = store.enqueue(db, tid, kind, g.actor, payload)
            store.audit(db, g.actor, kind + " · " + track["track"], key, {"id": jid})
            return jsonify(id=jid), 202

    @app.post("/api/jobs/<jid>")
    @member
    def job_action(jid):
        data = read_body()
        with store.connect(True) as db:
            row = db.execute("SELECT * FROM jobs WHERE id=?", (jid,)).fetchone()
            radio.require(row is not None, "No se encuentra el trabajo.")
            job = unpack(row, "payload", "result")
            state = job["state"]
            action = data["action"]
            if action == "cancel":
                radio.require(state in {"queued", "running", "cancelling", "cancelled", "retry_wait"}, "El trabajo ya terminó.")
                updated = "cancelling" if state in {"running", "cancelling"} else "cancelled"
                db.execute("UPDATE jobs SET state=?,updated=? WHERE id=?", (updated, time.time(), jid))
            elif action == "retry":
                radio.require(state in {"failed", "cancelled", "queued", "running"}, "El trabajo ya terminó.")
                if state in {"failed", "cancelled"}:
                    db.execute("UPDATE jobs SET state='queued',stage='queued',error=NULL,attempt=0,updated=? WHERE id=?",
                               (time.time(), jid))
            elif action == "save":
                radio.require(state == "done" and job["kind"] == "render", "La versión limpia aún no está lista.")
                draft = store.draft(db)
                track = draft["document"]["songs"][job["track"]]
                radio.require(not track["archived"] and track["original"].get("file") == job["payload"]["file"],
                              "La canción cambió desde el análisis.")
                digest = job["result"]["file"]
                if track["clean"].get("file") != digest:
                    db.execute("INSERT OR IGNORE INTO retained VALUES(?)", (digest,))
                    track["clean"] = {"file": digest, "job": jid}
                    store.write(db, draft["document"])
                    store.audit(db, g.actor, "save_clean · " + track["track"])
            else:
                raise ValueError("Acción desconocida")
        return jsonify(ok=True)

    @app.post("/api/publication/prepare")
    @member
    def prepare_publication():
        return jsonify(publishing.prepare(store, github, g.actor))

    @app.post("/api/publication/import")
    @member
    def import_publication():
        publishing.import_catalog(store, github, g.actor)
        return jsonify(ok=True)

    @app.get("/api/publication/<pid>")
    @member
    def publication_status(pid):
        return jsonify(publishing.status(store, github, pid))

    @app.post("/api/publication/<pid>")
    @member
    def publish(pid):
        action = read_body()["action"]
        if action == "publish":
            publishing.publish(store, publishing.GitHub(g.session["token"]), g.actor, pid)
        elif action == "retry":
            publishing.retry_release(store, github, pid)
        else:
            raise ValueError("Acción desconocida")
        return jsonify(publishing.status(store, github, pid))

    @app.post("/api/asset/<digest>")
    @member
    def refresh_asset(digest):
        radio.require(HASH.fullmatch(digest), "Archivo inválido")
        with store.connect(True) as db:
            asset = db.execute("SELECT * FROM assets WHERE hash=?", (digest,)).fetchone()
            radio.require(asset and (asset["operation"] or asset["asset"]), "Roblox aún no devolvió un ID de operación.")
            if time.time() - asset["updated"] < 30:
                return jsonify(ok=True)
            db.execute("UPDATE assets SET updated=? WHERE hash=?", (time.time(), digest))
        try:
            github.dispatch_audio(digest, "refresh")
        except publishing.RemoteError:
            with store.connect(True) as db:
                db.execute("UPDATE assets SET updated=0 WHERE hash=?", (digest,))
            raise
        return jsonify(ok=True), 202

    def bridge(function):
        @functools.wraps(function)
        def verified(digest):
            key = app.config["RADIO_BRIDGE_TOKEN"]
            token = request.headers.get("Authorization", "")
            if not key or not hmac.compare_digest(token, "Bearer " + key):
                return jsonify(error="Integración no autorizada."), 403
            radio.require(HASH.fullmatch(digest), "Archivo inválido")
            return function(digest)
        return verified

    @app.post("/bridge/runtime/<digest>")
    @bridge
    def bridge_runtime(digest):
        data = read_body()
        commit = data["commit"]
        version = data["version"]
        results = data["assets"]
        radio.require(re.fullmatch(r"[a-f0-9]{40}", commit) and hashlib.sha256(commit.encode()).hexdigest() == digest
                      and type(version) is int and version > 0, "Versión inválida")
        radio.require(isinstance(results, dict) and len(results) <= library.MAX_SONGS
                      and all(radio.ASSET.fullmatch(asset) and type(available) is bool
                              for asset, available in results.items()), "Resultados inválidos")
        with store.connect(True) as db:
            db.execute("INSERT INTO runtime_checks VALUES(?,?,?,?) ON CONFLICT(commit_sha) DO UPDATE "
                       "SET version=excluded.version,result=excluded.result,checked=excluded.checked",
                       (commit, version, dump(results), time.time()))
        return jsonify(ok=True)

    @app.get("/bridge/audio/<digest>")
    @bridge
    def bridge_audio(digest):
        return audio_response(digest)

    @app.post("/bridge/asset/<digest>")
    @bridge
    def bridge_asset(digest):
        data = read_body()
        action = data["action"]
        with store.connect(True) as db:
            row = db.execute("SELECT * FROM assets WHERE hash=?", (digest,)).fetchone()
            radio.require(row is not None, "No hay una subida programada para este archivo.")
            result = dict(row)
            if action == "claim":
                if row["state"] == "queued":
                    db.execute("UPDATE assets SET state='posting',updated=? WHERE hash=?", (time.time(), digest))
                    result["claimed"] = True
                    draft = store.draft(db)["document"]
                    result["title"] = next((t["track"] for t in draft["songs"].values()
                                            if any(t[v].get("file") == digest for v in ("original", "clean"))), "LaCity Radio")
                return jsonify(result)
            if action == "status":
                return jsonify(result)
            if action == "operation":
                op = data["operation"]
                radio.require(re.fullmatch(r"operations/[a-zA-Z0-9_-]+", op) and row["state"] in {"posting", "operation"}
                              and row["operation"] in (None, op), "Operación inválida")
                db.execute("UPDATE assets SET operation=?,state='operation',updated=? WHERE hash=?", (op, time.time(), digest))
            elif action == "uploaded":
                asset = data["asset"]
                radio.require(radio.ASSET.fullmatch(asset) and row["operation"] and row["asset"] in (None, asset),
                              "Asset inválido")
                db.execute("UPDATE assets SET asset=?,state='uploaded',moderation=coalesce(moderation,'pending'),error=NULL,updated=? WHERE hash=?",
                           (asset, time.time(), digest))
            elif action == "moderation":
                value = data["moderation"]
                radio.require(row["asset"] and value in {"pending", "approved", "rejected", "unknown"}, "Estado inválido")
                db.execute("UPDATE assets SET moderation=?,updated=? WHERE hash=?", (value, time.time(), digest))
            elif action == "permission":
                value = data["permission"]
                radio.require(row["asset"] and value in {"granted", "unknown"}, "Permiso inválido")
                db.execute("INSERT INTO asset_permissions VALUES(?,?) ON CONFLICT(hash) DO UPDATE SET status=excluded.status",
                           (digest, value))
            elif action in {"failed", "uncertain", "retryable"}:
                radio.require(row["state"] in {"posting", "operation", "uncertain", "queued"} and not row["asset"],
                              "El archivo ya tiene un asset.")
                error = radio.string(data["error"], 300)
                state = "queued" if action == "retryable" and not row["operation"] else action
                db.execute("UPDATE assets SET state=?,error=?,updated=? WHERE hash=?", (state, error, time.time(), digest))
            else:
                raise ValueError("Acción desconocida")
            return jsonify(ok=True)

    return app
