#!/usr/bin/env bash
# Lista los ids de modelos y audios que usa el juego y ejecuta audit_runtime.luau en el lugar publicado.
set -u
MODELS=$( { grep -hoE 'id = [0-9]{6,}' src/shared/Config/Models.luau | grep -oE '[0-9]+'; jq -r '.. | .asset? // empty' src/shared/Config/Vehiculos.json 2>/dev/null; grep -hoE '[0-9]{8,}' src/shared/Config/AssetBundle.luau 2>/dev/null; } | grep -E '^[0-9]+$' | sort -u | paste -sd, -)
SOUNDS=$(grep -rhoE 'rbxassetid://[0-9]+' src/shared/RadioDial.luau src/shared/Config 2>/dev/null | grep -oE '[0-9]+' | sort -u | paste -sd, -)
echo "Modelos: $MODELS"; echo "Audios: $SOUNDS"
SCRIPT=$(sed -e "s/__MODELS__/$MODELS/" -e "s/__SOUNDS__/$SOUNDS/" tools/cloud/audit_runtime.luau)
BASE=https://apis.roblox.com/cloud/v2/universes/$ROBLOX_UNIVERSE/places/$ROBLOX_PLACE
R=$(jq -n --arg s "$SCRIPT" '{script:$s, timeout:"290s"}' | curl -s -X POST -H "x-api-key: $KEY" -H "Content-Type: application/json" -d @- $BASE/luau-execution-session-tasks)
echo "$R" | jq -c 'del(.script)'
P=$(echo "$R" | jq -r '.path')
for i in $(seq 1 70); do sleep 5; S=$(curl -s -H "x-api-key: $KEY" https://apis.roblox.com/cloud/v2/$P); ST=$(echo "$S" | jq -r '.state'); [ "$ST" = COMPLETE -o "$ST" = FAILED -o "$ST" = CANCELLED ] && break; done
echo "$S" | jq -c '{state, error}'
curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/cloud/v2/$P/logs?maxPageSize=10000" | jq -r '.luauExecutionSessionTaskLogs[]?.messages[]?' > audit.log
cat audit.log
for id in $(grep -oE '^FALLA (MODEL|AUDIO) [0-9]+' audit.log | awk '{print $3}'); do
  curl -s "https://economy.roblox.com/v2/assets/$id/details" | jq -r --arg id "$id" '"DUEÑO \($id)\t\(.Name)\t\(.Creator.Name) (\(.Creator.CreatorType))\ttipo \(.AssetTypeId)"'
done
