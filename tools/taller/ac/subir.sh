#!/usr/bin/env bash
# subir.sh <glb> <nombre> <descripción>: sube un GLB como Model con Open Cloud (KEY en el entorno)
# a nombre de Calepi19 e imprime el id del asset (vacío si falla; el error va a stderr).
set -u
GLB=$1 NAME=$2 DESC=$3
OWNER=$(curl -s -X POST https://users.roblox.com/v1/usernames/users -H "Content-Type: application/json" -d '{"usernames":["Calepi19"]}' | jq -r '.data[0].id')
REQ=$(jq -nc --arg u "$OWNER" --arg n "$NAME" --arg d "$DESC" '{assetType:"Model",displayName:$n,description:$d,creationContext:{creator:{userId:$u}}}')
R=$(curl -s -X POST https://apis.roblox.com/assets/v1/assets -H "x-api-key: $KEY" --form-string "request=$REQ" -F "fileContent=@$GLB;type=model/gltf-binary")
OP=$(echo "$R" | jq -r '.path // empty')
ID="" S=""
for _ in $(seq 1 60); do
	[ -z "$OP" ] && break
	sleep 4
	S=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/assets/v1/$OP")
	ID=$(echo "$S" | jq -r '.response.assetId // empty')
	[ -n "$ID" ] && break
done
[ -z "$ID" ] && echo "Subida fallida: $(echo "${S:-$R}" | jq -c '{done, error}' 2>/dev/null || echo "${S:-$R}")" >&2
echo "$ID"
