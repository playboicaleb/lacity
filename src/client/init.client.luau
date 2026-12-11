--!strict
-- Arranque del cliente. Los controladores solo dibujan y envían peticiones al servidor.

local Controllers = script.Controllers

-- RagdollController quitado por ahora (Caleb, 2026-12-11)
for _, name in { "HudController", "VehicleController", "SpeedController", "LightingController" } do
	local controller = require(Controllers:FindFirstChild(name) :: ModuleScript) :: any
	controller.start()
end
