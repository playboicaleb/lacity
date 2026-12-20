#!/usr/bin/env bash
# Sube las MaterialVariant del terreno como un modelo (Open Cloud) para cargarlas con InsertService,
# como los packs de la tienda: así Roblox procesa sus texturas igual que las de un modelo publicado.
set -u
mkdir -p out
OWNER=$(curl -s -X POST https://users.roblox.com/v1/usernames/users -H "Content-Type: application/json" -d '{"usernames":["Calepi19"]}' | jq -r '.data[0].id')
REQ=$(jq -nc --arg g "${ROBLOX_GROUP_ID-13904439}" --arg u "$OWNER" '{assetType:"Model",displayName:"LaCity terrain materials",description:"Materiales del terreno LaCity (texturas CC0 de Poly Haven y ambientCG)",creationContext:{creator:(if $g != "" then {groupId:$g} else {userId:$u} end)}}')
R=$(curl -s -X POST https://apis.roblox.com/assets/v1/assets -H "x-api-key: $KEY" --form-string "request=$REQ" -F "fileContent=@variants.rbxm;type=model/x-rbxm")
echo "SUBIDA $R"
OP=$(echo "$R" | jq -r '.path // empty')
for i in $(seq 1 30); do
	sleep 3
	S=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/assets/v1/$OP")
	ID=$(echo "$S" | jq -r '.response.assetId // empty')
	[ -n "$ID" ] && break
done
echo "MODELO $ID"
echo "$ID" > out/model_id.txt
