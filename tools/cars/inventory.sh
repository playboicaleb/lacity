#!/usr/bin/env bash
# Lista los últimos modelos del inventario de Calepi19 (los coches que eligió) con sus datos.
set -u
mkdir -p out
OWNER=$(curl -s -X POST https://users.roblox.com/v1/usernames/users -H "Content-Type: application/json" -d '{"usernames":["Calepi19"]}' | jq -r '.data[0].id')
curl -s "https://inventory.roblox.com/v2/users/$OWNER/inventory/10?limit=50&sortOrder=Desc" > out/inventory.json
jq -r '.data[] | "INV \(.assetId)\t\(.created)\t\(.assetName)"' out/inventory.json | head -50
