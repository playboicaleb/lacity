#!/usr/bin/env sh
set -eu
studio="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
fixture="$(mktemp -d)"
trap 'rm -rf "$fixture"' EXIT
export OMP_NUM_THREADS=2 MKL_NUM_THREADS=2
ffmpeg -hide_banner -loglevel error -y \
  -f lavfi -i "flite=text='What the fuck. Welcome to the radio. Music plays in the city.':voice=kal" \
  -f lavfi -i 'sine=frequency=164:duration=7' \
  -filter_complex '[0:a]adelay=1000,volume=2[v];[1:a]volume=0.45[m];[v][m]amix=inputs=2:duration=longest' \
  -ac 2 "$fixture/original.wav"
printf '{"source":"%s/original.wav"}\n' "$fixture" > "$fixture/source.json"
printf '%s\n' '{"language":"mixed","dictionary":{"terms":[],"exceptions":[]}}' > "$fixture/language.json"
python "$studio/engine.py" separate "$fixture" "$fixture/source.json"
python "$studio/engine.py" transcribe "$fixture" "$fixture/language.json"
python - "$fixture" <<'PY'
import json
import sys
from pathlib import Path

root = Path(sys.argv[1])
transcript = json.loads((root / "transcript.json").read_text())
detected = [word for word in transcript["candidates"] if "fuck" in word["text"].lower()]
assert detected and detected[0]["end"] > detected[0]["start"], transcript
detected[0]["start"] -= .04
(root / "render.json").write_text(json.dumps({"intervals": detected, "mode": "mute"}))
PY
python "$studio/engine.py" render "$fixture" "$fixture/render.json"
test -s "$fixture/clean.mp3"
echo 'Audio de prueba separado, transcrito, revisado y exportado.'
