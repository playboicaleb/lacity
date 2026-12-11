--!strict
-- SkyModel: dado la hora, la altura del sol, el clima y la calidad, calcula el valor de cada
-- propiedad de Lighting, Atmosphere, Clouds, Sky y efectos. No toca nada del juego: es una función
-- pura (se puede probar en el servidor o fuera de Roblox). Quien aplica es SkyController.
-- Todo es continuo en el tiempo: no hay saltos entre momentos del día ni entre climas.

local Config = require(script.Parent.SkyConfig)
local Scattering = require(script.Parent.Scattering)

local SkyModel = {}

local smoothstep = Scattering.smoothstep
local WHITE = { 1, 1, 1 }

local function lerp(a: any, b: any, t: number): any
	if typeof(a) == "number" then
		return a + (b - a) * t
	elseif typeof(a) == "Color3" then
		return (a :: Color3):Lerp(b, t)
	end
	return if t < 0.5 then a else b
end
SkyModel.lerp = lerp

-- mezcla de dos momentos del día según la hora (da la vuelta a medianoche)
function SkyModel.keyframeAt(clock: number): { [string]: any }
	local keys = Config.Keyframes
	local n = #keys
	local a, b = keys[n], keys[1]
	for i = 1, n do
		if clock < keys[i].hour then
			a, b = keys[(i - 2) % n + 1], keys[i]
			break
		end
		a, b = keys[i], keys[i % n + 1]
	end
	local span = (b.hour - a.hour) % 24
	local t = if span > 0 then ((clock - a.hour) % 24) / span else 0
	t = t * t * (3 - 2 * t)
	local out = {}
	for k, va in a :: any do
		out[k] = lerp(va, (b :: any)[k], t)
	end
	return out
end

function SkyModel.blendWeather(from: string, to: string, t: number): { [string]: number }
	local a = Config.Weathers[from] or Config.Weathers.Clear
	local b = Config.Weathers[to] or a
	t = t * t * (3 - 2 * t)
	local out = {}
	for k, va in a :: any do
		if typeof(va) == "number" then
			out[k] = va + ((b :: any)[k] - va) * t
		end
	end
	return out
end

local function gray(c: Color3): Color3
	local l = 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
	return Color3.new(l, l, l)
end

local function scaleColor(c: Color3, s: number): Color3
	return Color3.new(math.clamp(c.R * s, 0, 1), math.clamp(c.G * s, 0, 1), math.clamp(c.B * s, 0, 1))
end

export type Inputs = {
	clock: number,
	elevation: number, -- grados del sol sobre el horizonte (negativo de noche)
	weather: { [string]: number },
	quality: any,
	overrides: { [string]: number }?,
	time: number, -- segundos (para la deriva lenta de nubes y viento)
}

