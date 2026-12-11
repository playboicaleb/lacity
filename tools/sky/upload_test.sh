#!/usr/bin/env bash
# ¿La clave de Open Cloud puede subir imágenes? (permiso Assets: write). Sube un PNG de 4x4.
set -u
OWNER=$(curl -s -X POST https://users.roblox.com/v1/usernames/users -H "Content-Type: application/json" -d '{"usernames":["Calepi19"]}' | jq -r '.data[0].id')
python3 -c "import numpy as np,cv2; cv2.imwrite('/tmp/t.png', np.full((4,4,3),200,np.uint8))"
REQ=$(jq -nc --arg u "$OWNER" '{assetType:"Image",displayName:"lacity sky test",description:"prueba",creationContext:{creator:{userId:$u}}}')
R=$(curl -s -w "\nHTTP %{http_code}" -X POST https://apis.roblox.com/assets/v1/assets -H "x-api-key: $KEY" \
  --form-string "request=$REQ" -F "fileContent=@/tmp/t.png;type=image/png")
echo "SUBIDA: $R" | tee out/upload.txt
