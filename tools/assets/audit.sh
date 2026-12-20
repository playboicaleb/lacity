#!/usr/bin/env bash
# Lista los ids de assets del código y su dueño (API pública, sin clave).
set -u
cd "$(dirname "$0")/../.."
grep -rHoE "\b[0-9]{8,17}\b" src --include=*.luau --include=*.json \
  | grep -v MapData | awk -F: '{print $2" "$1}' | sort -u -k1,1 > /tmp/ids.txt
printf "id\ttipo\tdueño\ttipoDueño\tpúblico\tarchivo\tnombre\n"
while read -r id file; do
  j=$(curl -s --max-time 10 "https://economy.roblox.com/v2/assets/$id/details")
  echo "$j" | jq -r --arg id "$id" --arg f "$file" \
    'if .AssetTypeId then [$id, (.AssetTypeId|tostring), .Creator.Name, .Creator.CreatorType, (.IsPublicDomain|tostring), $f, .Name] | @tsv else empty end' 2>/dev/null
  sleep 0.3
done < /tmp/ids.txt
