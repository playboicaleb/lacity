"""Transactional shared drafts, journal, uploads, and recoverable background jobs."""
import contextlib
import hashlib
import json
import os
import shutil
import sqlite3
import time
from pathlib import Path

import library

MAX_UPLOAD = 19_900_000
MAX_BYTES = int(os.environ.get("RADIO_STORAGE_BYTES", 2_000_000_000))


def dump(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"), allow_nan=False)


def unpack(row, *keys):
    result = dict(row)
    for key in keys:
        result[key] = json.loads(result[key]) if result[key] is not None else None
    return result


DAILY_ATTEMPTS = 24


def remaining_attempts(db):
    used = db.execute("SELECT count(*) FROM job_attempts WHERE started>=?", (time.time() - 86400,)).fetchone()[0]
    return max(0, DAILY_ATTEMPTS - used)


class Store:
    def __init__(self, root):
        self.root = Path(root).resolve()
        self.root.mkdir(exist_ok=True, parents=True, mode=0o700)
        self.files = self.root / "audio"
        self.jobs = self.root / "jobs"
        self.tmp = self.root / "tmp"
        for folder in (self.files, self.jobs, self.tmp):
            folder.mkdir(exist_ok=True, mode=0o700)
        self.db = self.root / "studio.sqlite"
        with self.connect() as db:
            db.executescript("""
                PRAGMA journal_mode = WAL;
                CREATE TABLE IF NOT EXISTS draft (
                    id INTEGER PRIMARY KEY CHECK(id=1), revision INTEGER NOT NULL, document TEXT NOT NULL,
                    base TEXT NOT NULL, published TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS history (
                    id INTEGER PRIMARY KEY, at TEXT NOT NULL, actor TEXT NOT NULL, action TEXT NOT NULL,
                    request TEXT UNIQUE, result TEXT
                );
                CREATE TABLE IF NOT EXISTS files (
                    hash TEXT PRIMARY KEY, ext TEXT NOT NULL, bytes INTEGER NOT NULL, metadata TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS retained (
                    hash TEXT PRIMARY KEY
                );
                CREATE TABLE IF NOT EXISTS jobs (
                    id TEXT PRIMARY KEY, track TEXT NOT NULL, kind TEXT NOT NULL, actor TEXT NOT NULL,
                    payload TEXT NOT NULL, result TEXT, state TEXT NOT NULL, stage TEXT NOT NULL,
                    error TEXT, attempt INTEGER NOT NULL DEFAULT 0, created REAL NOT NULL, updated REAL NOT NULL
                );
                CREATE INDEX IF NOT EXISTS jobs_state ON jobs(state, created);
                CREATE TABLE IF NOT EXISTS job_attempts (started REAL NOT NULL);
                CREATE INDEX IF NOT EXISTS job_attempts_time ON job_attempts(started);
                CREATE TABLE IF NOT EXISTS assets (
                    hash TEXT PRIMARY KEY, state TEXT NOT NULL, operation TEXT, asset TEXT, moderation TEXT,
                    error TEXT, updated REAL NOT NULL
                );
                CREATE TABLE IF NOT EXISTS publications (
                    id TEXT PRIMARY KEY, base TEXT NOT NULL, snapshot TEXT NOT NULL, actor TEXT NOT NULL,
                    revision INTEGER NOT NULL, stage TEXT NOT NULL, pr INTEGER, head TEXT, merged TEXT,
                    version TEXT, error TEXT, updated REAL NOT NULL
                );
                CREATE TABLE IF NOT EXISTS asset_permissions (
                    hash TEXT PRIMARY KEY, status TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS runtime_checks (
                    commit_sha TEXT PRIMARY KEY, version INTEGER NOT NULL, result TEXT NOT NULL,
                    checked REAL NOT NULL
                );
                CREATE TABLE IF NOT EXISTS sessions (
                    id TEXT PRIMARY KEY, actor TEXT NOT NULL, token TEXT NOT NULL, expires REAL NOT NULL
                );
            """)
        self.db.chmod(0o600)

    @contextlib.contextmanager
    def connect(self, write=False):
        db = sqlite3.connect(self.db, timeout=15)
        db.row_factory = sqlite3.Row
        try:
            if write:
                db.execute("BEGIN IMMEDIATE")
            yield db
            db.commit()
        except BaseException:
            db.rollback()
            raise
        finally:
            db.close()

    def seed(self, catalog, base):
        document = dump(library.migrate(catalog))
        with self.connect(True) as db:
            if db.execute("SELECT 1 FROM draft").fetchone():
                return
            backup = self.root / "catalog-before-migration.json"
            if not backup.exists():
                with backup.open("x", encoding="utf-8") as file:
                    file.write(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n")
                backup.chmod(0o600)
            db.execute("INSERT INTO draft VALUES(1, 0, ?, ?, ?)", (document, base, document))

    def draft(self, db):
        row = db.execute("SELECT * FROM draft WHERE id=1").fetchone()
        if row is None:
            raise ValueError("Falta inicializar el catálogo desde el repositorio.")
        return unpack(row, "document", "published")

    def audit(self, db, actor, action, request_id=None, result=None):
        db.execute("INSERT INTO history(at,actor,action,request,result) VALUES(?,?,?,?,?)",
                   (library.now(), actor, action, request_id, dump(result)))

    def write(self, db, document):
        db.execute("UPDATE draft SET revision=revision+1,document=? WHERE id=1", (dump(document),))

    def change(self, actor, request_id, revision, action, upload=None):
        with self.connect(True) as db:
            previous = db.execute("SELECT result,actor FROM history WHERE request=?", (request_id,)).fetchone()
            if previous:
                if previous["actor"] != actor:
                    raise ValueError("Identificador de solicitud duplicado")
                return json.loads(previous["result"])
            draft = self.draft(db)
            if type(revision) is not int or revision != draft["revision"]:
                raise Conflict("Otro colaborador guardó cambios. Se actualizó el catálogo. Revisa y vuelve a guardar.")
            if upload:
                contents, extension, metadata = upload
                action["file"] = self.add_file(db, contents, extension, metadata)
                action["data"]["duration"] = metadata["duration"]
            target = library.apply(draft["document"], action)
            if upload:
                db.execute("INSERT OR IGNORE INTO retained VALUES(?)", (action["file"],))
            self.write(db, draft["document"])
            result = {"id": target, "revision": revision + 1}
            self.audit(db, actor, action["type"] + (f" · {target}" if target else ""), request_id, result)
            return result

    def add_file(self, db, path, extension, metadata):
        size = path.stat().st_size
        if size <= 0 or size > MAX_UPLOAD:
            raise ValueError("El archivo supera el límite de audio.")
        with path.open("rb") as source:
            digest = hashlib.file_digest(source, "sha256").hexdigest()
        if db.execute("SELECT 1 FROM files WHERE hash=?", (digest,)).fetchone():
            return digest
        used = db.execute("SELECT coalesce(sum(bytes),0) FROM files").fetchone()[0]
        if used + size > MAX_BYTES:
            raise ValueError("Se alcanzó el límite de almacenamiento de la biblioteca.")
        destination = self.files / digest
        pending = self.tmp / library.identifier()
        try:
            shutil.copyfile(path, pending)
            os.chmod(pending, 0o600)
            os.replace(pending, destination)
        finally:
            pending.unlink(missing_ok=True)
        db.execute("INSERT INTO files VALUES(?,?,?,?)", (digest, extension, size, dump(metadata)))
        return digest

    def file(self, digest):
        with self.connect() as db:
            row = db.execute("SELECT * FROM files WHERE hash=?", (digest,)).fetchone()
        if row is None:
            raise ValueError("No se encuentra el archivo de audio.")
        return self.files / row["hash"], unpack(row, "metadata")

    def enqueue(self, db, track, kind, actor, payload):
        if not remaining_attempts(db):
            raise ValueError("Se alcanzó la cuota del taller. La cola se reanuda al liberarse cupo en las siguientes 24 horas.")
        busy = db.execute("SELECT count(*) FROM jobs WHERE state IN ('queued','running','cancelling','retry_wait')").fetchone()[0]
        if busy >= 10:
            raise ValueError("La cola está llena. Vuelve a intentarlo cuando termine un trabajo.")
        jid = library.identifier()
        at = time.time()
        db.execute("INSERT INTO jobs(id,track,kind,actor,payload,state,stage,created,updated) VALUES(?,?,?,?,?,'queued','queued',?,?)",
                   (jid, track, kind, actor, dump(payload), at, at))
        return jid

    def recover(self):
        with self.connect(True) as db:
            db.execute("UPDATE jobs SET state='queued',stage='recovered',updated=? WHERE state='running' AND attempt<3", (time.time(),))
            db.execute("UPDATE jobs SET state='failed',error='El servidor interrumpió el trabajo varias veces.',updated=? WHERE state='running'", (time.time(),))
            db.execute("UPDATE jobs SET state='cancelled',updated=? WHERE state='cancelling'", (time.time(),))

    def claim(self):
        with self.connect(True) as db:
            clock = time.time()
            if not remaining_attempts(db):
                return None
            row = db.execute("SELECT * FROM jobs WHERE state='queued' OR (state='retry_wait' AND updated<=?) "
                             "ORDER BY created LIMIT 1", (clock,)).fetchone()
            if row is None:
                return None
            db.execute("INSERT INTO job_attempts VALUES(?)", (clock,))
            db.execute("UPDATE jobs SET state='running',stage='starting',attempt=attempt+1,updated=? WHERE id=?", (clock, row["id"]))
            return unpack(row, "payload", "result")


class Conflict(ValueError):
    pass
