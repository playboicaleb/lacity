-- Carga cada edificio subido y cuenta piezas, mallas y apariencias PBR.
local InsertService = game:GetService("InsertService")
for _, par in { __PAIRS__ } do
	local ok, m = pcall(InsertService.LoadAsset, InsertService, par[2])
	if not ok then
		print("[Edificios]", par[1], par[2], "NO CARGA", m)
		continue
	end
	local mallas, sa, alfa, tam = 0, 0, 0, Vector3.zero
	for _, d in m:GetDescendants() do
		if d:IsA("MeshPart") then
			mallas += 1
			local s = d:FindFirstChildWhichIsA("SurfaceAppearance")
			if s then
				sa += 1
				if s.AlphaMode ~= Enum.AlphaMode.Overlay or d.Transparency > 0 then
					alfa += 1
				end
			end
		end
	end
	local model = m:FindFirstChildWhichIsA("Model") or m
	if model:IsA("Model") then
		local _, size = model:GetBoundingBox()
		tam = size
	end
	print("[Edificios]", par[1], par[2], "mallas", mallas, "PBR", sa, "alfa?", alfa, "tamaño", tostring(tam))
end
