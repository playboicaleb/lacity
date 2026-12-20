--!strict
-- SkyConfig: todo lo que se puede ajustar del cielo, la luz, el clima y la calidad.
-- Los colores del sol, de la atmósfera y de las nubes NO están aquí: salen de un modelo físico
-- de dispersión (Scattering.luau) según la altura real del sol. Aquí van la exposición, la luz
-- ambiente y los efectos, que son decisiones de "cámara" y se ajustan a ojo.

local C = Color3.fromRGB

export type Keyframe = {
	hour: number,
	name: string,
	Brightness: number, -- fuerza de la luz directa (sol o luna)
	Exposure: number, -- ExposureCompensation (en pasos: +1 = doble de luz)
	Ambient: Color3, -- luz de relleno en interiores
	OutdoorAmbient: Color3, -- luz de relleno del cielo en exteriores
	EnvDiffuse: number, -- EnvironmentDiffuseScale
	EnvSpecular: number, -- EnvironmentSpecularScale (reflejos del cielo en metal, pintura, agua)
	Bloom: number, -- intensidad del resplandor
	BloomSize: number,
	BloomThreshold: number,
	Contrast: number,
	Saturation: number,
	SunRays: number,
	Density: number, -- Atmosphere.Density (aire entre la cámara y lo lejano)
	Offset: number, -- Atmosphere.Offset
	Haze: number, -- Atmosphere.Haze (bruma del horizonte; se suma la del clima)
	Glare: number, -- Atmosphere.Glare (halo del sol, dispersión Mie)
}

