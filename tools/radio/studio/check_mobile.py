"""Browser integration for the self-hosted workshop. Uses real APIs and isolated data."""
import os
import json
import tempfile
import threading

from playwright.sync_api import sync_playwright
from werkzeug.serving import make_server

from test_studio import CATALOG, LocalGitHub, audio_fixture, authenticated, create_app


def main():
    with tempfile.TemporaryDirectory() as directory:
        git = LocalGitHub()
        app = create_app({"TESTING": True, "RADIO_DATA": directory,
                          "RADIO_CLEANER_ENABLED": True, "GITHUB_CLIENT": git})
        server = make_server("127.0.0.1", 0, app, threaded=True)
        url = f"http://127.0.0.1:{server.server_port}"
        # The app checks the origin configured at startup.
        server.server_close()
        app = create_app({"TESTING": True, "RADIO_DATA": directory, "RADIO_ORIGIN": url,
                          "RADIO_CLEANER_ENABLED": True, "GITHUB_CLIENT": git})
        server = make_server("127.0.0.1", int(url.split(":")[-1]), app, threaded=True)
        store = app.extensions["radio_store"]
        store.seed(CATALOG, git.content("tools/radio/catalog.json", git.main())[0])
        (store.root / "worker.heartbeat").touch()
        token = authenticated(app)
        server_thread = threading.Thread(target=server.serve_forever, daemon=True)
        server_thread.start()
        try:
            with sync_playwright() as playwright:
                engine = os.environ.get("RADIO_BROWSER", "chromium")
                launch = {"headless": True}
                if engine == "chromium":
                    launch["args"] = ["--no-sandbox"]
                    if os.environ.get("CHROME_BIN"):
                        launch["executable_path"] = os.environ["CHROME_BIN"]
                browser = getattr(playwright, engine).launch(**launch)
                context = browser.new_context(**playwright.devices["iPhone 13"])
                context.add_cookies([{"name": "lacity_radio_sid", "value": token, "url": url}])
                page = context.new_page()
                errors = []
                page.on("pageerror", lambda error: errors.append(str(error)))
                page.goto(url)
                page.get_by_role("button", name="Nueva estación").click()
                page.get_by_label("Nombre", exact=True).fill("Bahía FM")
                page.get_by_label("Reproducir en el orden de esta lista").check()
                page.get_by_role("button", name="Guardar estación").click()
                page.get_by_role("button", name="Bahía FM").click()
                page.get_by_role("button", name="Añadir canción", exact=True).click()
                page.get_by_label("Título").fill("Prueba del iPhone")
                page.get_by_label("Artista", exact=True).fill("Firma de prueba")
                page.get_by_label("Archivo original").set_input_files({"name": "prueba.wav", "mimeType": "audio/wav",
                                                                       "buffer": audio_fixture()})
                page.get_by_label("Tengo autorización").check()
                page.get_by_role("button", name="Guardar canción").click()
                page.get_by_text("Prueba del iPhone", exact=True).wait_for()
                page.get_by_role("checkbox", name="Seleccionar Prueba del iPhone").check()
                page.get_by_role("button", name="Añadir a estación").click()
                page.get_by_label("Estación de destino").select_option(label="RASPA FM")
                page.get_by_role("button", name="Añadir", exact=True).click()
                page.get_by_role("button", name="Biblioteca", exact=True).click()
                page.get_by_role("searchbox").fill("Prueba del iPhone")
                page.get_by_text("RASPA FM, Bahía FM", exact=False).wait_for()
                with page.expect_response(lambda response: "/api/audio/" in response.url and response.status == 206):
                    page.get_by_role("button", name="Escuchar").click()
                page.locator("audio").wait_for()
                page.locator("#stop").click()
                page.get_by_role("button", name="Publicación").click()
                page.get_by_text("Nueva estación · Bahía FM").wait_for()
                page.get_by_role("button", name="Preparar publicación").click()
                page.get_by_text("Se solicitó la subida de los audios pendientes.", exact=False).wait_for()
                assert len(git.calls) == 1
                page.get_by_role("button", name="Song Cleaner", exact=True).click()
                page.get_by_role("button", name="Analizar canción").click()
                page.get_by_role("button", name="Empezar análisis").click()
                page.get_by_text("Análisis · En cola", exact=False).wait_for()
                with store.connect(True) as db:
                    marker = {"duration": 2, "words": [], "candidates": [
                        {"text": "Fragmento de prueba", "start": .6, "end": 1, "selected": True}]}
                    db.execute("UPDATE jobs SET state='done',stage='done',result=? WHERE kind='analyze'", (json.dumps(marker),))
                page.get_by_role("button", name="Revisar").click()
                page.get_by_label("Inicio (s)", exact=True).fill(".55")
                page.get_by_label("Palabra o fragmento", exact=True).fill("Revisión manual")
                page.get_by_role("button", name="Generar versión", exact=True).click()
                page.get_by_text("Versión limpia · En cola", exact=False).wait_for()
                with store.connect() as db:
                    intervals = json.loads(db.execute("SELECT payload FROM jobs WHERE kind='render'").fetchone()[0])["intervals"]
                assert intervals[0]["start"] == .55 and intervals[0]["text"] == "Revisión manual"
                for section in ["Estaciones", "Biblioteca", "Song Cleaner", "Publicación"]:
                    page.get_by_role("button", name=section, exact=True).click()
                    page.get_by_role("heading", name=section, exact=True).wait_for()
                    assert page.locator("html").evaluate("(element) => element.scrollWidth === innerWidth"), section
                browser.close()
                assert not errors, errors
        finally:
            server.shutdown()
            server_thread.join(timeout=5)
    print(f"Flujo HTTP y navegador {engine} correctos con dimensiones de iPhone 13.")


if __name__ == "__main__":
    main()
