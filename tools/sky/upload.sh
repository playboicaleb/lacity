#!/usr/bin/env bash
# Sube las 3 imágenes del cielo como Image con Open Cloud (la clave necesita el permiso Assets: write)
# y guarda sus ids en out/ids.txt. También baja miniaturas de las texturas del cielo actual.
set -u
cd out
OWNER=$(curl -s -X POST https://users.roblox.com/v1/usernames/users -H "Content-Type: application/json" -d '{"usernames":["Calepi19"]}' | jq -r '.data[0].id')
echo "Calepi19 = $OWNER; dueño de la clave = 402034317"
OWNER=402034317
: > ids.txt
for f in side up down; do
  REQ=$(jq -nc --arg g "${ROBLOX_GROUP_ID-13904439}" --arg u "$OWNER" --arg n "LaCity sky $f" '{assetType:"Image",displayName:$n,description:"Cielo LaCity (Poly Haven CC0)",creationContext:{creator:(if $g != "" then {groupId:$g} else {userId:$u} end)}}')
  R=$(curl -s -X POST https://apis.roblox.com/assets/v1/assets -H "x-api-key: $KEY" --form-string "request=$REQ" -F "fileContent=@$f.png;type=image/png")
  echo "SUBIDA $f: $R"
  OP=$(echo "$R" | jq -r '.path // empty')
  [ -z "$OP" ] && continue
  for i in $(seq 1 20); do
    sleep 3
    S=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/assets/v1/$OP")
    ID=$(echo "$S" | jq -r '.response.assetId // empty')
    [ -n "$ID" ] && break
  done
  echo "$f $ID" | tee -a ids.txt
done
# texturas del cielo actual (Realistic Sky) y sol/luna del Dynamic Lighting de Maiq_S
mkdir -p thumbs
T=$(curl -s "https://thumbnails.roblox.com/v1/assets?assetIds=476778304,6196665106&size=420x420&format=Png")
echo "$T" | jq -r '.data[]? | "\(.targetId) \(.state) \(.imageUrl)"'
echo "$T" | jq -r '.data[]? | select(.state=="Completed") | "\(.targetId) \(.imageUrl)"' | while read -r id url; do curl -s -o "thumbs/$id.png" "$url"; done
