-- Mapa (Caleb, 2026-12-28) v4: ¿por qué el minimapa sale azul (agua) sobre el césped? Mide el suelo.
local RS = game:GetService("ReplicatedStorage")
local services = game:GetService("ServerScriptService").Server.Services
local okb, err = pcall(require(services.MapService).build)
print("[Mapa] mapa", okb, err)
task.wait(2)
local Mapa = require(services.MapaService)
local v = Mapa.buildGround()
local counts = {}
for k, n in (v or ""):gmatch("(%a)(%d+)") do
	counts[k] = (counts[k] or 0) + tonumber(n)
end
print("[Mapa] celdas W", counts.W, "L", counts.L, "S", counts.S, "G", counts.G)
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { workspace.Terrain }
params.IgnoreWater = false
local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
local pts = { { 0, 0 }, { -1350, -950 }, { 500, 500 }, { 1500, 1200 } }
if spawn then
	table.insert(pts, 1, { spawn.Position.X, spawn.Position.Z })
end
for _, p in pts do
	local hit = workspace:Raycast(Vector3.new(p[1], 2000, p[2]), Vector3.new(0, -4000, 0), params)
	print("[Mapa] punto", p[1], p[2], hit and hit.Material.Name, hit and math.floor(hit.Position.Y * 10) / 10)
end
