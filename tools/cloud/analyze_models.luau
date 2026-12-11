-- Prueba (código de la rama): las variantes del terreno llegan desde el modelo subido.
local _ = 12
local _inv = { __IDS__ }
local MS = game:GetService("MaterialService")
require(game.ServerScriptService.Server.Services.LibraryService).load()
for _, m in { Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Ground, Enum.Material.Sand } do
	local name = MS:GetBaseMaterialOverride(m)
	local v = MS:FindFirstChild(name)
	print("OVERRIDE", m.Name, name, v and v.ClassName, v and (v :: any).StudsPerTile)
end
print("FIN")
