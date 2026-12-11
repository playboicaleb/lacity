-- Diagnostico: decals/texturas del paquete PBR y del kit de edificios (para desgaste).
local _ = { __IDS__ }
local IS = game:GetService("InsertService")
for _, id in { 99479110531330, 15823512019 } do
	local ok, m = pcall(IS.LoadAsset, IS, id)
	local seen = {}
	for _, d in m:GetDescendants() do
		if d:IsA("Decal") then
			local ok2, t = pcall(function()
				return d.Texture
			end)
			local key = d.ClassName .. "|" .. d.Name .. "|" .. tostring(t)
			if not seen[key] then
				seen[key] = 0
			end
			seen[key] += 1
		end
	end
	for k, v in seen do
		print("DEC", id, k, v)
	end
end
