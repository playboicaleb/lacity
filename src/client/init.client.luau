--!strict
-- Arranque del cliente. Los controladores solo dibujan y envían peticiones al servidor.

local Controllers = script.Controllers

for _, name in
	{ "HudController", "MinimapController", "VehicleController", "SpeedController", "LightingController" }
do
	local controller = require(Controllers:FindFirstChild(name) :: ModuleScript) :: any
	controller.start()
end
