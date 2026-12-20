#!/usr/bin/env bash
# Asfalto realista (workflow asphalt.yml). Dos pasos:
#  1. Con el archivo preview (sin upload.txt): baja vistas previas (512 px) de los asfaltos CC0 de Poly Haven y ambientCG y de
#     las variantes de asfalto del Realistic City Pack (modelo 99479110531330), para elegir sin subir nada.
#  2. Con upload.txt (líneas "polyhaven <id>" o "ambientcg <id>"): sube color, normal y rugosidad a 1024
#     como Image por Open Cloud y guarda los ids en out/textures.json.
# Resultados en la rama claude/asfalto-datos.
set -u
mkdir -p out dl
prev() { python3 -c 'import sys;from PIL import Image;Image.open(sys.argv[1]).convert("RGB").resize((512,512)).save(sys.argv[2],quality=85)' "$1" "$2"; }
stats() { python3 -c '
import sys
from PIL import Image, ImageStat
im = Image.open(sys.argv[1]).convert("RGB").resize((256, 256))
s = ImageStat.Stat(im)
print("MEDIA", sys.argv[2], "rgb=%d,%d,%d" % tuple(round(v) for v in s.mean), "desv=%d" % round(sum(s.stddev) / 3))
' "$1" "$2" | tee -a out/stats.txt; }

if [ ! -f upload.txt ]; then
	# Poly Haven: todas las texturas de la categoría asphalt (y las de "road")
	for cat in asphalt road; do curl -s "https://api.polyhaven.com/assets?t=textures&c=$cat" | jq -r 'keys[]'; done | sort -u > out/polyhaven_ids.txt
	while read -r id; do
		U=$(curl -s "https://api.polyhaven.com/files/$id" | jq -r '.Diffuse["1k"].jpg.url // empty')
		[ -z "$U" ] && continue
		curl -sL -o "dl/ph_$id.jpg" "$U" && prev "dl/ph_$id.jpg" "out/ph_$id.jpg" && stats "dl/ph_$id.jpg" "ph_$id"
	done < out/polyhaven_ids.txt
	# ambientCG: los asfaltos con nombre AsphaltNNN
	curl -s "https://ambientcg.com/api/v2/full_json?q=asphalt&type=Material&limit=60" | jq -r '.foundAssets[].assetId' > out/ambientcg_ids.txt
	while read -r id; do
		curl -sL -o "dl/$id.zip" "https://ambientcg.com/get?file=${id}_1K-JPG.zip" || continue
		unzip -qo "dl/$id.zip" -d "dl/$id" 2>/dev/null || continue
		F=$(ls dl/$id/*_Color.jpg 2>/dev/null | head -1)
		[ -n "$F" ] && prev "$F" "out/acg_$id.jpg" && stats "$F" "acg_$id"
	done < out/ambientcg_ids.txt
	# Realistic City Pack: leer sus MaterialVariant con Lune y bajar las texturas de asfalto
	R=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/asset-delivery-api/v1/assetId/99479110531330")
	URL=$(echo "$R" | jq -r '.location // empty')
	if [ -n "$URL" ]; then
		curl -sL -o dl/pack.rbxm "$URL"
		curl -sL -o dl/lune.zip https://github.com/lune-org/lune/releases/download/v0.8.9/lune-0.8.9-linux-x86_64.zip && unzip -qo dl/lune.zip -d dl/lune
		./dl/lune/lune run pack.luau dl/pack.rbxm | tee out/pack.txt
		grep '^VARIANT' out/pack.txt | while read -r _ name base color _rest; do
			cid=$(echo "$color" | grep -o '[0-9]\{5,\}' | head -1)
			[ -z "$cid" ] && continue
			L=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/asset-delivery-api/v1/assetId/$cid" | jq -r '.location // empty')
			[ -z "$L" ] && echo "SIN IMAGEN $name $cid" && continue
			curl -sL -o "dl/pack_$name" "$L" && prev "dl/pack_$name" "out/pack_$name.jpg" && stats "dl/pack_$name" "pack_$name"
		done
	else
		echo "PACK NO DESCARGADO: $R"
	fi
	exit 0
fi

OWNER=$(curl -s -X POST https://users.roblox.com/v1/usernames/users -H "Content-Type: application/json" -d '{"usernames":["Calepi19"]}' | jq -r '.data[0].id')
echo '{}' > out/textures.json
upload() { # nombre archivo -> assetId
	local REQ R OP S ID=""
	REQ=$(jq -nc --arg g "${ROBLOX_GROUP_ID-13904439}" --arg u "$OWNER" --arg n "LaCity $1" '{assetType:"Image",displayName:$n,description:"Asfalto LaCity (CC0)",creationContext:{creator:(if $g != "" then {groupId:$g} else {userId:$u} end)}}')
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
	for f in "$2" "$3" "$4"; do python3 -c 'import sys;from PIL import Image;Image.open(sys.argv[1]).convert("RGB").resize((1024,1024)).save(sys.argv[2])' "$f" "${f%.*}.png" || return; done
	c=$(upload "$1 color" "${2%.*}.png"); n=$(upload "$1 normal" "${3%.*}.png"); r=$(upload "$1 rough" "${4%.*}.png")
	echo "MATERIAL $1 color=$c normal=$n rough=$r"
	jq --arg k "$1" --arg c "$c" --arg n "$n" --arg r "$r" '.[$k]={color:$c,normal:$n,rough:$r}' out/textures.json > t && mv t out/textures.json
}
while read -r src id; do
	if [ "$src" = polyhaven ]; then
		J=$(curl -s "https://api.polyhaven.com/files/$id")
		curl -sL -o "dl/${id}_col.jpg" "$(echo "$J" | jq -r '.Diffuse["1k"].jpg.url')"
		curl -sL -o "dl/${id}_nor.jpg" "$(echo "$J" | jq -r '.nor_gl["1k"].jpg.url')"
		curl -sL -o "dl/${id}_rough.jpg" "$(echo "$J" | jq -r '.Rough["1k"].jpg.url')"
		add "$id" "dl/${id}_col.jpg" "dl/${id}_nor.jpg" "dl/${id}_rough.jpg"
	elif [ "$src" = ambientcg ]; then
		curl -sL -o "dl/$id.zip" "https://ambientcg.com/get?file=${id}_1K-JPG.zip" && unzip -qo "dl/$id.zip" -d "dl/$id"
		add "$id" "dl/$id/${id}_1K-JPG_Color.jpg" "dl/$id/${id}_1K-JPG_NormalGL.jpg" "dl/$id/${id}_1K-JPG_Roughness.jpg"
	fi
done < upload.txt
cat out/textures.json
