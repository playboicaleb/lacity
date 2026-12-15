#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p lib
base=https://cdn.jsdelivr.net/npm/three@0.160.0
curl -fsSL "$base/build/three.module.js" -o lib/three.js
for file in utils/TextureUtils utils/BufferGeometryUtils controls/OrbitControls exporters/GLTFExporter geometries/RoundedBoxGeometry environments/RoomEnvironment; do
  curl -fsSL "$base/examples/jsm/$file.js" -o "lib/${file##*/}.js"
done
python3 - <<'PY'
from pathlib import Path
for p in Path('lib').glob('*.js'):
    p.write_text(p.read_text().replace("'three'","'./three.js'").replace("'./../utils/TextureUtils.js'","'./TextureUtils.js'"))
PY
