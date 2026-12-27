-- Reforma como mapa normal (Caleb, 2026-12-27): construye la ciudad SIN tocar MapService.layout
-- (el valor por defecto) y comprueba que sale la reforma, sin errores, con aparición, paradas de
-- taxi y minimapa.
local services = game:GetService("ServerScriptService").Server.Services
local CollectionService = game:GetService("CollectionService")
require(services.LibraryService).load()
local map = require(services.MapService)
print("[Reforma] trazado por defecto:", map.layout)
local t0 = os.clock()
local ok, err = pcall(map.build)
print("[Reforma] build", ok, err, ("%.1f s"):format(os.clock() - t0))
task.wait()
local city = workspace:FindFirstChild("City")
local parts = 0
for _, v in (city and city:GetDescendants() or {}) do
	if v:IsA("BasePart") then
		parts += 1
	end
end
print("[Reforma] piezas", parts, "aeropuerto", city and city:FindFirstChild("Airport", true) ~= nil)
local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
print("[Reforma] aparición", spawn and spawn.Name, spawn and tostring(spawn.Position))
print("[Reforma] paradas de taxi", #CollectionService:GetTagged("TaxiStop"))
local mini = game:GetService("ReplicatedStorage"):FindFirstChild("MiniMap")
print("[Reforma] minimapa tramos", mini and #string.split(mini.Value, ";") or 0)
print("[Reforma] MapBuilt", workspace:GetAttribute("MapBuilt"))

-- 4 arreglos (2026-12-27): agua donde estaban el lago y el canal, y pendiente de la ciudad
local O, U, V = Vector2.new(-1494, 0), Vector2.new(0.668, 0.744), Vector2.new(0.744, -0.668)
local function world(u: number, v: number): Vector2
	return O + U * u + V * v
end
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { workspace.Terrain }
params.IgnoreWater = false
local function probe(u: number, v: number): (number?, string)
	local p = world(u, v)
	local hit = workspace:Raycast(Vector3.new(p.X, 800, p.Y), Vector3.new(0, -1200, 0), params)
	return hit and hit.Position.Y, hit and hit.Material.Name or "nada"
end
for _, q in
	{
		{ "lago", 4200, 700 },
		{ "lago2", 3900, 900 },
		{ "canal", 5730, 1500 },
		{ "canal2", 5730, 2500 },
		{ "canal3", 5700, 600 },
		{ "marina", 5100, 1500 },
	}
do
	local y, m = probe(q[2], q[3])
	print("[Reforma] agua", q[1], m, y and ("%.1f"):format(y))
end
local slopes = {}
for u = -3200, 4400, 200 do
	for v = 1000, 3600, 200 do
		local a = probe(u, v)
		local b = probe(u + 100, v)
		local c = probe(u, v + 100)
		if a and b and c then
			table.insert(slopes, math.sqrt((b - a) ^ 2 + (c - a) ^ 2) / 100)
		end
	end
end
table.sort(slopes)
print(
	"[Reforma] pendiente ciudad mediana",
	("%.3f"):format(slopes[#slopes // 2] or -1),
	"p95",
	("%.3f"):format(slopes[math.floor(#slopes * 0.95)] or -1),
	"n",
	#slopes
)
