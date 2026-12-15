#!/usr/bin/env bash
# Adapta cada coche de coches.txt con taller.py, lo sube a Roblox como Model (Open Cloud)
# y escribe out/ids.txt (perfil id). Las capturas e informes quedan en out/<perfil>/.
set -u
mkdir -p out dl
OWNER=$(curl -s -X POST https://users.roblox.com/v1/usernames/users -H "Content-Type: application/json" -d '{"usernames":["Calepi19"]}' | jq -r '.data[0].id')
: > out/ids.txt
grep -v '^#' coches.txt | while read -r PERFIL URL MARCA LIC; do
	[ -z "$PERFIL" ] && continue
	EXT="${URL##*.}"; EXT="${EXT,,}"
	case "$EXT" in kn5 | glb | zip) ;; *) EXT=zip ;; esac # enlaces sin extensión (Drive): ZIP
	F="dl/$PERFIL.$EXT"
	case "$URL" in
	http*) curl -sL -o "$F" "$URL" ;;
	*) cp "../../../$URL" "$F" ;; # ruta dentro del repo
	esac
	# receta del adaptador web (piezas quitadas/etiquetadas, pintura, skin): recetas/<perfil>.txt
	REC=""; [ -f "recetas/$PERFIL.txt" ] && REC="--receta recetas/$PERFIL.txt"
	python taller.py "$F" --perfil "$PERFIL" --salida "out/$PERFIL" $REC $([ "$MARCA" != "-" ] && echo --marca "$MARCA") 2>&1 | grep -v -E "INFO|WARNING|Deprecat|use_nodes" | tail -30
	GLB="out/$PERFIL/$PERFIL-A.glb"
	[ -f "$GLB" ] || { echo "SIN GLB $PERFIL"; continue; }
	REQ=$(jq -nc --arg u "$OWNER" --arg n "LaCity taller $PERFIL" --arg d "Taller AC · $LIC" '{assetType:"Model",displayName:$n,description:$d,creationContext:{creator:{userId:$u}}}')
	R=$(curl -s -X POST https://apis.roblox.com/assets/v1/assets -H "x-api-key: $KEY" --form-string "request=$REQ" -F "fileContent=@$GLB;type=model/gltf-binary")
	OP=$(echo "$R" | jq -r '.path // empty'); ID=""; S=""
	for i in $(seq 1 60); do
		[ -z "$OP" ] && break
		sleep 4
		S=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/assets/v1/$OP")
		ID=$(echo "$S" | jq -r '.response.assetId // empty')
		[ -n "$ID" ] && break
	done
	echo "MODELO $PERFIL $ID $(echo "${S:-$R}" | jq -c '{done, error}' 2>/dev/null)"
	[ -n "$ID" ] && echo "$PERFIL $ID" >> out/ids.txt
done
