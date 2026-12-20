#!/usr/bin/env bash
# Baja modelos CC0 de Poly Haven (glTF 1k), los simplifica sin Blender (gltf-transform)
# y los sube a Roblox como Model por Open Cloud. Escribe out/ids.txt (slug id).
set -u
mkdir -p out work
# solo_comprobar: no sube nada, usa los ids ya subidos
if [ -f solo_comprobar ]; then cp solo_comprobar out/ids.txt; exit 0; fi
UA="lacity-import/1.0"
OWNER=$(curl -s -X POST https://users.roblox.com/v1/usernames/users -H "Content-Type: application/json" -d '{"usernames":["Calepi19"]}' | jq -r '.data[0].id')
: > out/ids.txt
grep -v '^#' models.txt | while read -r SLUG RATIO; do
	[ -z "$SLUG" ] && continue
	D=work/$SLUG; mkdir -p "$D"
	F=$(curl -s -A "$UA" "https://api.polyhaven.com/files/$SLUG")
	G=$(echo "$F" | jq -c '.gltf["1k"].gltf')
	curl -s -A "$UA" -o "$D/model.gltf" "$(echo "$G" | jq -r '.url')"
	echo "$G" | jq -r '.include | to_entries[] | "\(.key)\t\(.value.url)"' | while IFS=$'\t' read -r P U; do
		mkdir -p "$D/$(dirname "$P")"; curl -s -A "$UA" -o "$D/$P" "$U"
	done
	if [ "$RATIO" = "1" ]; then
		npx -y @gltf-transform/cli@4 copy "$D/model.gltf" "$D/out.glb"
	else
		npx -y @gltf-transform/cli@4 weld "$D/model.gltf" "$D/w.glb"
		npx -y @gltf-transform/cli@4 simplify "$D/w.glb" "$D/out.glb" --ratio "$RATIO" --error 0.02
	fi
	echo "== $SLUG"; npx -y @gltf-transform/cli@4 inspect "$D/out.glb" --format csv 2>/dev/null | head -20
	ls -l "$D/out.glb"
	REQ=$(jq -nc --arg g "${ROBLOX_GROUP_ID-13904439}" --arg u "$OWNER" --arg n "LaCity test $SLUG" '{assetType:"Model",displayName:$n,description:"CC0 Poly Haven",creationContext:{creator:(if $g != "" then {groupId:$g} else {userId:$u} end)}}')
	R=$(curl -s -X POST https://apis.roblox.com/assets/v1/assets -H "x-api-key: $KEY" --form-string "request=$REQ" -F "fileContent=@$D/out.glb;type=model/gltf-binary")
	echo "SUBIDA $R"
	OP=$(echo "$R" | jq -r '.path // empty'); ID=""
	for i in $(seq 1 40); do
		[ -z "$OP" ] && break
		sleep 3
		S=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/assets/v1/$OP")
		ID=$(echo "$S" | jq -r '.response.assetId // empty')
		[ -n "$ID" ] && break
	done
	echo "MODELO $SLUG $ID ($S)"
	[ -n "$ID" ] && echo "$SLUG $ID" >> out/ids.txt
done
