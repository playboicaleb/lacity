#!/usr/bin/env bash
# comprobar.sh <ids.txt>: carga cada "nombre id" en un servidor de Roblox (Open Cloud Luau) y
# comprueba el contrato de WorkshopBody. Sale con 1 si falta alguna pieza o no carga.
set -u
[ -n "${ROBLOX_UNIVERSE:-}" ] || { set -a; . "$(dirname "$0")/../../../juego.env"; set +a; }
[ -s "$1" ] || exit 0
PAIRS=$(awk '{printf "{\"%s\",%s},", $1, $2}' "$1")
SCRIPT=$(sed "s/__PAIRS__/$PAIRS/" "$(dirname "$0")/check.luau")
BASE=https://apis.roblox.com/cloud/v2/universes/$ROBLOX_UNIVERSE/places/$ROBLOX_PLACE
R=$(jq -n --arg s "$SCRIPT" '{script:$s, timeout:"120s"}' | curl -s -X POST -H "x-api-key: $KEY" -H "Content-Type: application/json" -d @- $BASE/luau-execution-session-tasks)
P=$(echo "$R" | jq -r '.path')
S=""
for _ in $(seq 1 40); do
	sleep 5
	S=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/cloud/v2/$P")
	ST=$(echo "$S" | jq -r '.state')
	[ "$ST" = "COMPLETE" ] || [ "$ST" = "FAILED" ] || [ "$ST" = "CANCELLED" ] && break
done
echo "$S" | jq -c '{state, error}'
LOG=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/cloud/v2/$P/logs?maxPageSize=10000" | jq -r '.luauExecutionSessionTaskLogs[]?.messages[]?')
echo "$LOG"
echo "$LOG" | grep -q "ok=false" && exit 1
echo "$LOG" | grep -q "faltan: ." && exit 1
echo "$LOG" | grep -q "MeshParts" || exit 1
