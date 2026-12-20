#!/usr/bin/env bash
# Sube las texturas elegidas (chosen.txt) a Roblox como Image (color, normal OpenGL, rugosidad, 1024)
# y escribe out/textures.json con los ids.
set -u
mkdir -p out dl
UA="lacity-textures/1.0"
OWNER=$(curl -s -X POST https://users.roblox.com/v1/usernames/users -H "Content-Type: application/json" -d '{"usernames":["Calepi19"]}' | jq -r '.data[0].id')
echo '{}' > out/textures.json
upload() { # nombre archivo -> assetId
	local REQ R OP S ID=""
	REQ=$(jq -nc --arg g "${ROBLOX_GROUP_ID-13904439}" --arg u "$OWNER" --arg n "LaCity $1" '{assetType:"Image",displayName:$n,description:"Textura LaCity (CC0)",creationContext:{creator:(if $g != "" then {groupId:$g} else {userId:$u} end)}}')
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
png() { python3 -c 'import sys;from PIL import Image;Image.open(sys.argv[1]).convert("RGB").resize((1024,1024)).save(sys.argv[2])' "$1" "$2"; }
LIST=chosen.txt; [ -f solo.txt ] && LIST=solo.txt
grep -v '^#' "$LIST" | while IFS='|' read -r NAME C; do
	[ -z "$NAME" ] && continue
	src=${C%%:*}; id=${C#*:}
	if [ "$src" = ph ]; then
		J=$(curl -s -A "$UA" "https://api.polyhaven.com/files/$id")
		curl -sL -A "$UA" -o "dl/${NAME}_c.jpg" "$(echo "$J" | jq -r '.Diffuse["1k"].jpg.url')"
		curl -sL -A "$UA" -o "dl/${NAME}_n.jpg" "$(echo "$J" | jq -r '.nor_gl["1k"].jpg.url')"
		curl -sL -A "$UA" -o "dl/${NAME}_r.jpg" "$(echo "$J" | jq -r '.Rough["1k"].jpg.url')"
	else
		curl -sL -o "dl/$id.zip" "https://ambientcg.com/get?file=${id}_1K-JPG.zip" && unzip -qo "dl/$id.zip" -d "dl/$id"
		ls -R "dl/$id" | head -20
		cp "$(find "dl/$id" -iname '*Color*.jpg' | head -1)" "dl/${NAME}_c.jpg"
		cp "$(find "dl/$id" -iname '*NormalGL*.jpg' | head -1)" "dl/${NAME}_n.jpg"
		cp "$(find "dl/$id" -iname '*Roughness*.jpg' | head -1)" "dl/${NAME}_r.jpg"
	fi
	for k in c n r; do png "dl/${NAME}_$k.jpg" "dl/${NAME}_$k.png" || { echo "FALTA $NAME $k"; continue 2; }; done
	c=$(upload "$NAME color" "dl/${NAME}_c.png"); n=$(upload "$NAME normal" "dl/${NAME}_n.png"); r=$(upload "$NAME rough" "dl/${NAME}_r.png")
	echo "MATERIAL $NAME color=$c normal=$n rough=$r"
	jq --arg k "$NAME" --arg c "$c" --arg n "$n" --arg r "$r" '.[$k]={color:$c,normal:$n,rough:$r}' out/textures.json > t && mv t out/textures.json
done
cat out/textures.json
