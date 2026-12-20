-- Imprime las texturas del "Realistic city pack" que usa hoy el juego
local ok, pack = pcall(function()
	return game:GetService("InsertService"):LoadAsset(99479110531330)
end)
print("pack ok=" .. tostring(ok))
local function get(d, p)
	local s, v = pcall(function()
		return d[p]
	end)
	return s and v or nil
end
for _, d in (ok and pack or Instance.new("Folder")):GetDescendants() do
	if d:IsA("MaterialVariant") then
		local c = get(d, "ColorMap")
		if not c or c == "" then
			local content = get(d, "ColorMapContent")
			c = content and content.Uri or ""
		end
		print(
			("CUR|%s|%s|%s|%s"):format(
				d.Name,
				tostring(get(d, "BaseMaterial")),
				tostring(get(d, "StudsPerTile")),
				tostring(c)
			)
		)
	end
end
