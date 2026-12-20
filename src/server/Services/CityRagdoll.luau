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
function City.hit(player, chassis, driver, previous, top)
	if not player or not player.Character or driver.Parent == player.Character then
		return
	end
	local state = track(player)
	if not state or state.h.Sit or state.h.SeatPart or state.character:GetAttribute("R15Fallen") then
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
	return body(state).impact(chassis, previous - state.root.AssemblyLinearVelocity)
end

-- Salir del coche en marcha: el cuerpo sale con la velocidad del coche y cae como ragdoll.
local BAIL_SPEED = 35 -- studs/s (~25 km/h)
local function bail(state, velocity)
	local character = state.character
	if
		character:GetAttribute("R15Fallen")
		or not body(state).fall(math.clamp(velocity.Magnitude / 45, 1.2, 2.5))
	then
		return
	end
	local assemblies = {}
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and not part.Anchored then
			assemblies[part.AssemblyRootPart or part] = true
		end
	end
	for assembly in assemblies do
		local change = velocity * 0.85 - assembly.AssemblyLinearVelocity
		assembly:ApplyImpulse(change * assembly.AssemblyMass)
	end
end

function City.step(player)
	local state = track(player)
	if not state then
		return
	end
	local seat = state.h.SeatPart
	if seat then
		state.seatVelocity = seat.AssemblyLinearVelocity
		return
	end
	local velocity = state.seatVelocity
	state.seatVelocity = nil
	if velocity and velocity.Magnitude > BAIL_SPEED then
		bail(state, velocity)
		return
	end
	if state.landed(true) then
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
