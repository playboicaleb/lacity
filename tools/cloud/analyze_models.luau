-- Prueba aislada PR 42: reemplazo de sicomoro por higuera.
local _inv = { __IDS__ }
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config.Vegetation)
local SSS = game.ServerScriptService.Server.Services
assert(Config.Species.Sycamore == nil, "Sicomoro sigue configurado")
assert(Config.Species.Fig.pack == 95016802576171 and Config.Species.Fig.name == "Fig1", "Pack incorrecto")
assert(Config.Grass == false, "Hierba activada")
local weight = 0
for _, e in Config.Biomes.park.species do
	if e.species == "Fig" then
		weight += e.weight
	end
	assert(e.species ~= "Sycamore", "Sicomoro sigue en parque")
end
assert(weight == 0.008, "Peso de higuera incorrecto")
if not RS:FindFirstChild("Vegetation") then
	require(SSS.VegetationService).start()
end
local fig = RS.Vegetation:FindFirstChild("Fig")
assert(fig and fig:IsA("Model") and fig:FindFirstChildWhichIsA("BasePart", true), "Fig1 no carga")
assert(not RS.Vegetation:FindFirstChild("Sycamore"), "Plantilla de sicomoro sigue presente")
print("PR42 OK: Fig1 cargada, peso", weight, "partes", fig:GetAttribute("Parts"))
