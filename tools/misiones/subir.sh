#!/usr/bin/env bash
# Sube las imágenes de las misiones (tools/misiones/*.jpg) al grupo como Image e imprime sus ids.
# Ponlos en src/shared/Config/Misiones.luau (campo imagen = "rbxassetid://ID").
set -u
for f in *.jpg; do
	REQ=$(jq -nc --arg g "${ROBLOX_GROUP_ID-13904439}" --arg n "LaCity misión ${f%.jpg}" '{assetType:"Image",displayName:$n,description:"Imagen de misión LaCity",creationContext:{creator:{groupId:$g}}}')
	R=$(curl -s -X POST https://apis.roblox.com/assets/v1/assets -H "x-api-key: $KEY" --form-string "request=$REQ" -F "fileContent=@$f;type=image/jpeg")
	OP=$(echo "$R" | jq -r '.path // empty')
	if [ -z "$OP" ]; then echo "ERROR $f: $R"; continue; fi
	ID=""
	for i in $(seq 1 20); do
		sleep 3
		ID=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/assets/v1/$OP" | jq -r '.response.assetId // empty')
		[ -n "$ID" ] && break
	done
	echo "IMAGEN ${f%.jpg} = rbxassetid://$ID"
done
