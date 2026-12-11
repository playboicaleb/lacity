-- Prueba (código de la rama): sistema de cielo, luz, atmósfera y clima (2: sol liso, lluvia).
local _ = 2
local ids = { __IDS__ }
local Lighting = game:GetService("Lighting")
local RS = game:GetService("ReplicatedStorage")
local SSS = game.ServerScriptService.Server.Services

-- 1) descargas nuevas de Caleb: qué traen
for i, id in ids do
	if i > 15 then
		break
	end
	local ok, m = pcall(game:GetService("InsertService").LoadAsset, game:GetService("InsertService"), id)
	if not ok then
		print("DESCARGA", id, "no carga:", m)
		continue
	end
	local count = {}
	for _, d in m:GetDescendants() do
		count[d.ClassName] = (count[d.ClassName] or 0) + 1
		if d:IsA("Sky") then
			print("DESCARGA", id, "SKY", d.SkyboxBk, d.SkyboxDn, d.SkyboxFt, d.SkyboxLf, d.SkyboxRt, d.SkyboxUp, "sol", d.SunTextureId, d.SunAngularSize, "luna", d.MoonTextureId, "estrellas", d.StarCount)
		elseif d:IsA("ParticleEmitter") then
			print("DESCARGA", id, "PARTICULA", d:GetFullName(), d.Texture, d.Rate)
		elseif d:IsA("Decal") or d:IsA("Texture") then
			print("DESCARGA", id, "DECAL", d.Name, d.Texture)
		end
	end
	local parts = {}
	for k, v in count do
		table.insert(parts, k .. "=" .. v)
	end
	print("DESCARGA", id, m:GetChildren()[1] and m:GetChildren()[1].Name, table.concat(parts, " "))
end

-- 2) cielo de la tienda que usa el juego ahora (Realistic Sky)
local Lib = require(SSS.LibraryService)
Lib.load()
for _, s in Lighting:GetChildren() do
	if s:IsA("Sky") then
		print("SKY_ACTUAL", s.Name, s.SkyboxBk, s.SkyboxDn, s.SkyboxFt, s.SkyboxLf, s.SkyboxRt, s.SkyboxUp, "sol", s.SunTextureId, s.SunAngularSize, "luna", s.MoonTextureId, s.MoonAngularSize, "estrellas", s.StarCount)
	end
	print("LIGHTING_HIJO", s.ClassName, s.Name)
end

-- 3) arranca el servicio del cielo y comprueba la hora sincronizada
local SkyService = require(SSS.SkyService)
SkyService.start()
local state = RS:WaitForChild("SkyState")
local SkyClock = require(RS.Shared.Sky.SkyClock)
local SkyModel = require(RS.Shared.Sky.SkyModel)
local Config = require(RS.Shared.Sky.SkyConfig)
print("ESTILO", Lighting.LightingStyle, "PRIORIDAD_CALIDAD", Lighting.PrioritizeLightingQuality, "LATITUD", Lighting.GeographicLatitude)
local c0 = SkyClock.clock(state, workspace:GetServerTimeNow())
task.wait(3)
local c1 = SkyClock.clock(state, workspace:GetServerTimeNow())
print(("RELOJ %.4f -> %.4f en 3 s (esperado +%.4f) ClockTime=%.3f"):format(c0, c1, 3 * 24 / (Config.DayLengthMinutes * 60), Lighting.ClockTime))

-- 4) altura real del sol y la luna en Roblox, y aplicar el modelo a objetos reales a cada hora y clima
local errors = {}
local function apply(out)
	local map = {
		Lighting = Lighting,
		Atmosphere = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere", Lighting),
		Clouds = workspace.Terrain:FindFirstChildOfClass("Clouds"),
		Bloom = Lighting:FindFirstChildOfClass("BloomEffect") or Instance.new("BloomEffect", Lighting),
		ColorCorrection = Lighting:FindFirstChildOfClass("ColorCorrectionEffect") or Instance.new("ColorCorrectionEffect", Lighting),
		SunRays = Lighting:FindFirstChildOfClass("SunRaysEffect") or Instance.new("SunRaysEffect", Lighting),
		Sky = Lighting:FindFirstChildOfClass("Sky"),
	}
	for group, props in out do
		if typeof(props) == "table" then
			for k, v in props do
				local ok, err = pcall(function()
					map[group][k] = v
				end)
				if not ok then
					errors[group .. "." .. k] = tostring(err)
				end
			end
		end
	end
end
local function c3(c)
	return ("%d,%d,%d"):format(c.R * 255 + 0.5, c.G * 255 + 0.5, c.B * 255 + 0.5)
end
for _, h in { 0, 4, 5, 5.5, 6, 6.5, 7, 8, 12, 15, 17, 17.5, 18, 18.5, 19, 21 } do
	Lighting.ClockTime = h
	local sd = Lighting:GetSunDirection()
	local md = Lighting:GetMoonDirection()
	local e = math.deg(math.asin(sd.Y))
	local out = SkyModel.compute({
		clock = h,
		elevation = e,
		weather = SkyModel.blendWeather("Clear", "Clear", 1),
		quality = Config.Qualities.High,
		time = 0,
	})
	apply(out)
	print(("HORA %5.2f sol %6.1f° luna %6.1f° %-20s brillo %.2f exp %.2f sol %s atm %s/%s nubes %s"):format(
		h, e, math.deg(math.asin(md.Y)), out.Name, out.Lighting.Brightness, out.Lighting.ExposureCompensation,
		c3(out.Lighting.ColorShift_Top), c3(out.Atmosphere.Color), c3(out.Atmosphere.Decay), c3(out.Clouds.Color)
	))
end
for _, w in Config.WeatherOrder do
	local out = SkyModel.compute({
		clock = 12, elevation = 50, weather = SkyModel.blendWeather(w, w, 1), quality = Config.Qualities.Low, time = 0,
	})
	apply(out)
end
local n = 0
for k, v in errors do
	print("ERROR_PROPIEDAD", k, v)
	n += 1
end
print("PROPIEDADES_CON_ERROR", n)

-- 5) cambio de clima y que los módulos del cliente compilen
SkyService.setWeather("Storm", 2)
print("CLIMA", SkyClock.weather(state, workspace:GetServerTimeNow()))
local client = game.StarterPlayer.StarterPlayerScripts.Client
for _, m in { client.Controllers.SkyController, client.Sky.WeatherFX, client.Sky.DevPanel } do
	local ok, err = pcall(require, m)
	print("CLIENTE_REQUIRE", m.Name, ok, ok and "" or tostring(err))
end
print("FIN")
