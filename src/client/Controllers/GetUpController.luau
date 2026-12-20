--!strict
-- Dibuja en cada cliente la animación de levantarse de cualquier R15 (propio, de otros
-- jugadores o muñecos). El servidor marca el modelo con la etiqueta y decide cuándo acaba.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local GetUp = require(game:GetService("ReplicatedStorage").Shared.Physics.GetUp)

local TAG = "LaCityGetUp"
local player = game:GetService("Players").LocalPlayer
-- Motor6D clásicos o AnimationConstraint (Avatar Joint Upgrade): los dos tienen Transform.
local active: { [Model]: { [string]: any } } = {}

local function track(character: Instance)
	if not character:IsA("Model") then
		return
	end
	local motors = {}
	for _, item in character:GetDescendants() do
		if
			(item:IsA("Motor6D") or item:IsA("AnimationConstraint")) and table.find(GetUp.JOINTS, item.Name)
		then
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
			-- El dueño de la física es el propio jugador: aquí se sujeta la raíz de pie
			-- (sin anclarla) y desde aquí se replica a los demás.
			local target = character:GetAttribute("R15GetUpCF")
			local root = character:FindFirstChild("HumanoidRootPart")
			if
				character == player.Character
				and typeof(target) == "CFrame"
				and root
				and root:IsA("BasePart")
			then
				root.CFrame = target
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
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
