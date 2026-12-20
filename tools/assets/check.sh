#!/usr/bin/env bash
# Estado de un asset concreto (dueño, moderación) por API pública.
for id in 125158620809803; do
  curl -s "https://economy.roblox.com/v2/assets/$id/details" | jq -c '{Name,AssetTypeId,Creator:.Creator.Name,CreatorType:.Creator.CreatorType,IsPublicDomain,Created}'
done
