--!strict
-- Arranque del servidor. Cada servicio expone start(); el orden importa.

local Services = script.Services

local order = {
	"AvatarService", -- todos los avatares al tamaño R15 estándar (caben en los coches)
	"SprintService",
	"CityRagdoll",
	"RadioService",
	"MapService",
	"MemoriaService", -- marcas invisibles de lo que aún no está listo (edificios, palmeras)
	"MapaService", -- suelo y edificios para el mapa completo y el minimapa
	"DataService",
	"EconomyService",
	"MisionService", -- misiones: desbloqueos, premios (dinero y XP), actividades en otro servidor
	-- "JobService", -- trabajo de taxi quitado (Caleb, 2026-12-27)
	"VehicleService",
	-- "RagdollService", -- quitado por ahora (Caleb, 2026-12-11)
	"SkyService", -- hora, clima y panel de pruebas del cielo
	"WaterLab",
	"StreetLab",
	"TallerService", -- taller del juego: alerones de la tienda, grupos y pintura (solo desarrolladores)
	"VegetationService", -- plantillas de vegetación (la vegetación se genera en cada cliente)
}

require(game:GetService("ReplicatedStorage").Shared.Net) -- crea los RemoteEvents antes que nada

for _, name in order do
	-- un servicio que falla no impide que arranquen los demás
	local ok, err = pcall(function()
		local service = require(Services:FindFirstChild(name) :: ModuleScript) :: any
		service.start()
	end)
	if not ok then
		warn(("[LaCity] %s no arrancó: %s"):format(name, tostring(err)))
	end
end

print("[LaCity] Servidor listo")
