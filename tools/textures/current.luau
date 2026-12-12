-- Imprime las texturas del "Realistic city pack" que usa hoy el juego
local ok, pack = pcall(function()
	return game:GetService("InsertService"):LoadAsset(99479110531330)
end)
print("pack ok=" .. tostring(ok))
for _, d in (ok and pack or Instance.new("Folder")):GetDescendants() do
	if d:IsA("MaterialVariant") then
		local c = d.ColorMap
		if c == "" then
			pcall(function()
				c = d.ColorMapContent.Uri or ""
			end)
		end
		print(("CUR|%s|%s|%s|%s"):format(d.Name, d.BaseMaterial.Name, tostring(d.StudsPerTile), c))
	end
end