-- Momentos del día. Entre dos momentos se mezcla con una curva suave (sin saltos).
-- Las horas se pueden mover o añadir momentos nuevos: solo deben ir ordenadas.
local Keyframes: { Keyframe } = {
	{
		hour = 0,
		name = "Medianoche",
		Brightness = 0.45,
		Exposure = 0.3,
		Ambient = C(14, 16, 24),
		OutdoorAmbient = C(52, 60, 84),
		EnvDiffuse = 0.35,
		EnvSpecular = 0.45,
		Bloom = 0.22,
		BloomSize = 40,
		BloomThreshold = 1.2,
		Contrast = 0.08,
		Saturation = -0.32,
		SunRays = 0,
		Density = 0.38,
		Offset = 0.1,
		Haze = 0.5,
		Glare = 0,
	},
	{
		hour = 4,
		name = "Madrugada",
		Brightness = 0.4,
		Exposure = 0.28,
		Ambient = C(13, 15, 22),
		OutdoorAmbient = C(48, 55, 78),
		EnvDiffuse = 0.35,
		EnvSpecular = 0.45,
		Bloom = 0.22,
		BloomSize = 40,
		BloomThreshold = 1.2,
		Contrast = 0.08,
		Saturation = -0.32,
		SunRays = 0,
		Density = 0.4,
		Offset = 0.1,
		Haze = 0.6,
		Glare = 0,
	},
	{
		hour = 5,
		name = "Crepúsculo matutino",
		Brightness = 0.6,
		Exposure = 0.25,
		Ambient = C(22, 22, 30),
		OutdoorAmbient = C(60, 64, 86),
		EnvDiffuse = 0.55,
		EnvSpecular = 0.6,
		Bloom = 0.18,
		BloomSize = 40,
		BloomThreshold = 1.4,
		Contrast = 0.07,
		Saturation = -0.2,
		SunRays = 0,
		Density = 0.37,
		Offset = 0.1,
		Haze = 1.1,
		Glare = 0.25,
	},
	{
		hour = 6,
		name = "Amanecer",
		Brightness = 2.2,
		Exposure = 0.2,
		Ambient = C(52, 46, 50),
		OutdoorAmbient = C(118, 104, 110),
		EnvDiffuse = 0.9,
		EnvSpecular = 0.85,
		Bloom = 0.15,
		BloomSize = 48,
		BloomThreshold = 1.8,
		Contrast = 0.06,
		Saturation = -0.05,
		SunRays = 0.12,
		Density = 0.34,
		Offset = 0.05,
		Haze = 2,
		Glare = 0.9,
	},
	{
		hour = 8,
		name = "Mañana",
		Brightness = 2.8,
		Exposure = 0.05,
		Ambient = C(70, 68, 66),
		OutdoorAmbient = C(110, 108, 112),
		EnvDiffuse = 1,
		EnvSpecular = 1,
		Bloom = 0.13,
		BloomSize = 32,
		BloomThreshold = 2,
		Contrast = 0.08,
		Saturation = -0.06,
		SunRays = 0.08,
		Density = 0.3,
		Offset = 0,
		Haze = 1.5,
		Glare = 0.5,
	},
	{
		hour = 12,
		name = "Mediodía",
		Brightness = 3.2,
		Exposure = 0,
		Ambient = C(80, 78, 74),
		OutdoorAmbient = C(100, 100, 102),
		EnvDiffuse = 1,
		EnvSpecular = 1,
		Bloom = 0.12,
		BloomSize = 30,
		BloomThreshold = 2,
		Contrast = 0.1,
		Saturation = -0.08,
		SunRays = 0.05,
		Density = 0.27,
		Offset = 0,
		Haze = 1.1,
		Glare = 0.3,
	},
	{
		hour = 15,
		name = "Tarde",
		Brightness = 3.1,
		Exposure = 0,
		Ambient = C(80, 76, 70),
		OutdoorAmbient = C(104, 100, 96),
		EnvDiffuse = 1,
		EnvSpecular = 1,
		Bloom = 0.12,
		BloomSize = 30,
		BloomThreshold = 2,
		Contrast = 0.1,
		Saturation = -0.07,
		SunRays = 0.06,
		Density = 0.28,
		Offset = 0,
		Haze = 1.3,
		Glare = 0.4,
	},
	{
		hour = 17,
		name = "Hora dorada",
		Brightness = 2.7,
		Exposure = 0.12,
		Ambient = C(78, 66, 54),
		OutdoorAmbient = C(122, 104, 88),
		EnvDiffuse = 1,
		EnvSpecular = 1,
		Bloom = 0.15,
		BloomSize = 40,
		BloomThreshold = 1.8,
		Contrast = 0.07,
		Saturation = -0.04,
		SunRays = 0.1,
		Density = 0.31,
		Offset = 0.02,
		Haze = 2,
		Glare = 0.8,
	},
	{
		hour = 18,
		name = "Atardecer",
		Brightness = 2,
		Exposure = 0.25,
		Ambient = C(56, 46, 48),
		OutdoorAmbient = C(118, 94, 92),
		EnvDiffuse = 0.9,
		EnvSpecular = 0.9,
		Bloom = 0.16,
		BloomSize = 48,
		BloomThreshold = 1.7,
		Contrast = 0.06,
		Saturation = -0.04,
		SunRays = 0.14,
		Density = 0.33,
		Offset = 0.05,
		Haze = 2.4,
		Glare = 1,
	},
	{
		hour = 19,
		name = "Hora azul",
		Brightness = 0.7,
		Exposure = 0.3,
		Ambient = C(24, 26, 38),
		OutdoorAmbient = C(62, 70, 100),
		EnvDiffuse = 0.6,
		EnvSpecular = 0.65,
		Bloom = 0.2,
		BloomSize = 40,
		BloomThreshold = 1.4,
		Contrast = 0.07,
		Saturation = -0.15,
		SunRays = 0,
		Density = 0.36,
		Offset = 0.08,
		Haze = 1,
		Glare = 0.15,
	},
	{
		hour = 21,
		name = "Noche",
		Brightness = 0.5,
		Exposure = 0.32,
		Ambient = C(11, 13, 20),
		OutdoorAmbient = C(56, 63, 88),
		EnvDiffuse = 0.4,
		EnvSpecular = 0.5,
		Bloom = 0.22,
		BloomSize = 40,
		BloomThreshold = 1.2,
		Contrast = 0.08,
		Saturation = -0.3,
		SunRays = 0,
		Density = 0.38,
		Offset = 0.1,
		Haze = 0.6,
		Glare = 0,
	},
}

