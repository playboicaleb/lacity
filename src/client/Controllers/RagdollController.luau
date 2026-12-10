--!strict
-- Lado cliente del ragdoll: pone tu Humanoid en Physics cuando el servidor te tumba, aplica el
-- empujón y te levanta después. También detecta si te atropella un coche o caes de muy alto.

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared

local Net = require(Shared.Net)

local player = Players.LocalPlayer

local RagdollController = {}

local CAR_HIT_SPEED = 35 -- velocidad relativa (studs/s) a partir de la que un coche te tumba
local FALL_SPEED = 110 -- caída a esta velocidad o más = ragdoll al aterrizar

local function watch(character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	local down = false
	local lastAsk = 0

	local function ask(reason: string, impulse: Vector3?)
		if down or humanoid.SeatPart or humanoid.Health <= 0 or os.clock() - lastAsk < 1 then
			return
		end
		lastAsk = os.clock()
		Net.get("RagdollRequest"):FireServer(reason, impulse)
	end

	-- atropellos: cualquier pieza de un coche (carpeta workspace.Vehicles) que te toque rápido
	local vehicles = workspace:WaitForChild("Vehicles", 30)
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") then
			part.Touched:Connect(function(hit)
				if not vehicles or not hit:IsDescendantOf(vehicles) then
					return
				end
				local relative = hit.AssemblyLinearVelocity - root.AssemblyLinearVelocity
				if relative.Magnitude >= CAR_HIT_SPEED then
					ask("car", hit.AssemblyLinearVelocity * 0.7 + Vector3.new(0, 35, 0))
				end
			end)
		end
	end

	-- caídas desde muy alto
	local maxFall = 0
	humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Freefall then
			maxFall = 0
		elseif new == Enum.HumanoidStateType.Landed then
			if maxFall >= FALL_SPEED then
				ask("fall", nil)
			end
			maxFall = 0
		end
	end)
	task.spawn(function()
		while character.Parent do
			if humanoid:GetState() == Enum.HumanoidStateType.Freefall then
				maxFall = math.max(maxFall, -root.AssemblyLinearVelocity.Y)
			end
			task.wait(0.05)
		end
	end)

	return function(on: boolean, impulse: Vector3?)
		down = on
		if on then
			humanoid.AutoRotate = false
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
			if impulse then
				root.AssemblyLinearVelocity += impulse
			end
		else
			humanoid.AutoRotate = true
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
end

function RagdollController.start()
	local apply: ((boolean, Vector3?) -> ())? = nil
	local function onCharacter(character: Model)
		apply = nil
		apply = watch(character)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
	Net.get("Ragdoll").OnClientEvent:Connect(function(on: boolean, impulse: Vector3?)
		if apply then
			apply(on, impulse)
		end
	end)
end

return RagdollController
