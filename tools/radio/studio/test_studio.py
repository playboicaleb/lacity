import hashlib
import io
import json
import math
import secrets
import shutil
import struct
import sys
import tempfile
import time
import unittest
import wave
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import gestionar
import library
import publishing
from webapp import create_app

CATALOG = json.loads(gestionar.CAT.read_text())


class LocalGitHub:
    def __init__(self):
        self.head = "a" * 40
        self.tree = {
            publishing.CATALOG: json.dumps(CATALOG),
            publishing.DIAL: gestionar.DIAL.read_text(),
        }
        self.refs = {}
        self.branches = {}
        self.pulls = []
        self.calls = []
        self.fail_dispatch = False

    def main(self):
        return self.head

    def content(self, path, tree):
        content = self.tree[path] if tree == self.head else self.branches[tree][path]
        return hashlib.sha1(content.encode()).hexdigest(), content

    def permission(self, actor):
        return actor == "colaborador"

    def dispatch_audio(self, digest, mode):
        self.calls.append((digest, mode))
        if self.fail_dispatch:
            raise publishing.RemoteError(503, "No se pudo enviar el pedido")

    def repo(self, path, method="GET", body=None):
        if path.startswith("git/commits/"):
            return {"tree": {"sha": self.head}}
        if path == "git/trees":
            self.branches["prepared-tree"] = {row["path"]: row["content"] for row in body["tree"]}
            return {"sha": "prepared-tree"}
        if path == "git/commits":
            return {"sha": body["tree"]}
        if path == "git/refs":
            self.refs[body["ref"]] = body["sha"]
            return {}
        if path.startswith("pulls?"):
            return self.pulls
        if path == "pulls":
            self.pulls.append({"number": 1, "head": {"sha": self.refs["refs/heads/" + body["head"]]},
                               "state": "open", "merged": False})
            return self.pulls[0]
        if path == "pulls/1":
            return self.pulls[0]
        if path == "pulls/1/files":
            return [{"filename": publishing.CATALOG}, {"filename": publishing.DIAL}]
        if path == "pulls/1/merge":
            self.head = "b" * 40
            self.tree = self.branches[body["sha"]]
            self.pulls[0].update(state="closed", merged=True, merge_commit_sha=self.head)
            return {"merged": True, "sha": self.head}
        if path.startswith("actions/workflows/publish.yml/runs?"):
            return {"workflow_runs": [{"id": 1}]}
        if path == "actions/runs/1/jobs":
            return {"jobs": [{"status": "completed", "steps": [{"name": "Publicar", "conclusion": "success"}]}]}
        raise AssertionError(path)


def audio_fixture():
    stream = io.BytesIO()
    with wave.open(stream, "wb") as audio:
        audio.setparams((1, 2, 16000, 32000, "NONE", ""))
        values = (int(4000 * math.sin(2 * math.pi * 330 * i / 16000)) for i in range(32000))
        audio.writeframes(struct.pack("<32000h", *values))
    return stream.getvalue()


def authenticated(app, actor="colaborador"):
    token = secrets.token_urlsafe(32)
    with app.extensions["radio_store"].connect(True) as db:
        db.execute("INSERT INTO sessions VALUES(?,?,?,?)",
                   (hashlib.sha256(token.encode()).hexdigest(), actor, "test-oauth", time.time() + 600))
    return token


