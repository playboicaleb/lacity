-- Prueba (código de la rama): parcelas de prueba del césped junto a la aparición
local _ = 15
local _inv = { __IDS__ }
local SSS = game.ServerScriptService.Server.Services
require(SSS.LibraryService).load()
require(SSS.MapService).build()
task.wait()
require(SSS.VegetationService).start()
task.wait(5)
local T = workspace.Terrain
local sp = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
print("SPAWN", sp and sp.Position)
if sp then
	for i = 1, 4 do
		local c = sp.Position + Vector3.new(24, 0, (i - 3) * 20)
		local corner = Vector3.new(math.floor(c.X / 4) * 4, math.floor(c.Y / 4) * 4, math.floor(c.Z / 4) * 4)
		local r = T:ReadVoxelChannels(Region3.new(corner, corner + Vector3.new(16, 4, 16)), 4, { "SolidMaterialIndex", "SolidMaterial", "SolidOccupancy" })
		print("PAD", i, r.SolidMaterialIndex[2][1][2], r.SolidMaterial[2][1][2], r.SolidOccupancy[2][1][2])
	end
end
print("FIN")
