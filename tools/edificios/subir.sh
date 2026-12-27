#!/usr/bin/env bash
# Genera los .glb de subir.txt con Blender (bpy) y los sube al grupo como Model por Open Cloud.
# Escribe out/ids.txt (id_edificio asset_id).
set -u
mkdir -p out
IDS=$(grep -v '^#' subir.txt | tr '\n' ' ')
python generar.py --glb out $IDS 2>&1 | grep '^glb'
: > out/ids.txt
for F in out/*.glb; do
	E=$(basename "$F" .glb)
	REQ=$(jq -nc --arg g "${ROBLOX_GROUP_ID-13904439}" --arg n "LaCity edificio $E" '{assetType:"Model",displayName:$n,description:"Edificio de la playa (tools/edificios)",creationContext:{creator:{groupId:$g}}}')
	R=$(curl -s -X POST https://apis.roblox.com/assets/v1/assets -H "x-api-key: $KEY" --form-string "request=$REQ" -F "fileContent=@$F;type=model/gltf-binary")
	OP=$(echo "$R" | jq -r '.path // empty'); ID=""
	[ -z "$OP" ] && echo "FALLO $E $R"
	for i in $(seq 1 60); do
		[ -z "$OP" ] && break
		sleep 3
		S=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/assets/v1/$OP")
		ID=$(echo "$S" | jq -r '.response.assetId // empty')
		[ -n "$ID" ] && break
	done
	echo "MODELO $E $ID"
	[ -n "$ID" ] && echo "$E $ID" >> out/ids.txt
done
