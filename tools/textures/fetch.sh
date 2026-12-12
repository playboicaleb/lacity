#!/usr/bin/env bash
# Baja la imagen de color (1k) de cada candidata para la hoja de comparación. No sube nada.
set -u
mkdir -p out/prev dl
UA="lacity-textures/1.0"
grep -v '^#' candidates.txt | cut -d'|' -f3 | tr ' ' '\n' | sort -u | while read -r c; do
	[ -z "$c" ] && continue
	src=${c%%:*}; id=${c#*:}
	if [ "$src" = ph ]; then
		U=$(curl -s -A "$UA" "https://api.polyhaven.com/files/$id" | jq -r '.Diffuse["1k"].jpg.url // empty')
		[ -n "$U" ] && curl -sL -A "$UA" -o "out/prev/$c.jpg" "$U"
	else
		curl -sL -o "dl/$id.zip" "https://ambientcg.com/get?file=${id}_1K-JPG.zip" && unzip -qo "dl/$id.zip" -d "dl/$id" 2>/dev/null &&
			cp "dl/$id/${id}_1K-JPG_Color.jpg" "out/prev/$c.jpg"
	fi
	[ -f "out/prev/$c.jpg" ] && echo "OK $c" || echo "NO EXISTE $c"
done
