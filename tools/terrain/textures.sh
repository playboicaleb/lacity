#!/usr/bin/env bash
# Baja texturas CC0 a 1K (Poly Haven y ambientCG), las sube a Roblox como Image con Open Cloud
# (la clave necesita el permiso Assets: write) y guarda los ids en out/textures.json.
# Mapas: color, normal OpenGL y rugosidad (sin metal: tierra, hierba y arena no son metálicas).
set -u
mkdir -p out dl && cd out
OWNER=$(curl -s -X POST https://users.roblox.com/v1/usernames/users -H "Content-Type: application/json" -d '{"usernames":["Calepi19"]}' | jq -r '.data[0].id')
echo '{}' > textures.json

upload() { # nombre archivo -> imprime assetId
	local REQ R OP S ID=""
	REQ=$(jq -nc --arg g "${ROBLOX_GROUP_ID-13904439}" --arg u "$OWNER" --arg n "LaCity $1" '{assetType:"Image",displayName:$n,description:"Terreno LaCity (CC0)",creationContext:{creator:(if $g != "" then {groupId:$g} else {userId:$u} end)}}')
	R=$(curl -s -X POST https://apis.roblox.com/assets/v1/assets -H "x-api-key: $KEY" --form-string "request=$REQ" -F "fileContent=@$2;type=image/png")
	OP=$(echo "$R" | jq -r '.path // empty')
	if [ -z "$OP" ]; then echo "ERROR subida $1: $R" >&2; return; fi
	for i in $(seq 1 20); do
		sleep 3
		S=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/assets/v1/$OP")
		ID=$(echo "$S" | jq -r '.response.assetId // empty')
		[ -n "$ID" ] && break
	done
	echo "$ID"
}

add() { # nombre color normal rugosidad
	local c n r
	# PNG de 1024 (Roblox recomienda 1024 para MaterialVariant)
	for f in "$2" "$3" "$4"; do python3 -c 'import sys;from PIL import Image;Image.open(sys.argv[1]).convert("RGB").resize((1024,1024)).save(sys.argv[2])' "$f" "${f%.*}.png" || return; done
	c=$(upload "$1 color" "${2%.*}.png"); n=$(upload "$1 normal" "${3%.*}.png"); r=$(upload "$1 rough" "${4%.*}.png")
	echo "MATERIAL $1 color=$c normal=$n rough=$r"
	jq --arg k "$1" --arg c "$c" --arg n "$n" --arg r "$r" '.[$k]={color:$c,normal:$n,rough:$r}' textures.json > t && mv t textures.json
	python3 -c 'import sys;from PIL import Image;Image.open(sys.argv[1]).resize((256,256)).save(sys.argv[2])' "${2%.*}.png" "preview_$1.jpg"
}

polyhaven() { # id
	local J
	J=$(curl -s "https://api.polyhaven.com/files/$1")
	if [ "$(echo "$J" | jq -r '.Diffuse["1k"].jpg.url // empty')" = "" ]; then echo "NO EXISTE en Poly Haven: $1"; return; fi
	curl -sL -o "../dl/$1_col.jpg" "$(echo "$J" | jq -r '.Diffuse["1k"].jpg.url')"
	curl -sL -o "../dl/$1_nor.jpg" "$(echo "$J" | jq -r '.nor_gl["1k"].jpg.url')"
	curl -sL -o "../dl/$1_rough.jpg" "$(echo "$J" | jq -r '.Rough["1k"].jpg.url')"
	add "$1" "../dl/$1_col.jpg" "../dl/$1_nor.jpg" "../dl/$1_rough.jpg"
}

ambientcg() { # id
	curl -sL -o "../dl/$1.zip" "https://ambientcg.com/get?file=$1_1K-JPG.zip"
	if ! unzip -qo "../dl/$1.zip" -d "../dl/$1"; then echo "NO EXISTE en ambientCG: $1"; return; fi
	add "$1" "$(find "../dl/$1" -iname '*Color*.jpg' | head -1)" "$(find "../dl/$1" -iname '*NormalGL*.jpg' | head -1)" "$(find "../dl/$1" -iname '*Roughness*.jpg' | head -1)"
}

# 2026-12-20: solo las 3 que usa el terreno (Grass, Leafy, Dry), re-subidas a nombre del grupo
for id in Ground030 Ground102 Ground003; do ambientcg "$id"; done
cat textures.json