class Studio(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.git = LocalGitHub()
        self.app = create_app({"TESTING": True, "RADIO_DATA": self.temp.name, "RADIO_ORIGIN": "https://radio.local",
                               "RADIO_BRIDGE_TOKEN": "integration", "RADIO_CLEANER_ENABLED": True, "GITHUB_CLIENT": self.git})
        self.store = self.app.extensions["radio_store"]
        self.c = self.app.test_client()
        self.c.set_cookie("lacity_radio_sid", authenticated(self.app))
        self.headers = {"Origin": "https://radio.local"}
        self.bridge = {"Authorization": "Bearer integration"}
        self.initial = self.state()

    def tearDown(self):
        self.temp.cleanup()

    def state(self):
        return self.c.get("/api/state").json

    def post(self, path, payload, status=200, headers=None):
        response = self.c.post(path, json=payload, headers=headers or self.headers)
        self.assertEqual(response.status_code, status, response.get_data(as_text=True))
        return response.json

    def change(self, type_, **payload):
        return self.post("/api/change", {"request": library.identifier(), "revision": self.state()["revision"],
                                         "action": {"type": type_, **payload}})["id"]

    def song(self, station=None):
        return self.change("save_track", station=station, data={"track": "Dedicada", "artist": "Caleb",
                                                               "audio": "rbxassetid://99901234", "genre": "Trap"})

    def upload(self, station=None):
        data = {"request": library.identifier(), "rights": True, "revision": self.state()["revision"],
                "action": {"type": "save_track", "station": station, "data": {"track": "Prueba original"}}}
        result = self.c.post("/api/upload", data={"request": json.dumps(data), "audio": (io.BytesIO(audio_fixture()), "audio.wav")},
                             headers=self.headers)
        self.assertEqual(result.status_code, 200, result.get_data(as_text=True))
        return result.json["id"]

    def test_migration(self):
        draft = self.initial["library"]
        self.assertEqual(sum(len(s["songs"]) for s in CATALOG["stations"]), len(draft["songs"]))
        self.assertEqual(gestionar.render(CATALOG), gestionar.render(library.published_catalog(draft)))
        self.assertTrue((self.store.root / "catalog-before-migration.json").exists())

    def test_draft_station_song_prepare_merge_and_verify(self):
        station = self.change("save_station", name="Estación de prueba", ordered=True)
        tid = self.song(station)
        self.assertIn(tid, self.state()["library"]["stations"][station]["songs"])
        result = self.post("/api/publication/prepare", {})
        self.assertEqual(result["stage"], "review")
        self.assertEqual(result["id"], self.post("/api/publication/prepare", {})["id"])
        self.assertEqual(len(self.git.pulls), 1)
        with patch.object(publishing, "GitHub", return_value=self.git):
            released = self.post("/api/publication/" + result["id"], {"action": "publish"})
        self.assertEqual(released["stage"], "deployed")
        catalog = json.loads(self.git.tree[publishing.CATALOG])
        self.assertEqual(catalog["stations"][-1]["songs"][0]["audio"], "rbxassetid://99901234")
        self.assertEqual(self.git.calls, [])

    def test_station_reorder_and_transfer(self):
        first, second = self.initial["library"]["order"][:2]
        tid = self.initial["library"]["stations"][first]["songs"][0]
        original = self.initial["library"]["songs"][tid]["original"]["asset"]
        self.change("add", station=second, songs=[tid])
        draft = self.state()["library"]
        self.assertIn(tid, draft["stations"][first]["songs"])
        self.assertIn(tid, draft["stations"][second]["songs"])
        self.change("move", station=second, **{"from": first, "songs": [tid]})
        self.assertNotIn(tid, self.state()["library"]["stations"][first]["songs"])
        self.change("visibility", songs=[tid], value=False)
        self.assertNotIn(original, gestionar.render(library.published_catalog(self.state()["library"])))
        self.change("visibility", songs=[tid], value=True)
        self.assertIn(original, gestionar.render(library.published_catalog(self.state()["library"])))
        self.change("station_status", station=second, status="archived")
        self.change("station_status", station=second, status="active")
        self.change("station_status", station=second, status="deleted")
        self.assertEqual(original, self.state()["library"]["songs"][tid]["original"]["asset"])
        self.change("archive_track", songs=[tid], value=True)
        self.change("archive_track", songs=[tid], value=False)
        self.assertFalse(self.state()["library"]["songs"][tid]["archived"])
        self.assertEqual(self.git.calls, [])

    def test_request_id_revision_and_authorization(self):
        data = {"request": library.identifier(), "revision": 0, "action": {"type": "save_station", "name": "Única"}}
        first = self.post("/api/change", data)
        self.assertEqual(first, self.post("/api/change", data))
        self.post("/api/change", dict(data, request=library.identifier()), 409)
        self.post("/api/change", data, 403, {"Origin": "https://foreign.local"})
        other = self.app.test_client()
        self.assertEqual(other.get("/api/state").status_code, 401)
        other.set_cookie("lacity_radio_sid", authenticated(self.app, "visitante"))
        self.assertEqual(other.get("/api/state").status_code, 403)

    @unittest.skipUnless(shutil.which("ffmpeg") and shutil.which("ffprobe"), "FFmpeg required")
    def test_upload_resume_idempotency(self):
        sid = self.change("save_station", name="Pistas")
        tid = self.upload(sid)
        digest = self.state()["library"]["songs"][tid]["original"]["file"]
        response = self.c.get("/api/audio/" + digest, headers={"Range": "bytes=0-99"})
        self.assertEqual(response.status_code, 206)
        self.assertEqual(len(response.data), 100)
        response.close()
        self.git.fail_dispatch = True
        self.post("/api/publication/prepare", {}, 502)
        self.git.fail_dispatch = False
        self.assertEqual(self.post("/api/publication/prepare", {})["stage"], "audio")
        endpoint = "/bridge/asset/" + digest
        self.assertTrue(self.post(endpoint, {"action": "claim"}, headers=self.bridge)["claimed"])
        self.assertFalse(self.post(endpoint, {"action": "claim"}, headers=self.bridge).get("claimed", False))
        self.post(endpoint, {"action": "operation", "operation": "operations/test"}, headers=self.bridge)
        self.post(endpoint, {"action": "uploaded", "asset": "rbxassetid://9990321"}, headers=self.bridge)
        self.assertEqual(self.post("/api/publication/prepare", {})["stage"], "review")
        self.assertEqual(self.git.calls, [(digest, "upload"), (digest, "upload")])

    @unittest.skipUnless(shutil.which("ffmpeg") and shutil.which("ffprobe"), "FFmpeg required")
    def test_recover_review_and_save(self):
        tid = self.upload()
        original = self.state()["library"]["songs"][tid]["original"]["file"]
        self.assertEqual(audio_fixture(), (self.store.files / original).read_bytes())
        analysis = self.post("/api/jobs", {"song": tid, "kind": "analyze", "request": library.identifier()}, 202)["id"]
        claimed = self.store.claim()
        self.assertEqual(analysis, claimed["id"])
        self.store.recover()
        self.assertEqual(analysis, self.store.claim()["id"])
        review = {"duration": 2, "words": [], "candidates": [{"text": "censura", "start": .8, "end": 1.2, "selected": True}]}
        with self.store.connect(True) as db:
            db.execute("UPDATE jobs SET state='done',result=? WHERE id=?", (json.dumps(review), analysis))
        render = self.post("/api/jobs", {"song": tid, "kind": "render", "analysis": analysis, "request": library.identifier(),
                                        "intervals": [{"text": "censura", "start": .5, "end": 1.3, "selected": True}]}, 202)["id"]
        self.assertEqual(self.c.get("/api/jobs/" + render).json["payload"]["intervals"][0]["start"], .5)
        self.post("/api/jobs/" + render, {"action": "cancel"})
        self.post("/api/jobs/" + render, {"action": "retry"})
        with self.store.connect(True) as db:
            # The model integration runs independently from this storage transition test.
            converted = self.store.tmp / "fixture.wav"
            converted.write_bytes(audio_fixture() + b"\0")
            output = self.store.add_file(db, converted, "wav", {"duration": 2})
            db.execute("UPDATE jobs SET state='done',result=? WHERE id=?", (json.dumps({"file": output}), render))
        self.post("/api/jobs/" + render, {"action": "save"})
        self.post("/api/jobs/" + render, {"action": "save"})
        track = self.state()["library"]["songs"][tid]
        self.assertEqual(track["original"]["file"], original)
        self.assertEqual(track["clean"]["file"], output)
        self.assertNotEqual(output, original)
        self.change("version", songs=[tid], variant="clean")
        self.assertEqual(self.state()["library"]["songs"][tid]["variant"], "clean")


if __name__ == "__main__":
    unittest.main()
