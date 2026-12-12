--!strict
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Agile = require(Shared.Agile)
local Net = require(Shared.Net)
local SprintService = {}
type Entry = { humanoid: Humanoid, state: Agile.State, seated: RBXScriptConnection }
local entries: { [Player]: Entry } = {}

local function detach(player: Player)
	local entry = entries[player]
	if entry then
		entry.seated:Disconnect()
		entries[player] = nil
	end
end

-- CharacterAdded puede adelantarse a la entrada en Workspace. El primer
-- evento de sprint también puede llegar mientras se inicializa el personaje.
local function ensure(player: Player, h: Humanoid): Agile.State
	local entry = entries[player]
	if entry and entry.humanoid == h then
		return entry.state
	end
	detach(player)
	local state = Agile.new()
	local seated = h.Seated:Connect(function()
		state.fast = false
		state.locked = false
	end)
	entries[player] = { humanoid = h, state = state, seated = seated }
	h:SetAttribute("Energy", 100)
	h:SetAttribute("Tired", false)
	h:SetAttribute("SprintRequested", false)
	return state
end

local function watch(player: Player)
	local function attach(character: Model)
		local h = character:WaitForChild("Humanoid", 10)
		if h and h:IsA("Humanoid") and player.Parent == Players and player.Character == character then
			ensure(player, h)
		end
	end
	player.CharacterRemoving:Connect(function(character)
		local entry = entries[player]
		if entry and entry.humanoid.Parent == character then
			detach(player)
		end
	end)
	player.CharacterAdded:Connect(attach)
	if player.Character then
		task.spawn(attach, player.Character)
	end
end

function SprintService.start()
	Players.PlayerRemoving:Connect(detach)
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
		if not h or h.Health <= 0 or h.Sit or h.PlatformStand then
			return
		end
		local state = ensure(player, h)
		state.fast = enabled
		state.locked = locked
	end)
	game:GetService("RunService").Heartbeat:Connect(function(dt)
		for player, entry in entries do
			local h, state = entry.humanoid, entry.state
			if h.Health <= 0 or not player.Character or h.Parent ~= player.Character then
				detach(player)
				continue
			end
			if not h:IsDescendantOf(workspace) then
				continue
			end
			local root = h.RootPart
			if not root then
				continue
			end
			-- MoveDirection no se replica. Usar velocidad horizontal observada por el servidor.
			local v = root.AssemblyLinearVelocity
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
