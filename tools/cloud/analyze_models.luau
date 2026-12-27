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
