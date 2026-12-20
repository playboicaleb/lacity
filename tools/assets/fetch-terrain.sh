#!/usr/bin/env bash
# Baja las texturas CC0 del terreno (Poly Haven, 1K) y las deja en PNG de 1024 en out/terreno
# para subirlas a nombre del grupo desde Studio.
set -u
mkdir -p out/terreno && cd out/terreno
for id in sparse_grass withered_grass dry_ground_01; do
  J=$(curl -s "https://api.polyhaven.com/files/$id")
  for k in "Diffuse:color" "nor_gl:normal" "Rough:rough"; do
    src=${k%%:*}; dst=${k##*:}
    curl -sL -o tmp.jpg "$(echo "$J" | jq -r ".${src}[\"1k\"].jpg.url")"
    python3 -c 'import sys;from PIL import Image;Image.open(sys.argv[1]).convert("RGB").resize((1024,1024)).save(sys.argv[2])' tmp.jpg "${id}_${dst}.png"
  done
done
rm -f tmp.jpg; ls -la
