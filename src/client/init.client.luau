--!strict
-- Arranque del cliente. Los controladores solo dibujan y envían peticiones al servidor.

local Controllers = script.Controllers

-- RagdollController quitado por ahora (Caleb, 2026-12-11)
for _, name in
	{
		"MapaController", -- mapa completo y GPS (antes que el HUD: el minimapa lo usa)
		"HudController",
		"AjustesController", -- botón ⚙ junto a los de Roblox: ajustes y misiones
		"VehicleController",
		"RadioController",
		"DrivingView",
		"SprintController",
		"R15Controller",
		"GetUpController",
		"SpeedController",
		"SkyController",
		-- Water Lab y botones de probar calles quitados de la pantalla (Caleb, 2026-12-27); el código queda
		"TerrainTexturesController", -- arena/césped propios: precarga y redibuja (salían blancos en iPhone)
		"StreetLightController",
		"OceanController",
		"TallerController", -- taller del juego (solo desarrolladores)
	}
do
	local controller = require(Controllers:FindFirstChild(name) :: ModuleScript) :: any
	controller.start()
end

-- vegetación (sigue la calidad gráfica del cielo)
local Vegetation = require(Controllers:FindFirstChild("VegetationController") :: ModuleScript) :: any
Vegetation.start(require(Controllers:FindFirstChild("SkyController") :: ModuleScript))

-- Sentado en un coche (conductor o pasajero) no se ofrecen los avisos de subir a otra plaza
do
	local Prompts = game:GetService("ProximityPromptService")
	local player = game:GetService("Players").LocalPlayer
	local function watch(character: Model)
		local h = character:WaitForChild("Humanoid") :: Humanoid
		local function update()
			Prompts.Enabled = h.SeatPart == nil
		end
		h:GetPropertyChangedSignal("SeatPart"):Connect(update)
		h.Died:Connect(function()
			Prompts.Enabled = true
		end)
		update()
	end
	player.CharacterAdded:Connect(watch)
	if player.Character then
		task.spawn(watch, player.Character)
	end
end
