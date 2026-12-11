--!strict
-- Ciclo de día y noche. Valores de cada momento del día tomados del sistema
-- "Realistic Dynamic Lighting" (v1.1, código abierto) de Maiq_S:
-- https://devforum.roblox.com/t/v11-realistic-dynamic-lighting-open-sourced/2837777
-- Cambios nuestros: se mezcla poco a poco entre momentos (en vez de saltar),
-- la noche funciona (en el original nunca se activaba), y sin Blur ni DepthOfField
-- (desenfocan la pantalla, sobre todo en el móvil).
-- 2026-12-11: día y horas doradas retocados con GTA 6 como referencia visual: menos bloom
-- (el coche blanco y las líneas se "quemaban"), luz de relleno en las sombras, neblina
-- cálida en el horizonte y un poco menos de saturación. Decay claro: con uno oscuro salía
-- una franja gris en el horizonte.

local C = Color3.fromRGB

local Sunrise = {
	Lighting = {
		Ambient = C(89, 65, 140),
		Brightness = 12,
		ColorShift_Top = C(223, 149, 0),
		OutdoorAmbient = C(144, 101, 148),
		EnvironmentDiffuseScale = 1,
		ExposureCompensation = 0.2,
	},
	Bloom = { Intensity = 0.15, Size = 56, Threshold = 1.8 },
	ColorCorrection = { Brightness = 0.04, Contrast = 0.05, Saturation = -0.05, TintColor = C(255, 241, 216) },
	SunRays = { Intensity = 0.15, Spread = 0.449 },
	Atmosphere = {
		Density = 0.35,
		Offset = 0,
		Color = C(214, 196, 176),
		Decay = C(196, 164, 132),
		Glare = 0.6,
		Haze = 2.2,
	},
	Clouds = { Cover = 0.603, Density = 0.974, Color = C(135, 111, 94) },
}

local MorningGoldenHour = {
	Lighting = {
		Ambient = C(84, 74, 99),
		Brightness = 5,
		ColorShift_Top = C(223, 158, 211),
		OutdoorAmbient = C(123, 125, 158),
		EnvironmentDiffuseScale = 1,
		ExposureCompensation = 0.45,
	},
	Bloom = { Intensity = 0.15, Size = 20, Threshold = 1.8 },
	ColorCorrection = { Brightness = 0.03, Contrast = 0.05, Saturation = -0.05, TintColor = C(255, 241, 208) },
	SunRays = { Intensity = 0.07, Spread = 0.449 },
	Atmosphere = {
		Density = 0.32,
		Offset = 0,
		Color = C(214, 196, 176),
		Decay = C(196, 164, 132),
		Glare = 0.6,
		Haze = 2.2,
	},
	Clouds = { Cover = 0.603, Density = 0.974, Color = C(208, 206, 208) },
}

local Day = {
	Lighting = {
		Ambient = C(80, 78, 72),
		Brightness = 3.2,
		ColorShift_Top = C(255, 232, 196),
		OutdoorAmbient = C(96, 94, 90),
		EnvironmentDiffuseScale = 1,
		ExposureCompensation = 0,
	},
	Bloom = { Intensity = 0.12, Size = 30, Threshold = 2 },
	ColorCorrection = { Brightness = 0.03, Contrast = 0.1, Saturation = -0.1, TintColor = C(255, 247, 234) },
	SunRays = { Intensity = 0.07, Spread = 0.449 },
	Atmosphere = {
		Density = 0.28,
		Offset = 0,
		Color = C(214, 210, 200),
		Decay = C(180, 174, 162),
		Glare = 0.3,
		Haze = 1.2,
	},
	Clouds = { Cover = 0.603, Density = 0.974, Color = C(255, 255, 255) },
}

