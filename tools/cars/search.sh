#!/usr/bin/env bash
# Busca coches gratis en la tienda de Roblox (Creator Store), baja sus miniaturas y,
# si la API lo permite, el archivo .rbxm para revisarlo (scripts, PBR, marcas).
set -u
mkdir -p out/thumbs out/rbxm
: > out/ids.txt
while read -r kw; do
  [ -z "$kw" ] && continue
  q=$(jq -rn --arg k "$kw" '$k|@uri')
  R=$(curl -s "https://apis.roblox.com/toolbox-service/v1/marketplace/10?limit=30&keyword=$q&sortDirection=Desc")
  echo "== $kw: $(echo "$R" | head -c 300)"
  echo "$R" | jq -r '.data[]?.id // empty' >> out/ids.txt
done < tools/cars/keywords.txt
sort -u out/ids.txt -o out/ids.txt
echo "IDs: $(wc -l < out/ids.txt)"
# detalles en lotes de 30
split -l 30 out/ids.txt out/batch_
echo '[]' > out/details.json
for b in out/batch_*; do
  ids=$(paste -sd, "$b")
  D=$(curl -s "https://apis.roblox.com/toolbox-service/v1/items/details?assetIds=$ids")
  echo "$D" | head -c 400; echo
  jq -s '.[0] + (.[1].data // [])' out/details.json <(echo "$D") > out/tmp.json && mv out/tmp.json out/details.json
  T=$(curl -s "https://thumbnails.roblox.com/v1/assets?assetIds=$ids&size=420x420&format=Png")
  echo "$T" | jq -r '.data[]? | select(.state=="Completed") | "\(.targetId) \(.imageUrl)"' | while read -r id url; do
    curl -s -o "out/thumbs/$id.png" "$url"
  done
done
rm -f out/batch_*
echo "Miniaturas: $(ls out/thumbs | wc -l)"
# prueba de descarga del modelo con la clave de Open Cloud
first=$(head -1 out/ids.txt)
curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/asset-delivery-api/v1/assetId/$first" | head -c 500; echo
