"""Check whether the published place version can actually load each scheduled Sound."""
import hashlib
import json
import os
import re
import time
from pathlib import Path

from roblox_bridge import bridge, roblox

PROBE = r"""
local Content = game:GetService("ContentProvider")
local Dial = require(game:GetService("ReplicatedStorage").Shared.RadioDial)
local seen = {}
local pending = 0
for _, station in ipairs(Dial.stations) do
    for _, song in ipairs(station.songs) do
        local id = song.audio
        if not seen[id] then
            seen[id] = true
            pending += 1
            task.spawn(function()
                local sound = Instance.new("Sound")
                sound.SoundId = id
                sound.Parent = game:GetService("SoundService")
                local loaded = false
                local ok = pcall(function()
                    Content:PreloadAsync({ sound }, function(_, status)
                        loaded = status == Enum.AssetFetchStatus.Success
                    end)
                end)
                print("LACITY_RADIO " .. id .. " " .. tostring(ok and loaded and sound.IsLoaded and sound.TimeLength > 0))
                sound:Destroy()
                pending -= 1
            end)
        end
    end
end
local deadline = os.clock() + 120
repeat task.wait(0.5) until pending == 0 or os.clock() >= deadline
"""


def main():
    version = int(json.loads(Path("resp.json").read_text())["versionNumber"])
    place = os.environ["RADIO_PLACE"]
    sha = os.environ["GITHUB_SHA"]
    if version <= 0 or not re.fullmatch(r"[1-9][0-9]*", place) or not re.fullmatch(r"[a-f0-9]{40}", sha):
        raise ValueError("Datos de versión inválidos.")
    endpoint = f"cloud/v2/universes/8161362986/places/{place}/versions/{version}/luau-execution-session-tasks"
    status, created = roblox("POST", endpoint, ("-H", "Content-Type: application/json", "--data-binary",
                                                  json.dumps({"script": PROBE, "timeout": "150s"})))
    operation = created.get("path", "")
    if not 200 <= status < 300 or not re.fullmatch(r"universes/[0-9/\-a-zA-Z]+", operation):
        raise ValueError(f"No se pudo iniciar la comprobación de Roblox (HTTP {status}).")
    for _ in range(34):
        time.sleep(5)
        code, result = roblox("GET", "cloud/v2/" + operation)
        if code == 200 and result.get("state") in {"COMPLETE", "FAILED", "CANCELLED"}:
            if result["state"] != "COMPLETE":
                raise ValueError("Roblox no completó la comprobación de reproducción.")
            break
    else:
        raise ValueError("Roblox no terminó de comprobar el audio a tiempo.")
    code, logs = roblox("GET", "cloud/v2/" + operation + "/logs?maxPageSize=10000")
    if code != 200:
        raise ValueError("Roblox no devolvió el resultado de reproducción.")
    assets = {}
    for item in logs.get("luauExecutionSessionTaskLogs", []):
        for message in item.get("messages", []):
            match = re.search(r"LACITY_RADIO (rbxassetid://[1-9][0-9]{0,19}) (true|false)", message)
            if match:
                assets[match[1]] = match[2] == "true"
    bridge(hashlib.sha256(sha.encode()).hexdigest(), "runtime", commit=sha, version=version, assets=assets)
    print(f"Roblox comprobó {len(assets)} audios en la versión {version}.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError) as error:
        print(f"Comprobación de radio pendiente ({type(error).__name__}).")
        raise SystemExit(1)
