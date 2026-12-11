#!/usr/bin/env bash
# Baja los modelos (nuestro y el pack que sí se ve en el terreno) para comparar sus variantes
set -u
mkdir -p out
for id in 116559965555249 99479110531330; do
	R=$(curl -s -H "x-api-key: $KEY" "https://apis.roblox.com/asset-delivery-api/v1/assetId/$id")
	echo "DELIVERY $id $(echo "$R" | head -c 300)"
	URL=$(echo "$R" | jq -r '.location // empty')
	[ -n "$URL" ] && curl -sL -o "out/$id.rbxm" "$URL" && ls -la "out/$id.rbxm"
done