function SkyModel.compute(input: Inputs)
	local k = SkyModel.keyframeAt(input.clock)
	local w = input.weather
	local q = input.quality
	local ovr = input.overrides or {}
	local e = input.elevation

	local humidity = math.clamp(ovr.Humidity or w.humidity, 0, 1)
	local sc = Scattering.compute(e, humidity)
	local day = sc.day
	local sunUp = smoothstep(-2, 6, e) -- disco del sol por encima del horizonte
	local overcast = 1 - w.sun

	-- luz directa: sol de día, luna de noche (fría y plateada)
	local sunHue = Scattering.mix(sc.sunHue, WHITE, overcast * 0.6)
	local sunCol = Scattering.toColor(Scattering.mix(WHITE, sunHue, 0.85))
	local moonCol = Color3.fromRGB(184, 200, 235)
	local shift = moonCol:Lerp(sunCol, sunUp)

	-- luz de relleno: bajo nubes se vuelve gris y más pareja
	local outdoor = scaleColor(k.OutdoorAmbient, w.ambient)
	outdoor = outdoor:Lerp(gray(outdoor), overcast * 0.6)
	-- de noche con nubes, el cielo de la ciudad refleja el naranja de las farolas
	local cityGlow = (1 - day) * math.clamp(w.cover - 0.4, 0, 0.6) * 0.5
	outdoor = Color3.new(
		math.clamp(outdoor.R + 0.09 * cityGlow, 0, 1),
		math.clamp(outdoor.G + 0.06 * cityGlow, 0, 1),
		math.clamp(outdoor.B + 0.03 * cityGlow, 0, 1)
	)

	-- atmósfera: Color = lado del sol (Mie, cálido), Decay = lado contrario (Rayleigh, azul).
	-- Decay se mantiene claro: oscuro deja una franja gris en el horizonte.
	local near = Scattering.mix({ 0.96, 0.95, 0.93 }, sc.sunHue, 0.25 + 0.4 * sunUp)
	near = Scattering.mix(near, { 0.82, 0.82, 0.84 }, overcast * 0.7)
	local far = Scattering.mix({ 0.94, 0.95, 0.97 }, sc.skyHue, 0.3 * (1 - humidity * 0.7))
	-- cinturón de Venus: el lado contrario al sol se tiñe de rosa justo al ponerse
	local belt = smoothstep(-5, 1, e) * (1 - smoothstep(4, 12, e)) * 0.35
	far = Scattering.mix(far, Scattering.mix(sc.sunHue, { 0.85, 0.62, 0.78 }, 0.5), belt)
	far = Scattering.mix(far, { 0.84, 0.85, 0.87 }, overcast * 0.6)
	local nightAir = { 0.6, 0.64, 0.74 }
	near = Scattering.mix(nightAir, near, day)
	far = Scattering.mix(nightAir, far, day)

	-- nubes: iluminadas por el sol (doradas al atardecer), grises con lluvia, oscuras de noche
	local cloudLit = Scattering.mix(WHITE, sc.sunHue, 0.55 * sunUp * (1 - smoothstep(10, 35, e)))
	local cloudDay = Scattering.toColor(cloudLit, w.cloudShade)
	local cloudNight = Color3.fromRGB(42, 45, 54):Lerp(Color3.fromRGB(70, 58, 50), cityGlow * 2)
	local cloudCol = cloudNight:Lerp(cloudDay, day)
	-- las formaciones cambian poco a poco aunque el clima no cambie
	local t = input.time
	local drift = 0.035 * math.sin(t / 173) + 0.02 * math.sin(t / 61 + 1.7)
	local cover = math.clamp((ovr.CloudCover or w.cover) + drift, 0, 1)

	-- viento: brisa del mar (oeste) que gira despacio
	local ang = math.rad(250 + 25 * math.sin(t / 600))
	local wind = Vector3.new(math.cos(ang), 0, math.sin(ang)) * w.wind

	local tint = Scattering.toColor(Scattering.mix(WHITE, sc.sunHue, 0.06 * sunUp))
	tint = tint:Lerp(Color3.fromRGB(232, 240, 255), (1 - day) * 0.5)

	local sky: { [string]: any } = {
		StarCount = q.stars,
		SunAngularSize = Config.SunAngularSize,
		MoonAngularSize = Config.MoonAngularSize,
		CelestialBodiesShown = true,
	}
	if Config.SunTexture ~= "" then
		sky.SunTextureId = Config.SunTexture
	end
	if Config.MoonTexture ~= "" then
		sky.MoonTextureId = Config.MoonTexture
	end
	local a = Config.Assets
	if a.SkyboxSide ~= "" then
		sky.SkyboxBk, sky.SkyboxFt, sky.SkyboxLf, sky.SkyboxRt =
			a.SkyboxSide, a.SkyboxSide, a.SkyboxSide, a.SkyboxSide
		sky.SkyboxUp, sky.SkyboxDn = a.SkyboxUp, a.SkyboxDown
	end

	return {
		Lighting = {
			-- con el sol bajo el horizonte la luz directa es la luna: nunca más fuerte que 0.5
			Brightness = lerp(math.min(k.Brightness, 0.5), k.Brightness, sunUp) * (0.15 + 0.85 * w.sun),
			ColorShift_Top = shift,
			Ambient = scaleColor(k.Ambient, w.ambient),
			OutdoorAmbient = outdoor,
			EnvironmentDiffuseScale = k.EnvDiffuse,
			EnvironmentSpecularScale = math.clamp(k.EnvSpecular * w.specular, 0, 1),
			ExposureCompensation = ovr.Exposure or (k.Exposure + w.exposure),
			ShadowSoftness = w.softness,
			AmbientOcclusionIntensity = q.ao,
		},
		Atmosphere = {
			Density = math.clamp(ovr.Density or (k.Density + w.fog), 0, 1),
			Offset = math.clamp(k.Offset * (1 - w.fog * 3), 0, 1),
			Color = Scattering.toColor(near),
			Decay = Scattering.toColor(far),
			Haze = math.clamp(ovr.Haze or (k.Haze * (0.75 + 0.6 * humidity) + w.fog * 4), 0, 10),
			Glare = math.clamp(ovr.Glare or (k.Glare * w.sun * (0.7 + 0.6 * humidity)), 0, 10),
		},
		Clouds = {
			Enabled = q.clouds,
			Cover = cover,
			Density = math.clamp(w.cloudDensity * q.cloudDensity, 0, 1),
			Color = cloudCol,
		},
		Bloom = {
			Enabled = q.bloom,
			Intensity = k.Bloom,
			Size = k.BloomSize,
			Threshold = k.BloomThreshold,
		},
		ColorCorrection = {
			Brightness = 0,
			Contrast = k.Contrast + w.contrast,
			Saturation = k.Saturation + w.saturation,
			TintColor = tint,
		},
		SunRays = {
			Enabled = q.sunRays,
			Intensity = k.SunRays * w.sun,
			Spread = 0.6,
		},
		Sky = sky,
		Wind = wind,
		Rain = w.rain,
		Lightning = w.lightning,
		Day = day,
		Name = k.name,
	}
end

return SkyModel
