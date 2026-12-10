--!strict
-- Arranque del servidor. Cada servicio expone start(); el orden importa.

local Services = script.Services

local order = {
	"MapService",
	"DataService",
	"EconomyService",
	"JobService",
	"VehicleService",
}

require(game:GetService("ReplicatedStorage").Shared.Net) -- crea los RemoteEvents antes que nada

for _, name in order do
	local service = require(Services:FindFirstChild(name) :: ModuleScript) :: any
	service.start()
end

print("[LaCity] Servidor listo")
