#!/usr/bin/env bash
# Estado de moderación de las texturas subidas (si están pendientes, se ven en blanco)
set -u
for id in 80628679559611 111807830799944 83007046972114 104733227273590 114889107492357 75929401916764 122866224686335 112942209269591 70459806085074; do
	R=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/assets/v1/assets/$id?readMask=moderationResult,assetType,state")
	echo "ESTADO $id $(echo "$R" | jq -c '{assetType, state, moderationResult}')"
done
mkdir -p out
