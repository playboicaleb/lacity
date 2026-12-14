--!strict
-- Arranque del cliente. Los controladores solo dibujan y envían peticiones al servidor.

local Controllers = script.Controllers

-- RagdollController quitado por ahora (Caleb, 2026-12-11)
for _, name in
	{
		"HudController",
		"VehicleController",
		"RadioController",
		"DrivingView",
		"SprintController",
		"SpeedController",
		"SkyController",
		"StreetLightController",
	}
do
	local controller = require(Controllers:FindFirstChild(name) :: ModuleScript) :: any
	controller.start()
end

-- vegetación (sigue la calidad gráfica del cielo)
local Vegetation = require(Controllers:FindFirstChild("VegetationController") :: ModuleScript) :: any
Vegetation.start(require(Controllers:FindFirstChild("SkyController") :: ModuleScript))