local AfternoonGoldenHour = {
	Lighting = {
		Ambient = C(113, 96, 0),
		Brightness = 4,
		ColorShift_Top = C(223, 175, 0),
		OutdoorAmbient = C(176, 147, 0),
		EnvironmentDiffuseScale = 1,
		ExposureCompensation = 0.2,
	},
	Bloom = { Intensity = 0.15, Size = 20, Threshold = 1.8 },
	ColorCorrection = { Brightness = 0.03, Contrast = 0.05, Saturation = -0.05, TintColor = C(255, 237, 201) },
	SunRays = { Intensity = 0.07, Spread = 0.449 },
	Atmosphere = {
		Density = 0.32,
		Offset = 0,
		Color = C(214, 196, 176),
		Decay = C(196, 164, 132),
		Glare = 0.6,
		Haze = 2.2,
	},
	Clouds = { Cover = 0.603, Density = 0.974, Color = C(255, 255, 255) },
}

local Sunset = {
	Lighting = {
		Ambient = C(113, 98, 0),
		Brightness = 12,
		ColorShift_Top = C(223, 123, 0),
		OutdoorAmbient = C(148, 123, 0),
		EnvironmentDiffuseScale = 1,
		ExposureCompensation = 0.2,
	},
	Bloom = { Intensity = 0.15, Size = 56, Threshold = 1.8 },
	ColorCorrection = { Brightness = 0.04, Contrast = 0.05, Saturation = -0.05, TintColor = C(255, 234, 196) },
	SunRays = { Intensity = 0.15, Spread = 0.449 },
	Atmosphere = {
		Density = 0.349,
		Offset = 0,
		Color = C(214, 196, 176),
		Decay = C(196, 164, 132),
		Glare = 0.6,
		Haze = 2.2,
	},
	Clouds = { Cover = 0.603, Density = 0.974, Color = C(200, 165, 140) },
}

local Twilight = {
	Lighting = {
		Ambient = C(0, 35, 50),
		Brightness = 1,
		ColorShift_Top = C(0, 0, 0),
		OutdoorAmbient = C(42, 89, 144),
		EnvironmentDiffuseScale = 1,
		ExposureCompensation = 1.25,
	},
	Bloom = { Intensity = 0.3, Size = 56, Threshold = 1 },
	ColorCorrection = { Brightness = 0.4, Contrast = 0.5, Saturation = 0, TintColor = C(88, 128, 214) },
	SunRays = { Intensity = 0.15, Spread = 0.449 },
	Atmosphere = {
		Density = 0.4,
		Offset = 0,
		Color = C(199, 199, 199),
		Decay = C(106, 112, 125),
		Glare = 0,
		Haze = 0,
	},
	Clouds = { Cover = 0.603, Density = 0.974, Color = C(41, 41, 41) },
}

local Night = {
	Lighting = {
		Ambient = C(0, 0, 0),
		Brightness = 1,
		ColorShift_Top = C(129, 158, 255),
		OutdoorAmbient = C(68, 67, 97),
		EnvironmentDiffuseScale = 0.65,
		ExposureCompensation = 0.8,
	},
	Bloom = { Intensity = 0.05, Size = 56, Threshold = 1 },
	ColorCorrection = { Brightness = 0.05, Contrast = 0.15, Saturation = 0, TintColor = C(255, 255, 255) },
	SunRays = { Intensity = 0.15, Spread = 0.449 },
	Atmosphere = {
		Density = 0.6,
		Offset = 0,
		Color = C(199, 199, 199),
		Decay = C(106, 112, 125),
		Glare = 0,
		Haze = 0,
	},
	Clouds = { Cover = 0.603, Density = 0.974, Color = C(40, 40, 40) },
}

return {
	-- minutos reales que dura un día completo del juego (24 h)
	DayLengthMinutes = 24,
	-- hora a la que arranca el servidor
	StartClockTime = 9,
	-- momentos del día, ordenados por hora; entre dos se mezcla suavemente
	Keyframes = {
		{ hour = 4.5, preset = Night },
		{ hour = 6.5, preset = Sunrise },
		{ hour = 7.75, preset = MorningGoldenHour },
		{ hour = 9.5, preset = Day },
		{ hour = 16.25, preset = Day },
		{ hour = 17.5, preset = AfternoonGoldenHour },
		{ hour = 18.75, preset = Sunset },
		{ hour = 20.25, preset = Twilight },
		{ hour = 22, preset = Night },
	},
}
