--!strict
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Agile = require(Shared.Agile)
local Net = require(Shared.Net)
local SprintService = {}
local states: { [Humanoid]: Agile.State } = {}

local function attach(character: Model)
	local h = character:WaitForChild("Humanoid", 10)
	if not h or not h:IsA("Humanoid") then
		return
	end
	-- CharacterAdded puede llegar antes de que el personaje esté en workspace. Antes aquí se
	-- salía sin crear el estado y el sprint no funcionaba nunca (andar = correr).
	while not character.Parent do
		character.AncestryChanged:Wait()
	end
	local state = Agile.new()
	states[h] = state
	-- Borrar el estado solo cuando el personaje desaparece de verdad. Antes se borraba en el
	-- primer Heartbeat si el personaje aún no estaba en workspace (CharacterAdded puede llegar
	-- antes), y entonces el sprint no funcionaba nunca: andar y correr iban igual.
	h.AncestryChanged:Connect(function()
		if not h:IsDescendantOf(game) then
			states[h] = nil
		end
	end)
	h:SetAttribute("Energy", 100)
	h:SetAttribute("Tired", false)
	h:SetAttribute("SprintRequested", false)
	h.Seated:Connect(function()
		state.fast = false
		state.locked = false
	end)
end
local function watch(player: Player)
	player.CharacterAdded:Connect(attach)
	if player.Character then
		task.spawn(attach, player.Character)
	end
end

-- Para pruebas en servidor (tools/cloud): seguir un personaje sin jugador y pedir sprint.
SprintService.attach = attach
function SprintService.request(h: Humanoid, enabled: boolean)
	local state = states[h]
	if state then
		state.fast = enabled
	end
end

function SprintService.start()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Net.get("Sprint").OnServerEvent:Connect(function(player, character, enabled, locked)
		if
			not character
			or character ~= player.Character
			or typeof(enabled) ~= "boolean"
			or typeof(locked) ~= "boolean"
		then
			return
		end
		local h = character:FindFirstChildOfClass("Humanoid")
		local state = h and states[h]
		if not state or not h or h.Health <= 0 or h.Sit or h.PlatformStand then
			return
		end
		state.fast = enabled
		state.locked = locked
	end)
	game:GetService("RunService").Heartbeat:Connect(function(dt)
		for h, state in states do
			if not h:IsDescendantOf(game) or h.Health <= 0 then
				states[h] = nil
				continue
			end
			local root = h.RootPart
			if not root or not h:IsDescendantOf(workspace) then
				continue
			end
			-- MoveDirection no se replica. Velocidad horizontal observada por el servidor: la de la
			-- física y, si llega a 0 (personaje simulado por el cliente), la del cambio de posición.
			local pos = root.Position
			local moved = if state.lastPos
				then (pos - state.lastPos) / math.max(dt, 1 / 240)
				else Vector3.zero
			state.lastPos = pos
			if moved.Magnitude > 80 then -- teletransporte o reaparición
				moved = Vector3.zero
			end
			local physics = root.AssemblyLinearVelocity
			local v = if Vector3.new(physics.X, 0, physics.Z).Magnitude > 0.5 then physics else moved
			local seated = h.Sit or h.SeatPart ~= nil or h.PlatformStand
			if seated then
				state.fast = false
				state.locked = false
			end
			local speed = Agile.step(
				state,
				dt,
				Vector3.new(v.X, 0, v.Z),
				root.CFrame.LookVector,
				h.FloorMaterial ~= Enum.Material.Air,
				seated
			)
			if h.WalkSpeed > 0 and not seated then
				local rounded = math.round(speed * 10) / 10
				if h.WalkSpeed ~= rounded then
					h.WalkSpeed = rounded
				end
			end
			if state.fast ~= h:GetAttribute("SprintRequested") then
				h:SetAttribute("SprintRequested", state.fast)
			end
			local pct = math.floor(state.energy * 100 + 0.5)
			if pct ~= h:GetAttribute("Energy") then
				h:SetAttribute("Energy", pct)
			end
			if state.tired ~= h:GetAttribute("Tired") then
				h:SetAttribute("Tired", state.tired)
			end
		end
	end)
end
return SprintService
