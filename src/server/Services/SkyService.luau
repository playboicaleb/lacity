--!strict
-- SkyService: dueño de la hora y del clima (los mismos para todos los jugadores).
-- No dibuja nada: guarda el estado en ReplicatedStorage.SkyState y cada cliente lo aplica
-- (SkyController). También atiende el panel de pruebas, solo para desarrolladores.

local Lighting = game:GetService("Lighting")
local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Sky.SkyConfig)
local SkyClock = require(Shared.Sky.SkyClock)
local Net = require(Shared.Net)

local SkyService = {}

local state: Configuration
local baseRate = 24 / (Config.DayLengthMinutes * 60)
local nextWeatherAt = 0

local function now(): number
	return workspace:GetServerTimeNow()
end

-- cambia la hora o la velocidad sin saltos: se fija un ancla nueva en la hora actual
local function reanchor(clock: number?, rate: number?, paused: boolean?)
	local t = now()
	local current = SkyClock.clock(state, t)
	state:SetAttribute("ClockAnchor", clock or current)
	state:SetAttribute("TimeAnchor", t)
	if rate then
		state:SetAttribute("Rate", rate)
	end
	if paused ~= nil then
		state:SetAttribute("Paused", paused)
	end
end

function SkyService.setWeather(name: string, duration: number?)
	if not Config.Weathers[name] then
		return
	end
	local t = now()
	-- si había una transición a medias, la nueva parte del clima que había al final de la anterior
	local _, to, progress = SkyClock.weather(state, t)
	local from = if progress >= 0.5 then to else state:GetAttribute("WeatherFrom") :: string
	state:SetAttribute("WeatherFrom", from)
	state:SetAttribute("WeatherTo", name)
	state:SetAttribute("WeatherStart", t)
	state:SetAttribute("WeatherDuration", duration or Config.WeatherTransition)
end

local function hasRain(): boolean
	return Config.Assets.RainTexture ~= ""
end

local function pickWeather(): string
	local total = 0
	local options = {}
	for _, name in Config.WeatherOrder do
		local w = Config.Weathers[name]
		if w.rain > 0 and not hasRain() then
			continue
		end
		total += w.weight
		table.insert(options, { name, w.weight })
	end
	local r = math.random() * total
	for _, o in options do
		r -= o[2]
		if r <= 0 then
			return o[1]
		end
	end
	return options[1][1]
end

local function scheduleWeather()
	local m = Config.WeatherMinutes
	nextWeatherAt = os.clock() + 60 * (m[1] + math.random() * (m[2] - m[1]))
end

local cachedRank: number? = nil
-- Rango mínimo de admin en el grupo dueño: el de Config.DeveloperRankOf (o 255 = dueño si falla).
local function developerRank(): number
	if cachedRank then
		return cachedRank
	end
	local rank, found = 255, false
	local name = Config.DeveloperRankOf
	if name then
		local ok, userId = pcall(Players.GetUserIdFromNameAsync, Players, name)
		if ok then
			local ok2, groups = pcall(GroupService.GetGroupsAsync, GroupService, userId)
			if ok2 then
				for _, g in groups do
					if g.Id == game.CreatorId then
						rank, found = g.Rank, true
					end
				end
			end
		end
	end
	if found then
		cachedRank = rank -- si falla la consulta se reintenta con el siguiente jugador
	end
	return rank
end

local function isDeveloper(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	if game.CreatorType == Enum.CreatorType.Group then
		local ok, rank = pcall(player.GetRankInGroup, player, game.CreatorId)
		if ok and rank > 0 and rank >= developerRank() then
			return true
		end
	end
	return table.find(Config.Developers, player.UserId) ~= nil
end

local OVERRIDES =
	{ Exposure = true, Haze = true, Glare = true, Density = true, CloudCover = true, Humidity = true }

local function onDev(player: Player, action: any, value: any)
	if not player:GetAttribute("SkyDev") then
		return -- solo desarrolladores autorizados (se comprueba en el servidor)
	end
	if action == "time" and typeof(value) == "number" then
		reanchor(value % 24)
	elseif action == "pause" then
		reanchor(nil, nil, value == true)
	elseif action == "speed" and typeof(value) == "number" then
		reanchor(nil, baseRate * math.clamp(value, 0, 600))
	elseif action == "weather" and typeof(value) == "string" then
		state:SetAttribute("AutoWeather", false)
		SkyService.setWeather(value, 8)
	elseif action == "autoWeather" then
		state:SetAttribute("AutoWeather", value == true)
		scheduleWeather()
	elseif action == "override" and typeof(value) == "table" then
		local name, v = value[1], value[2]
		if typeof(name) == "string" and OVERRIDES[name] and (v == nil or typeof(v) == "number") then
			state:SetAttribute("Ovr_" .. name, v)
		end
	elseif action == "resetOverrides" then
		for name in OVERRIDES do
			state:SetAttribute("Ovr_" .. name, nil)
		end
	end
end

function SkyService.start()
	state = Instance.new("Configuration")
	state.Name = "SkyState"
	state:SetAttribute("ClockAnchor", Config.StartClockTime)
	state:SetAttribute("TimeAnchor", now())
	state:SetAttribute("Rate", baseRate)
	state:SetAttribute("Paused", false)
	state:SetAttribute("WeatherFrom", Config.StartWeather)
	state:SetAttribute("WeatherTo", Config.StartWeather)
	state:SetAttribute("WeatherStart", 0)
	state:SetAttribute("WeatherDuration", 1)
	state:SetAttribute("AutoWeather", Config.AutoWeather)

	-- iluminación más avanzada que permite Roblox (se puede cambiar por script)
	Lighting.GeographicLatitude = Config.Latitude
	Lighting.GlobalShadows = true
	Lighting.ClockTime = SkyClock.clock(state, now())
	pcall(function()
		Lighting.LightingStyle = Enum.LightingStyle.Realistic
		Lighting.PrioritizeLightingQuality = true
	end)
	-- nubes dinámicas (las colorea y mueve cada cliente)
	if not workspace.Terrain:FindFirstChildOfClass("Clouds") then
		Instance.new("Clouds").Parent = workspace.Terrain
	end
	-- el fondo, el sol y la luna los pone cada cliente (SkyModel) sobre el Sky que haya
	if not Lighting:FindFirstChildOfClass("Sky") then
		Instance.new("Sky").Parent = Lighting
	end
	state.Parent = ReplicatedStorage

	Players.PlayerAdded:Connect(function(p)
		p:SetAttribute("SkyDev", isDeveloper(p))
	end)
	for _, p in Players:GetPlayers() do
		p:SetAttribute("SkyDev", isDeveloper(p))
	end
	Net.get("SkyDev").OnServerEvent:Connect(onDev)

	scheduleWeather()
	-- el servidor también lleva la hora en Lighting (para scripts que la lean, p. ej. farolas)
	task.spawn(function()
		while true do
			Lighting.ClockTime = SkyClock.clock(state, now())
			if state:GetAttribute("AutoWeather") and os.clock() >= nextWeatherAt then
				SkyService.setWeather(pickWeather())
				scheduleWeather()
			end
			task.wait(1)
		end
	end)
end

function SkyService.state(): Configuration
	return state
end

return SkyService
