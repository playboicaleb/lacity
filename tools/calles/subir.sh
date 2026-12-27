#!/usr/bin/env bash
# Genera las texturas propias de la calle (texturas.py) y las sube al grupo con Open Cloud.
# Resultado: out/calles.json con los ids de color/normal/rough de cada material.
# Lo lanza calles.yml cuando existe tools/calles/subir (borrarlo después para no repetir).
set -u
mkdir -p out gen
python3 texturas.py gen 27
echo '{}' > out/calles.json

upload() { # nombre archivo -> imprime assetId
	local REQ R OP S ID=""
	REQ=$(jq -nc --arg g "${ROBLOX_GROUP_ID-13904439}" --arg n "LaCity $1" '{assetType:"Image",displayName:$n,description:"Calle LaCity (hecha por código)",creationContext:{creator:{groupId:$g}}}')
	R=$(curl -s -X POST https://apis.roblox.com/assets/v1/assets -H "x-api-key: $KEY" --form-string "request=$REQ" -F "fileContent=@$2;type=image/png")
	OP=$(echo "$R" | jq -r '.path // empty')
	if [ -z "$OP" ]; then echo "ERROR subida $1: $R" >&2; return; fi
	for i in $(seq 1 40); do
		sleep 3
		S=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/assets/v1/$OP")
		ID=$(echo "$S" | jq -r '.response.assetId // empty')
		[ -n "$ID" ] && break
	done
	echo "$ID"
}

for m in asfalto_nuevo asfalto_gastado asfalto_costero pintura_nueva pintura_gastada acera acera_gastada; do
	c=$(upload "$m color" "gen/lacity_${m}_color.png")
	n=$(upload "$m normal" "gen/lacity_${m}_normal.png")
	r=$(upload "$m rough" "gen/lacity_${m}_rough.png")
	echo "MATERIAL $m color=$c normal=$n rough=$r"
	jq --arg k "$m" --arg c "$c" --arg n "$n" --arg r "$r" '.[$k]={color:$c,normal:$n,rough:$r}' out/calles.json > t && mv t out/calles.json
done
cat out/calles.json
