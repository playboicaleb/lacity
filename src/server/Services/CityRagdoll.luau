local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local R15Body = require(script.Parent.R15Body)
local City = {}
local states = {}

function City.release(character)
	local state = states[character]
	states[character] = nil
	if state and state.body then
		state.body.destroy()
	end
end

local function body(state)
	if not state.body then
		state.body = R15Body.new(state.character)
	end
	return state.body
end

local function track(player)
	local character = player.Character
	if not character or player:GetAttribute("InPhysicsLab") then
		return nil
	end
	local h = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not h or not root or h.RigType ~= Enum.HumanoidRigType.R15 or h.Health <= 0 then
		return nil
	end
	local state = states[character]
	if not state or state.root ~= root or state.h ~= h then
		City.release(character)
		state =
			{ character = character, h = h, root = root, landed = R15Body.landingMonitor(character, h, root) }
		states[character] = state
	end
	return state
end

-- Touched de un chasis real, con límites de proximidad y velocidad en el servidor.
function City.hit(character, chassis, driver, previous, top)
	local player = Players:GetPlayerFromCharacter(character)
	if not player or driver.Parent == character then
		return
	end
	local state = track(player)
	if not state or state.h.Sit or state.h.SeatPart or character:GetAttribute("R15Fallen") then
		return
	end
	local localPos = chassis.CFrame:PointToObjectSpace(state.root.Position)
	local half = chassis.Size / 2
	if
		math.abs(localPos.X) > half.X + 3
		or math.abs(localPos.Z) > half.Z + 3
		or math.abs(localPos.Y) > half.Y + 3
	then
		return
	end
	local velocity = chassis.AssemblyLinearVelocity
	if
		velocity.Magnitude > top * 1.6
		or previous.Magnitude > top * 1.6
		or math.max(previous.Magnitude, velocity.Magnitude) < 16
	then
		return
	end
	body(state).impact(chassis, previous - state.root.AssemblyLinearVelocity)
end

function City.step(player)
	local state = track(player)
	if state and state.landed(true) then
		body(state).fall(1.35)
	end
end
function City.start()
	local function watch(player)
		player.CharacterRemoving:Connect(City.release)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		if player.Character then
			City.release(player.Character)
		end
	end)
	-- Una sola lectura por jugador, sin crear restricciones hasta la primera caída.
	local elapsed = 0
	RunService.PreSimulation:Connect(function(dt)
		elapsed += dt
		if elapsed < 1 / 30 then
			return
		end
		elapsed = 0
		for _, player in Players:GetPlayers() do
			City.step(player)
		end
	end)
end
return City
