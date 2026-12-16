"""Durable queue runner. Start one per data volume, independently of web requests."""
import fcntl
import json
import os
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

STUDIO = Path(__file__).resolve().parent
sys.path.insert(0, str(STUDIO.parent))
import media
from store import Store, dump

RETENTION = 7 * 86400
MAX_CHECKPOINTS = 8
TIME_LIMIT = 45 * 60


class Cancelled(Exception):
    pass


class Retryable(Exception):
    pass


class Shutdown(BaseException):
    pass


def stop(_signal, _frame):
    raise Shutdown()


def heartbeat(store):
    (store.root / "worker.heartbeat").touch()


def stage(store, jid, name, folder, payload):
    with store.connect(True) as db:
        state = db.execute("SELECT state FROM jobs WHERE id=?", (jid,)).fetchone()["state"]
        if state == "cancelling":
            raise Cancelled()
        db.execute("UPDATE jobs SET stage=?,updated=? WHERE id=?", (name, time.time(), jid))
    task = store.tmp / (jid + ".json")
    task.write_text(dump(payload))
    env = dict(os.environ, OMP_NUM_THREADS=os.environ.get("RADIO_CPU_THREADS", "2"),
               MKL_NUM_THREADS=os.environ.get("RADIO_CPU_THREADS", "2"),
               RADIO_WORKER_PID=str(os.getpid()))
    command = [os.environ.get("RADIO_MODEL_PYTHON", sys.executable), str(STUDIO / "engine.py"), name, str(folder), str(task)]
    process = None
    try:
        process = subprocess.Popen(command, stdin=subprocess.DEVNULL, start_new_session=True, env=env)
        end = time.monotonic() + TIME_LIMIT
        while process.poll() is None:
            heartbeat(store)
            with store.connect() as db:
                state = db.execute("SELECT state FROM jobs WHERE id=?", (jid,)).fetchone()["state"]
            if state == "cancelling":
                raise Cancelled()
            if time.monotonic() > end:
                raise ValueError("La etapa excedió el tiempo máximo. Reintenta con un audio más corto.")
            time.sleep(1)
        if process.returncode in (-9, -15, 75):
            raise Retryable("El proceso se interrumpió. El taller intentará continuar.")
        if process.returncode:
            raise ValueError({"separate": "Demucs no pudo separar el audio. Revisa los modelos o la memoria del servidor.",
                              "transcribe": "WhisperX no pudo transcribir el audio. Revisa los modelos y el idioma.",
                              "render": "FFmpeg no pudo generar la versión limpia."}[name])
    finally:
        if process and process.poll() is None:
            os.killpg(process.pid, signal.SIGKILL)
            process.wait()
        task.unlink(missing_ok=True)


