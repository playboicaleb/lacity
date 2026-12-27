#!/usr/bin/env bash
# Texturas y hierba 3D PROPIAS (hechas por código, sin descargas): las genera y las sube al grupo
# con Open Cloud. Resultado: out/own.json con los ids de cada mapa y del modelo de hierba.
# Lo lanza terrain.yml cuando existe tools/terrain/only_own.
set -u
mkdir -p out gen
python3 procedural.py gen 7 beach beach_wet grass_barrio grass_pradera dirt_colina sand
python3 grass_mesh.py gen
echo '{}' > out/own.json

upload() { # tipo nombre archivo mime -> imprime assetId
	local REQ R OP S ID=""
	REQ=$(jq -nc --arg g "${ROBLOX_GROUP_ID-13904439}" --arg t "$1" --arg n "LaCity $2" '{assetType:$t,displayName:$n,description:"Terreno LaCity (hecho por código)",creationContext:{creator:{groupId:$g}}}')
	R=$(curl -s -X POST https://apis.roblox.com/assets/v1/assets -H "x-api-key: $KEY" --form-string "request=$REQ" -F "fileContent=@$3;type=$4")
	OP=$(echo "$R" | jq -r '.path // empty')
	if [ -z "$OP" ]; then echo "ERROR subida $2: $R" >&2; return; fi
	for i in $(seq 1 40); do
		sleep 3
		S=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/assets/v1/$OP")
		ID=$(echo "$S" | jq -r '.response.assetId // empty')
		[ -n "$ID" ] && break
	done
	echo "$ID"
}

for m in beach beach_wet grass_barrio grass_pradera dirt_colina sand; do
	c=$(upload Image "$m color" "gen/lacity_${m}_color.png" image/png)
	n=$(upload Image "$m normal" "gen/lacity_${m}_normal.png" image/png)
	r=$(upload Image "$m rough" "gen/lacity_${m}_rough.png" image/png)
	echo "MATERIAL $m color=$c normal=$n rough=$r"
	jq --arg k "$m" --arg c "$c" --arg n "$n" --arg r "$r" '.[$k]={color:$c,normal:$n,rough:$r}' out/own.json > t && mv t out/own.json
done
g=$(upload Model "Meadow grass" gen/LaCityMeadow.glb model/gltf-binary)
echo "MODELO hierba=$g"
jq --arg g "$g" '.meadow=$g' out/own.json > t && mv t out/own.json
cp gen/*.png gen/*.glb out/ 2>/dev/null
cat out/own.json
