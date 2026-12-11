-- Prueba: cómo están configuradas las variantes del pack que sí se ven en el terreno, y las nuevas.
local _ = 10
local _inv = { __IDS__ }
local MS = game:GetService("MaterialService")
require(game.ServerScriptService.Server.Services.LibraryService).load()
for _, n in { "Grass 1", "Ground 1", "Sand 1", "LaCity Grass", "LaCity Leafy", "LaCity Dry" } do
	local v = MS:FindFirstChild(n) :: any
	if v then
		local props = {}
		for _, p in { "BaseMaterial", "MaterialPattern", "StudsPerTile", "CustomPhysicalProperties", "Reflectance" } do
			local ok, val = pcall(function()
				return v[p]
			end)
			table.insert(props, p .. "=" .. (if ok then tostring(val) else "?"))
		end
		for _, p in { "ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap", "ColorMapContent", "TexturePack" } do
			local ok, val = pcall(function()
				return v[p]
			end)
			table.insert(props, p .. "=" .. (if ok then tostring(val) else "no"))
		end
		print("VAR", n, table.concat(props, " "))
	end
end
print("FIN")
