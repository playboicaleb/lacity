-- Prueba: sin hierba (matas, maleza, trébol, interactiva y pasto nativo)
local _inv = { __IDS__ }
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config.Vegetation)
local SSS = game.ServerScriptService.Server.Services
require(SSS.LibraryService).load()
require(SSS.MapService).build()
-- Medir la mayor franja continua de arena desde el mar tras construir los vóxeles.
local terrain = RaycastParams.new()
terrain.FilterType = Enum.RaycastFilterType.Include
terrain.FilterDescendantsInstances = { workspace.Terrain }
terrain.IgnoreWater = false
local sum, count, minWidth, maxWidth = 0, 0, math.huge, 0
for along = 450, 6450, 100 do
	local width, run = 0, 0
	for u = -700, 500, 10 do
		local x = -3800 + 0.63 * along + 0.7766 * u
		local z = -2800 + 0.7766 * along - 0.63 * u
		local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -700, 0), terrain)
		if hit and hit.Material == Enum.Material.Sand then
			run += 10
			width = math.max(width, run)
		else
			run = 0
		end
	end
	print("CORTE", along, width)
	sum += width
	count += 1
	minWidth = math.min(minWidth, width)
	maxWidth = math.max(maxWidth, width)
end
print("PLAYA cortes/media/min/max", count, sum / count, minWidth, maxWidth)
local eye = Vector3.new(-2152.936, 87.5, -1811.718)
for _, angle in { 0.7, 1, 1.3 } do
	for _, distance in { 900, 1400 } do
		local ray = Vector3.new(-math.cos(angle) * distance, -eye.Y, math.sin(angle) * distance)
		local hit = workspace:Raycast(eye, ray + ray.Unit * 5)
		print("BALCON", angle, distance, hit and hit.Material, hit and hit.Instance:GetFullName())
	end
end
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