def run_job(store, job):
    jid = job["id"]
    folder = store.jobs / jid
    folder.mkdir(exist_ok=True, mode=0o700)
    payload = job["payload"]
    try:
        if job["kind"] == "analyze":
            source, _ = store.file(payload["file"])
            if not (folder / "stems.npz").is_file():
                with store.connect() as db:
                    checkpoints = db.execute("SELECT id FROM jobs WHERE kind='analyze' AND id!=? ORDER BY updated DESC", (jid,))
                    available = [row["id"] for row in checkpoints if (store.jobs / row["id"] / "stems.npz").exists()]
                for old in available[MAX_CHECKPOINTS - 1:]:
                    (store.jobs / old / "stems.npz").unlink(missing_ok=True)
                stage(store, jid, "separate", folder, {"source": str(source)})
            stage(store, jid, "transcribe", folder, payload)
            result = json.loads((folder / "transcript.json").read_text())
            filename = None
        else:
            stems = store.jobs / payload["analysis"] / "stems.npz"
            if not stems.is_file():
                raise ValueError("La separación caducó. Analiza la canción nuevamente.")
            # A hard link keeps the checkpoint alive if the review window expires during rendering.
            local = folder / "stems.npz"
            local.unlink(missing_ok=True)
            os.link(stems, local)
            try:
                stage(store, jid, "render", folder, payload)
            finally:
                local.unlink(missing_ok=True)
            filename = folder / "clean.mp3"
            result = media.probe(filename, "mp3", loudness=True)
        with store.connect(True) as db:
            if db.execute("SELECT state FROM jobs WHERE id=?", (jid,)).fetchone()["state"] == "cancelling":
                raise Cancelled()
            if filename:
                result["file"] = store.add_file(db, filename, "mp3", result)
            db.execute("UPDATE jobs SET state='done',stage='done',result=?,error=NULL,updated=? WHERE id=?",
                       (dump(result), time.time(), jid))
    except Retryable as error:
        retry = job["attempt"] < 2
        with store.connect(True) as db:
            db.execute("UPDATE jobs SET state=?,stage=?,error=?,updated=? WHERE id=?",
                       ("retry_wait" if retry else "failed", "retry_wait" if retry else "failed",
                        str(error) if retry else "El proceso falló tras tres intentos.", time.time() + (30 if retry else 0), jid))
    except (OSError, ValueError, Cancelled) as error:
        state = "cancelled" if isinstance(error, Cancelled) else "failed"
        message = None if state == "cancelled" else str(error) if isinstance(error, ValueError) else "No se pudo leer o guardar el audio."
        with store.connect(True) as db:
            db.execute("UPDATE jobs SET state=?,error=?,updated=? WHERE id=?", (state, message, time.time(), jid))
    finally:
        (folder / "clean.mp3").unlink(missing_ok=True)
        (folder / "clean.wav").unlink(missing_ok=True)
        (folder / "source.wav").unlink(missing_ok=True)
        (folder / "stems.pending.npz").unlink(missing_ok=True)


def clean(store):
    with store.connect(True) as db:
        threshold = time.time() - RETENTION
        db.execute("DELETE FROM job_attempts WHERE started<?", (time.time() - 86400,))
        jobs = db.execute("SELECT id FROM jobs WHERE state IN ('done','failed','cancelled') AND updated<?", (threshold,))
        for job in jobs:
            shutil.rmtree(store.jobs / job["id"], ignore_errors=True)
        for item in store.tmp.iterdir():
            if item.stat().st_mtime < time.time() - 3600:
                if item.is_dir():
                    shutil.rmtree(item, ignore_errors=True)
                else:
                    item.unlink(missing_ok=True)
        db.execute("DELETE FROM sessions WHERE expires<?", (time.time(),))
        # Preserve library files, historical saved versions and every file involved in an asset upload.
        # Unused render previews expire independently of the retained audio library.
        expired = db.execute("""
            SELECT json_extract(result, '$.file') AS hash FROM jobs
            WHERE kind='render' AND state='done' AND updated<?
              AND json_extract(result, '$.file') NOT IN (SELECT hash FROM retained UNION SELECT hash FROM assets)
              AND json_extract(result, '$.file') NOT IN (
                SELECT json_extract(result, '$.file') FROM jobs WHERE kind='render' AND state='done' AND updated>=?
              )
        """, (threshold, threshold)).fetchall()
        for row in expired:
            db.execute("DELETE FROM files WHERE hash=?", (row["hash"],))
        for item in store.files.iterdir():
            if not db.execute("SELECT 1 FROM files WHERE hash=?", (item.name,)).fetchone():
                item.unlink(missing_ok=True)


def main():
    store = Store(os.environ["RADIO_DATA"])
    with (store.root / "worker.lock").open("w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        store.recover()
        check_at = 0
        while True:
            heartbeat(store)
            if time.time() >= check_at:
                clean(store)
                check_at = time.time() + 300
            job = store.claim()
            if job:
                run_job(store, job)
            else:
                time.sleep(2)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    try:
        main()
    except Shutdown:
        pass
