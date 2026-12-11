-- Prueba (código de la rama): materiales del suelo y reparto de vegetación en el mapa real.
local _ = 9
local _inv = { __IDS__ }
local RS = game:GetService("ReplicatedStorage")
local MS = game:GetService("MaterialService")
local SSS = game.ServerScriptService.Server.Services

-- 1) materiales: variantes nuevas y sustituciones
require(SSS.LibraryService).load()
for _, n in { "LaCity Grass", "LaCity Leafy", "LaCity Dry", "Sand 1" } do
	local v = MS:FindFirstChild(n)
	print("VARIANTE", n, v and v.ClassName, v and (v :: any).BaseMaterial, v and (v :: any).StudsPerTile)
end
for _, m in { Enum.Material.Grass, Enum.Material.LeafyGrass, Enum.Material.Ground, Enum.Material.Sand } do
	print("OVERRIDE", m.Name, MS:GetBaseMaterialOverride(m))
end

-- 2) plantillas
local t0 = os.clock()
require(SSS.VegetationService).start()
local folder = RS:FindFirstChild("Vegetation")
local Config = require(RS.Shared.Config.Vegetation)
local missing = {}
for key in Config.Species do
	local m = folder and folder:FindFirstChild(key)
	if not m then
		table.insert(missing, key)
	else
		local _, size = (m :: Model):GetBoundingBox()
		print(
			("PLANTILLA %s %.1fx%.1fx%.1f piezas=%d"):format(
				key,
				size.X,
				size.Y,
				size.Z,
				m:GetAttribute("Parts") or 0
			)
		)
	end
end
print("FALTAN", #missing, table.concat(missing, " "))
local ig = folder and folder:FindFirstChild("InteractiveGrass")
local bones = 0
if ig then
	for _, d in ig:GetDescendants() do
		if d:IsA("Bone") then
			bones += 1
		end
	end
end
print("HIERBA_INTERACTIVA", ig ~= nil, "huesos=" .. bones, ("%.2f s"):format(os.clock() - t0))

-- 3) mapa y reparto
t0 = os.clock()
require(SSS.MapService).build()
print(("MAPA %.1f s"):format(os.clock() - t0))
task.wait()
local Scatter = require(RS.Shared.Vegetation.Scatter)
local Sampler = require(RS.Shared.Vegetation.Sampler).new()
local biomes, species, heights = {}, {}, {}
local chunks, plants, time, miss = 0, 0, 0, 0
for cx = -45, 45, 3 do
	for cz = -45, 45, 3 do
		local c0 = os.clock()
		local list, m = Scatter.chunk(cx, cz, 1, function(x, z)
			local s = Sampler.sample(x, z)
			if s then
				local b = s.biome or "nada"
				biomes[b] = (biomes[b] or 0) + 1
				if s.biome == "park" or s.biome == "hills" then
					table.insert(heights, s.position.Y)
				end
			end
			return s
		end)
		time += os.clock() - c0
		chunks += 1
		miss += m
		plants += #list
		for _, p in list do
			species[p.species] = (species[p.species] or 0) + 1
		end
	end
	if cx % 9 == 0 then
		task.wait()
	end
end
local function dump(tag, t)
	local s = {}
	for k, v in t do
		table.insert(s, k .. "=" .. v)
	end
	table.sort(s)
	print(tag, table.concat(s, " "))
end
dump("BIOMAS", biomes)
dump("ESPECIES", species)
table.sort(heights)
print(
	"ALTURA_CESPED p10/p50/p90/p99",
	heights[math.floor(#heights * 0.1) + 1],
	heights[math.floor(#heights * 0.5) + 1],
	heights[math.floor(#heights * 0.9) + 1],
	heights[math.floor(#heights * 0.99) + 1]
)
print(
	("REPARTO chunks=%d plantas=%d (%.1f/chunk) sin_suelo=%d %.2f ms/chunk"):format(
		chunks,
		plants,
		plants / chunks,
		miss,
		time / chunks * 1000
	)
)
print("PARCELAS", #game:GetService("CollectionService"):GetTagged("Plot"))
print("FIN")
