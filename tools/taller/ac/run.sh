#!/usr/bin/env bash
# Adapta cada coche de coches.txt con taller.py, lo sube a Roblox como Model (Open Cloud)
# y escribe out/ids.txt (perfil id). Las capturas e informes quedan en out/<perfil>/.
set -u
mkdir -p out dl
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
	ID=$(bash subir.sh "$GLB" "LaCity taller $PERFIL" "Taller AC · $LIC")
	echo "MODELO $PERFIL $ID"
	[ -n "$ID" ] && echo "$PERFIL $ID" >> out/ids.txt
done
