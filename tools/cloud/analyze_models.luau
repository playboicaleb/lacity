-- Prueba: sin hierba (matas, maleza, trébol, interactiva y pasto nativo)
local _inv = { __IDS__ }
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config.Vegetation)
local SSS = game.ServerScriptService.Server.Services
require(SSS.LibraryService).load()
require(SSS.MapService).build()
print("DECORATION", workspace.Terrain.Decoration, "GRASS", Config.Grass)
for name, b in Config.Biomes do
	local s = {}
	for _, e in b.species do
		table.insert(s, e.species)
	end
	print("BIOME", name, table.concat(s, ","))
end
for q, v in Config.Qualities do
	print("Q", q, v.interaction)
end
local Scatter = require(RS.Shared.Vegetation.Scatter)
print("SCATTER ok", Scatter ~= nil)
print("FIN")