export type Weather = {
	label: string,
	cover: number, -- Clouds.Cover
	cloudDensity: number, -- Clouds.Density
	cloudShade: number, -- 1 = nubes blancas, menos = nubes cargadas (grises)
	humidity: number, -- 0-1: aerosoles y vapor (dispersión Mie: halo, horizonte blanquecino)
	fog: number, -- suma a Atmosphere.Density (niebla de verdad)
	sun: number, -- parte de la luz directa que atraviesa las nubes
	ambient: number, -- multiplica la luz de relleno
	softness: number, -- ShadowSoftness (sombras más difusas con cielo cubierto)
	saturation: number, -- suma
	contrast: number, -- suma
	exposure: number, -- suma
	specular: number, -- multiplica los reflejos (suelo mojado)
	rain: number, -- 0-1
	lightning: number, -- 0-1
	wind: number, -- studs/s de GlobalWind (mueve nubes, partículas y césped)
	weight: number, -- probabilidad en el clima automático
}

-- Climas. Se pueden añadir más: el sistema los mezcla número a número.
local Weathers: { [string]: Weather } = {
	Clear = {
		label = "Despejado",
		cover = 0.32,
		cloudDensity = 0.65,
		cloudShade = 1,
		humidity = 0.25,
		fog = 0,
		sun = 1,
		ambient = 1,
		softness = 0.08,
		saturation = 0,
		contrast = 0,
		exposure = 0,
		specular = 1,
		rain = 0,
		lightning = 0,
		wind = 5,
		weight = 40,
	},
	PartlyCloudy = {
		label = "Parcialmente nublado",
		cover = 0.6,
		cloudDensity = 0.75,
		cloudShade = 0.95,
		humidity = 0.35,
		fog = 0,
		sun = 0.95,
		ambient = 1,
		softness = 0.1,
		saturation = 0,
		contrast = 0,
		exposure = 0,
		specular = 1,
		rain = 0,
		lightning = 0,
		wind = 7,
		weight = 30,
	},
	Cloudy = {
		label = "Nublado",
		cover = 0.86,
		cloudDensity = 0.85,
		cloudShade = 0.72,
		humidity = 0.6,
		fog = 0.04,
		sun = 0.45,
		ambient = 1.08,
		softness = 0.45,
		saturation = -0.08,
		contrast = -0.03,
		exposure = 0.1,
		specular = 1,
		rain = 0,
		lightning = 0,
		wind = 9,
		weight = 12,
	},
	Fog = {
		label = "Neblina",
		cover = 0.5,
		cloudDensity = 0.6,
		cloudShade = 0.9,
		humidity = 1,
		fog = 0.3,
		sun = 0.6,
		ambient = 1.08,
		softness = 0.4,
		saturation = -0.1,
		contrast = -0.04,
		exposure = 0.05,
		specular = 1.1,
		rain = 0,
		lightning = 0,
		wind = 2,
		weight = 8,
	},
	Rain = {
		label = "Lluvia",
		cover = 0.95,
		cloudDensity = 0.95,
		cloudShade = 0.52,
		humidity = 0.9,
		fog = 0.1,
		sun = 0.25,
		ambient = 0.92,
		softness = 0.6,
		saturation = -0.15,
		contrast = -0.04,
		exposure = 0.1,
		specular = 1.35,
		rain = 1,
		lightning = 0,
		wind = 14,
		weight = 7,
	},
	Storm = {
		label = "Tormenta",
		cover = 1,
		cloudDensity = 1,
		cloudShade = 0.36,
		humidity = 1,
		fog = 0.14,
		sun = 0.12,
		ambient = 0.78,
		softness = 0.75,
		saturation = -0.2,
		contrast = 0,
		exposure = 0.12,
		specular = 1.4,
		rain = 1,
		lightning = 1,
		wind = 28,
		weight = 3,
	},
}

export type Quality = {
	label: string,
	bloom: boolean,
	sunRays: boolean,
	clouds: boolean,
	cloudDensity: number, -- multiplica la densidad de las nubes
	stars: number,
	ao: number, -- AmbientOcclusionIntensity
	rainRate: number, -- gotas por segundo con lluvia fuerte
	clockHz: number, -- veces por segundo que se mueve el sol (sombras)
	updateHz: number, -- veces por segundo que se recalcula la luz
}

