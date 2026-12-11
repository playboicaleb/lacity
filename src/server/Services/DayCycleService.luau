--!strict
-- Avanza la hora del día. Las luces las mezcla cada cliente (LightingController).

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config.Lighting)

local DayCycleService = {}

function DayCycleService.start()
	-- nubes dinámicas (el sistema de luces les cambia el color)
	local terrain = workspace.Terrain
	if not terrain:FindFirstChildOfClass("Clouds") then
		local clouds = Instance.new("Clouds")
		clouds.Cover = 0.603
		clouds.Density = 0.974
		clouds.Parent = terrain
	end

	Lighting.ClockTime = Config.StartClockTime
	local hoursPerSecond = 24 / (Config.DayLengthMinutes * 60)
	local clock = Config.StartClockTime
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		clock = (clock + dt * hoursPerSecond) % 24
		acc += dt
		if acc >= 0.5 then -- no hace falta replicar cada frame
			acc = 0
			Lighting.ClockTime = clock
		end
	end)
end

return DayCycleService
