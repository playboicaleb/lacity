-- Terreno propio (Caleb, 2026-12-27): comprueba que la hierba 3D subida carga como MeshParts con
-- textura, y cuánto terreno sale de cada zona (playa, orilla mojada, barrio, pradera, tierra).
local InsertService = game:GetService("InsertService")
local ok, model = pcall(InsertService.LoadAsset, InsertService, 94661952361980)
print("[Hierba] carga", ok, ok and model.ClassName or model)
if ok then
	for _, d in model:GetDescendants() do
		if d:IsA("MeshPart") then
			local sa = d:FindFirstChildWhichIsA("SurfaceAppearance")
			print(
				"[Hierba]",
				d.Name,
				tostring(d.Size),
				"MeshId",
				d.MeshId ~= "",
				"Textura",
				d.TextureID ~= "" or (sa and sa.ColorMap ~= "") or false,
				"SA",
				sa ~= nil,
				"DoubleSided",
				d.DoubleSided
			)
		end
	end
end
local services = game:GetService("ServerScriptService").Server.Services
require(services.LibraryService).load()
local t0 = os.clock()
local okb, err = pcall(require(services.MapService).build)
print("[Terreno] build", okb, err, ("%.1f s"):format(os.clock() - t0))
task.wait()
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { workspace.Terrain }
local counts, total = {}, 0
for x = -6000, 6000, 60 do
	for z = -6000, 6000, 60 do
		local hit = workspace:Raycast(Vector3.new(x, 900, z), Vector3.new(0, -1400, 0), params)
		if hit then
			counts[hit.Material.Name] = (counts[hit.Material.Name] or 0) + 1
			total += 1
		end
	end
end
for name, c in counts do
	print(("[Terreno] %s %.1f%%"):format(name, 100 * c / total))
end
local MS = game:GetService("MaterialService")
for _, m in { "Sand", "Mud", "Grass", "LeafyGrass", "Ground" } do
	print("[Terreno] variante", m, MS:GetBaseMaterialOverride(Enum.Material[m]))
end

-- plantillas de la pradera que usa el cliente
local okv, errv = pcall(require(services.VegetationService).start)
print("[Hierba] VegetationService", okv, errv)
task.wait(5)
local veg = game:GetService("ReplicatedStorage"):FindFirstChild("Vegetation")
for _, k in { "MeadowTall", "MeadowShort", "MeadowFlowers", "Rock" } do
	local t = veg and veg:FindFirstChild(k, true)
	print("[Hierba] plantilla", k, t ~= nil, t and t:GetAttribute("Height"), t and t:GetAttribute("Parts"))
end
