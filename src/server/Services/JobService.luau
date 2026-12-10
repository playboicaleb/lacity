--!strict
-- Trabajo de taxi de prueba: el servidor elige un destino, el jugador conduce hasta él
-- y el servidor comprueba distancia y tiempo antes de pagar.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared

local Economy = require(Shared.Config.Economy)
local Locations = require(Shared.Config.Locations)
local Net = require(Shared.Net)
local EconomyService = require(script.Parent.EconomyService)

local ARRIVE_RADIUS = 25
local START_COOLDOWN = 3

type ActiveJob = { target: Vector3, startedAt: number, reward: number, minSeconds: number }

local JobService = {}
local active: { [Player]: ActiveJob } = {}
local lastStart: { [Player]: number } = {}

local function stops(): { Vector3 }
	local tagged = CollectionService:GetTagged("TaxiStop")
	if #tagged == 0 then
		return Locations.TaxiStops
	end
	local list = {}
	for _, part in tagged do
		if part:IsA("BasePart") then
			table.insert(list, part.Position)
		end
	end
	return list
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function startTaxi(player: Player)
	local now = os.clock()
	if active[player] or now - (lastStart[player] or 0) < START_COOLDOWN then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end
	lastStart[player] = now

	local cfg = Economy.Jobs.Taxi
	local options = stops()
	local target = options[math.random(1, #options)]
	local function flat(v: Vector3): number
		return Vector3.new(v.X, 0, v.Z).Magnitude
	end
	local distance = flat(target - root.Position)
	if distance < ARRIVE_RADIUS * 2 then
		target = options[(table.find(options, target) :: number) % #options + 1]
		distance = flat(target - root.Position)
	end
	local reward = math.clamp(math.floor(distance * cfg.PayPerStud), cfg.MinPay, cfg.MaxPay)

	active[player] = {
		target = target,
		startedAt = now,
		reward = reward,
		minSeconds = distance * cfg.MinSecondsPerStud,
	}
	Net.get("JobUpdate"):FireClient(player, { active = true, target = target, reward = reward })
end

local function arrive(player: Player)
	local job = active[player]
	local root = rootOf(player)
	if not job or not root then
		return
	end
	local offset = root.Position - job.target
	if Vector3.new(offset.X, 0, offset.Z).Magnitude > ARRIVE_RADIUS then
		return -- todavía no ha llegado (o el cliente miente)
	end
	active[player] = nil
	Net.get("JobUpdate"):FireClient(player, { active = false })
	if os.clock() - job.startedAt < job.minSeconds then
		Net.get("Notify"):FireClient(player, "Viaje demasiado rápido: no hay pago.")
		return
	end
	EconomyService.add(player, job.reward, "Taxi")
	Net.get("Notify"):FireClient(player, ("+%d %s"):format(job.reward, Economy.CurrencyName))
end

function JobService.start()
	Net.get("JobStart").OnServerEvent:Connect(function(player: Player, jobName: unknown)
		if jobName == "Taxi" then
			startTaxi(player)
		end
	end)
	Net.get("JobArrive").OnServerEvent:Connect(arrive)
	Players.PlayerRemoving:Connect(function(player)
		active[player] = nil
		lastStart[player] = nil
	end)
end

return JobService
