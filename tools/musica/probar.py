"""Corre los scripts de Roblox con servicios simulados. Uso: probar.py RUTA_DE_LUAU"""
import subprocess, sys, tempfile
from pathlib import Path

AQUI = Path(__file__).resolve().parent
RAIZ = AQUI.parent.parent / "src"
FUENTES = {
    "Config": "musica/Compartido/Config.luau", "Credito": "musica/Credito.luau", "Fichas": "musica/Fichas.luau",
    "Pases": "musica/Pases.luau", "Accesos": "musica/Accesos.luau", "Servidor": "musica/Servidor.luau", "LastFm": "musica/LastFm.luau", "Principal": "musica/Principal.server.luau",
    "Cliente": "client/Musica.client.luau",
}
partes = ["local FUENTES = {}\n"]
for nombre, ruta in FUENTES.items():
    cuerpo = (RAIZ / ruta).read_text(encoding="utf-8").replace("--!strict", "", 1)
    partes.append(f"FUENTES.{nombre} = function(script, game, require, task, Instance, Enum, UDim, UDim2, Color3, Vector2, Font, warn)\n{cuerpo}\nend\n")
partes.append((AQUI / "simulacion.luau").read_text(encoding="utf-8"))
with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf-8") as f:
    f.write("".join(partes))
sys.exit(subprocess.run([sys.argv[1], f.name]).returncode)
