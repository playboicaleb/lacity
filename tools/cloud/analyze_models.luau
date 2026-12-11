-- Diagnostico: que MaterialVariants y texturas trae el paquete de materiales y los edificios.
local _ = { __IDS__ }
local IS = game:GetService("InsertService")
for _, id in { 99479110531330, 15823512019 } do
	local ok, m = pcall(IS.LoadAsset, IS, id)
	print("ASSET", id, ok)
	if ok then
		local tex = {}
		for _, d in m:GetDescendants() do
			if d:IsA("MaterialVariant") then
				print(("MV %s base=%s spt=%s color=%s normal=%s rough=%s"):format(d.Name, d.BaseMaterial.Name, tostring(d.StudsPerTile), d.ColorMap, d.NormalMap, d.RoughnessMap))
			elseif d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceAppearance") then
				tex[d.ClassName] = (tex[d.ClassName] or 0) + 1
			elseif d:IsA("BasePart") and d.MaterialVariant ~= "" then
				tex["usa:" .. d.MaterialVariant] = (tex["usa:" .. d.MaterialVariant] or 0) + 1
			end
		end
		for k, v in tex do
			print("TEX", k, v)
		end
	end
end
