-- Prueba: modelo de materiales guardado desde Studio (con TexturePack)
local inv = { __IDS__ }
local IS = game:GetService("InsertService")
for _, id in inv do
	local ok, m = pcall(IS.LoadAsset, IS, id)
	print("MODEL", id, ok, ok and m.Name or m)
	if ok then
		for _, d in m:GetDescendants() do
			if d:IsA("MaterialVariant") then
				print("  MV", d.Name, d.BaseMaterial, d.StudsPerTile, d.MaterialPattern, d.Parent.Name)
			end
		end
	end
end
print("FIN")
