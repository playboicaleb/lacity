#!/usr/bin/env bash
# Baja versiones del lugar por Open Cloud y busca los TexturePack de las MaterialVariant.
set -u
grep -v '^#' juego.env > /tmp/env && . /tmp/env
mkdir -p out
for v in ${VERSIONS:-24 23 25 26}; do
  code=$(curl -s -o out/place-$v.json -w '%{http_code}' -H "x-api-key: $ROBLOX_API_KEY" \
    "https://apis.roblox.com/asset-delivery-api/v1/assetId/$ROBLOX_PLACE/version/$v")
  echo "v$v meta HTTP $code"; head -c 300 out/place-$v.json; echo
  loc=$(python3 -c "import json,sys;d=json.load(open('out/place-$v.json'));print(d.get('location',''))" 2>/dev/null)
  [ -n "$loc" ] || continue
  curl -sL -o out/place-$v.rbxl "$loc"; ls -la out/place-$v.rbxl
  python3 tools/texturepack/parse.py out/place-$v.rbxl
done
