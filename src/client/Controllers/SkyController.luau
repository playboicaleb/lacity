--!strict
-- SkyController: aplica en cada cliente el cielo, la luz, la atmósfera, las nubes y el clima.
-- La hora y el clima vienen del servidor (SkyState); los cálculos están en Shared/Sky/SkyModel.
-- Se ejecuta en el cliente porque son efectos visuales: el sol se mueve cada fotograma sin
-- gastar red, y cada jugador puede elegir su calidad gráfica.

local Content = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sky = Shared:WaitForChild("Sky")
local Config = require(Sky:WaitForChild("SkyConfig"))
local SkyClock = require(Sky:WaitForChild("SkyClock"))
local SkyModel = require(Sky:WaitForChild("SkyModel"))
local WeatherFX = require(script.Parent.Parent:WaitForChild("Sky"):WaitForChild("WeatherFX"))

local SkyController = {}

local state: Instance
local qualityName = "High"
local current: any = nil -- últimos valores calculados (para el panel)
local broken: { [string]: boolean } = {} -- propiedades que el motor no acepta (no reintentar)

local CLASS = {
	Atmosphere = "Atmosphere",
	Bloom = "BloomEffect",
	ColorCorrection = "ColorCorrectionEffect",
	SunRays = "SunRaysEffect",
	Sky = "Sky",
}

-- usa el primer objeto de cada tipo en Lighting y apaga los repetidos (p. ej. los que trae un
-- "shader" de la tienda) para que no se sumen efectos sin control
local function target(group: string): Instance?
	if group == "Lighting" then
		return Lighting
	elseif group == "Clouds" then
		return workspace.Terrain:FindFirstChildOfClass("Clouds")
	end
	local class = CLASS[group]
	if not class then
		return nil
	end
	local found: Instance? = nil
	for _, c in Lighting:GetChildren() do
		if c.ClassName == class then
			if not found then
				found = c
			elseif c:IsA("PostEffect") then
				c.Enabled = false
			end
		end
	end
	if not found then
		found = Instance.new(class);
		(found :: Instance).Parent = Lighting
	end
	return found
end

local function write(inst: Instance, group: string, props: { [string]: any })
	for prop, value in props do
		local key = group .. "." .. prop
		if broken[key] then
			continue
		end
		local ok = pcall(function()
			(inst :: any)[prop] = value
		end)
		if not ok then
			broken[key] = true
			warn("[Sky] propiedad no disponible: " .. key)
		end
	end
end

local function loadSkybox()
	local assets = Config.Assets
	local textures = { assets.SkyboxSide, assets.SkyboxUp, assets.SkyboxDown }
	if table.find(textures, "") then
		return
	end
	-- Precarga las imágenes sin instalarlas sobre el cielo visible.
	local probes: { Decal } = {}
	local seen: { [string]: boolean } = {}
	for _, texture in textures do
		if not seen[texture] then
			seen[texture] = true
			local decal = Instance.new("Decal")
			decal.Texture = texture
			table.insert(probes, decal)
		end
	end
	local loaded = 0
	local ok = pcall(function()
		Content:PreloadAsync(probes, function(_, status)
			if status == Enum.AssetFetchStatus.Success then
				loaded += 1
			end
		end)
	end)
	for _, decal in probes do
		decal:Destroy()
	end
	if not ok or loaded ~= #probes then
		warn("[Sky] No se pudo cargar el skybox. Se mantiene el cielo inicial.")
		return
	end
	local sky = target("Sky")
	if sky then
		write(sky, "Sky", {
			SkyboxBk = assets.SkyboxSide,
			SkyboxFt = assets.SkyboxSide,
			SkyboxLf = assets.SkyboxSide,
			SkyboxRt = assets.SkyboxSide,
			SkyboxUp = assets.SkyboxUp,
			SkyboxDn = assets.SkyboxDown,
		})
	end
end

local function overrides(): { [string]: number }
	local o = {}
	for _, name in { "Exposure", "Haze", "Glare", "Density", "CloudCover", "Humidity" } do
		local v = state:GetAttribute("Ovr_" .. name)
		if typeof(v) == "number" then
			o[name] = v
		end
	end
	return o
end

local function update(dt: number)
	local now = workspace:GetServerTimeNow()
	local q = Config.Qualities[qualityName]
	local from, to, t = SkyClock.weather(state, now)
	local elevation = math.deg(math.asin(math.clamp(Lighting:GetSunDirection().Y, -1, 1)))
	local out = SkyModel.compute({
		clock = Lighting.ClockTime,
		elevation = elevation,
		weather = SkyModel.blendWeather(from, to, t),
		quality = q,
		overrides = overrides(),
		time = now,
	})
	-- relámpagos y lluvia (efectos locales)
	local flash = WeatherFX.update(out, q, dt, Config.Assets.RainTexture)
	if flash > 0 then
		out.Lighting.ExposureCompensation += flash * 1.6
		out.Lighting.Brightness += flash * 3
	end
	for group, props in out do
		if typeof(props) == "table" then
			local inst = target(group)
			if inst then
				write(inst, group, props)
			end
		end
	end
	workspace.GlobalWind = out.Wind
	if Config.SkyboxDrift ~= 0 then
		local sky = Lighting:FindFirstChildOfClass("Sky")
		if sky then
			sky.SkyboxOrientation = Vector3.new(0, (now / 60 * Config.SkyboxDrift) % 360, 0)
		end
	end
	out.Elevation = elevation
	out.Weather = if t >= 0.5 then to else from
	current = out
end

function SkyController.setQuality(name: string)
	if Config.Qualities[name] then
		qualityName = name
	end
end

function SkyController.quality(): string
	return qualityName
end

function SkyController.current(): any
	return current
end

function SkyController.state(): Instance
	return state
end

-- calidad inicial según el nivel de gráficos del jugador en Roblox
local function autoQuality(): string
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel
	end)
	if not ok or level == Enum.SavedQualitySetting.Automatic then
		return "High"
	end
	local n = tonumber(string.match(tostring(level), "%d+")) or 7
	if n <= 3 then
		return "Low"
	elseif n <= 6 then
		return "Medium"
	elseif n <= 8 then
		return "High"
	end
	return "Ultra"
end

function SkyController.start()
	state = ReplicatedStorage:WaitForChild("SkyState")
	qualityName = autoQuality()
	Lighting.ClockTime = SkyClock.clock(state, workspace:GetServerTimeNow())
	task.spawn(loadSkybox)
	-- desenfoques de pantalla que pueda traer algún modelo (borrosos en el móvil)
	for _, d in Lighting:GetChildren() do
		if d:IsA("BlurEffect") or d:IsA("DepthOfFieldEffect") then
			d:Destroy()
		end
	end
	local clockAcc, updAcc, updDt = math.huge, math.huge, 0
	RunService.RenderStepped:Connect(function(dt)
		local q = Config.Qualities[qualityName]
		clockAcc += dt
		updAcc += dt
		updDt += dt
		-- el sol se mueve en el cliente (suave), con la hora sincronizada del servidor
		if clockAcc >= 1 / q.clockHz then
			clockAcc = 0
			Lighting.ClockTime = SkyClock.clock(state, workspace:GetServerTimeNow())
		end
		if updAcc >= 1 / q.updateHz or WeatherFX.flashing() then
			updAcc = 0
			update(updDt)
			updDt = 0
		end
	end)
	require(script.Parent.Parent.Sky.DevPanel).start(SkyController)
end

return SkyController
