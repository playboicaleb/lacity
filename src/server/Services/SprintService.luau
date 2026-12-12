--!strict
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)
local Movement = require(Shared.Config.Movement)
local SprintService = {}
type Run = { humanoid: Humanoid, walk: number, connections: { RBXScriptConnection } }
local running: { [Player]: Run } = {}
local lastStart: { [Player]: number } = {}

local function stop(player: Player)
	local run = running[player]
	if not run then
		return
	end
	running[player] = nil
	for _, connection in run.connections do
		connection:Disconnect()
	end
	local h = run.humanoid
	if h.Parent and h.WalkSpeed == Movement.SprintSpeed then
		h.WalkSpeed = run.walk
	end
end

local function request(player: Player, character: any, enabled: any)
	if typeof(enabled) ~= "boolean" or not character or character ~= player.Character then
		return
	end
	if not enabled then
		stop(player)
		return
	end
	local now = os.clock()
	if running[player] or now - (lastStart[player] or -1) < 0.1 then
		return
	end
	lastStart[player] = now
	local h = character:FindFirstChildOfClass("Humanoid") :: Humanoid?
	if
		not h
		or h.Health <= 0
		or h.Sit
		or h.SeatPart
		or h.PlatformStand
		or h.WalkSpeed <= 0
		or h.WalkSpeed >= Movement.SprintSpeed
	then
		return
	end
	local function cancel()
		stop(player)
	end
	running[player] = {
		humanoid = h,
		walk = h.WalkSpeed,
		connections = {
			h.Died:Connect(cancel),
			h:GetPropertyChangedSignal("Sit"):Connect(cancel),
			h:GetPropertyChangedSignal("PlatformStand"):Connect(cancel),
			player.CharacterRemoving:Connect(cancel),
		},
	}
	h.WalkSpeed = Movement.SprintSpeed
end

function SprintService.start()
	Net.get("Sprint").OnServerEvent:Connect(request)
	Players.PlayerRemoving:Connect(function(player)
		stop(player)
		lastStart[player] = nil
	end)
end
return SprintService