local Qualities: { [string]: Quality } = {
	Low = {
		label = "Bajo",
		bloom = false,
		sunRays = false,
		clouds = true,
		cloudDensity = 0.75,
		stars = 1200,
		ao = 0,
		rainRate = 150,
		clockHz = 2,
		updateHz = 4,
	},
	Medium = {
		label = "Medio",
		bloom = true,
		sunRays = false,
		clouds = true,
		cloudDensity = 0.9,
		stars = 2500,
		ao = 0.6,
		rainRate = 350,
		clockHz = 10,
		updateHz = 8,
	},
	High = {
		label = "Alto",
		bloom = true,
		sunRays = true,
		clouds = true,
		cloudDensity = 1,
		stars = 3500,
		ao = 1,
		rainRate = 600,
		clockHz = 30,
		updateHz = 12,
	},
	Ultra = {
		label = "Ultra",
		bloom = true,
		sunRays = true,
		clouds = true,
		cloudDensity = 1,
		stars = 5000,
		ao = 1,
		rainRate = 1000,
		clockHz = 60,
		updateHz = 20,
	},
}

return {
	-- minutos reales que dura un día completo del juego (24 h)
	DayLengthMinutes = 24,
	-- hora a la que arranca el servidor
	StartClockTime = 9,
	-- latitud de Los Ángeles: el motor calcula con ella la altura del sol
	Latitude = 34,

	Keyframes = Keyframes,
	Weathers = Weathers,
	WeatherOrder = { "Clear", "PartlyCloudy", "Cloudy", "Fog", "Rain", "Storm" },
	StartWeather = "Clear",
	AutoWeather = true,
	-- minutos reales entre cambios de clima automáticos (al azar entre los dos)
	WeatherMinutes = { 8, 18 },
	-- segundos que tarda en cambiar el clima (transición suave)
	WeatherTransition = 120,

	Qualities = Qualities,
	QualityOrder = { "Low", "Medium", "High", "Ultra" },

	-- Sol y luna. El sol es un disco liso (textura del "Dynamic Lighting" v1.1 de Maiq_S, que
	-- Caleb tiene en su inventario): el halo lo pone la atmósfera (Glare), que sí cambia con la hora
	-- y la humedad. Tamaño real en el cielo: ~0.53°; se deja algo mayor para que se vea en el móvil.
	SunTexture = "rbxassetid://6196665106",
	SunAngularSize = 1.2,
	-- luna: la de Roblox (luna llena con relieve). Tamaño real ~0.52°.
	MoonTexture = "",
	MoonAngularSize = 1.6,

	-- Recursos que hay que conseguir en la tienda (vacío = desactivado):
	Assets = {
		-- textura de gotas de lluvia. Vacía = la lluvia solo cambia el cielo y el clima automático
		-- no elige lluvia ni tormenta.
		-- (pendiente: una partícula de lluvia de la tienda; la del Gallardo es spray, no sirve)
		RainTexture = "",
		-- fondo del cielo hecho con tools/sky/make_skybox.py (HDRI de Poly Haven, CC0): imágenes
		-- "rbxassetid://..." de la cara lateral (las 4 son iguales), la de arriba y la de abajo.
		-- Vacío = se queda el fondo del cielo que haya.
		SkyboxSide = "rbxassetid://134677198576638",
		SkyboxUp = "rbxassetid://82807551422548",
		SkyboxDown = "rbxassetid://87136571995345",
	},

	-- Rotación lenta del fondo del cielo en grados por minuto real (deriva de nubes altas
	-- pintadas en el skybox). 0 = quieto.
	SkyboxDrift = 0,

	-- Panel de pruebas: el dueño del juego siempre puede abrirlo (y cualquiera en Studio).
	-- Para dar acceso a alguien más, añade su UserId de Roblox aquí.
	Developers = {} :: { number },
	-- Juego de un grupo: es admin (atributo SkyDev) todo el que tenga en el grupo el mismo rango
	-- que esta cuenta, o uno mayor (Caleb, 2026-12-20: "todos los que tienen el mismo rol que yo").
	DeveloperRankOf = "corocotiki19",
}
