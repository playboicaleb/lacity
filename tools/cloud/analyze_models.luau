-- Prueba (código de la rama): pulido 1b de luz, coche y terreno (horizonte, sombras, barniz).
local _ = { __IDS__ }
local SSS = game.ServerScriptService.Server.Services
local CarSkins = require(SSS.CarSkins)
-- materiales del coche tal como viene de la tienda (antes del retoque)
local raw = game:GetService("InsertService"):LoadAsset(8616533377)
local stats = {}
for _, d in raw:GetDescendants() do
	if d:IsA("BasePart") and d.Transparency < 1 then
		local k = ("%s refl=%.2f"):format(d.Material.Name, d.Reflectance)
		stats[k] = (stats[k] or 0) + 1
	end
end
for k, v in stats do
	print("CRUDO", k, v)
end
CarSkins.load()
local skin = CarSkins.wait("tormenta", 30)
local after, bright = {}, 0
for _, d in skin.model:GetDescendants() do
	if d:IsA("BasePart") then
		local k = ("%s refl=%.2f"):format(d.Material.Name, d.Reflectance)
		after[k] = (after[k] or 0) + 1
		if math.max(d.Color.R, d.Color.G, d.Color.B) > 0.89 and d.Material ~= Enum.Material.Neon then
			bright += 1
		end
	end
end
for k, v in after do
	print("RETOCADO", k, v)
end
print("PIEZAS_BLANCO_PURO", bright)
local t0 = os.clock()
require(SSS.MapService).build()
print(("MAPA %.1f s"):format(os.clock() - t0))
task.wait()
-- muestreo del material del terreno en una rejilla
local count, total = {}, 0
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { workspace.Terrain }
for x = -3000, 3000, 60 do
	for z = -3000, 3000, 60 do
		local r = workspace:Raycast(Vector3.new(x, 2000, z), Vector3.new(0, -4000, 0), rp)
		if r then
			count[r.Material.Name] = (count[r.Material.Name] or 0) + 1
			total += 1
		end
	end
end
for k, v in count do
	print(("TERRENO %s %.1f%%"):format(k, 100 * v / total))
end
local Lighting = require(game.ReplicatedStorage.Shared.Config.Lighting)
print("LUZ_KEYFRAMES", #Lighting.Keyframes)
