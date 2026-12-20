--!strict
-- Dibuja en cada cliente la animación de levantarse de cualquier R15 (propio, de otros
-- jugadores o muñecos). El servidor marca el modelo con la etiqueta y decide cuándo acaba.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local GetUp = require(game:GetService("ReplicatedStorage").Shared.Physics.GetUp)

local TAG = "LaCityGetUp"
local active: { [Model]: { [string]: Motor6D } } = {}

local function track(character: Instance)
	if not character:IsA("Model") then
		return
	end
	local motors = {}
	for _, item in character:GetDescendants() do
		if item:IsA("Motor6D") and table.find(GetUp.JOINTS, item.Name) then
			motors[item.Name] = item
		end
	end
	active[character] = motors
end

local function start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(track)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(character)
		active[character :: Model] = nil
	end)
	for _, character in CollectionService:GetTagged(TAG) do
		track(character)
	end
	-- PreSimulation va después del Animator: estas poses sustituyen a las del Animate.
	RunService.PreSimulation:Connect(function()
		local now = workspace:GetServerTimeNow()
		for character, motors in active do
			local began = character:GetAttribute("R15GetUpAt")
			local face = character:GetAttribute("R15GetUp")
			if not character.Parent or type(began) ~= "number" or type(face) ~= "string" then
				continue
			end
			local pose = GetUp.pose(face, math.max(0, now - began))
			if not pose then
				active[character] = nil
				continue
			end
			for name, motor in motors do
				local transform = pose[name]
				if transform and motor.Parent then
					motor.Transform = transform
				end
			end
		end
	end)
end

return { start = start }
