--!strict
-- Dispersión atmosférica simplificada (Rayleigh + Mie + ozono) para sacar colores físicos
-- según la altura del sol. Roblox no deja escribir shaders, pero sí elegir los colores que usa
-- su propia atmósfera (Atmosphere.Color = lado del sol, Atmosphere.Decay = lado contrario),
-- la luz del sol (ColorShift_Top) y las nubes. Este módulo calcula esos colores con física real:
--   * Rayleigh: espesor óptico del aire seco por longitud de onda (Bucholtz 1995): el azul se
--     dispersa ~5 veces más que el rojo -> cielo azul y sol rojo cuando está bajo.
--   * Mie (aerosoles, humedad): ley de Ångström, tau = beta * lambda^-1.3. Casi gris:
--     blanquea el horizonte y crea el halo alrededor del sol (Glare).
--   * Ozono (banda de Chappuis): absorbe naranja/verde; es lo que hace azul la "hora azul".
--   * Masa de aire: fórmula de Kasten-Young (1989), válida hasta el horizonte.
-- Canales: R = 680 nm, G = 550 nm, B = 440 nm.

local Scattering = {}

local LAMBDA = { 0.68, 0.55, 0.44 } -- micras
local OZONE = { 0.021, 0.033, 0.002 } -- espesor óptico cenital del ozono (~300 DU)

local function rayleighTau(l: number): number
	return 0.008569 * l ^ -4 * (1 + 0.0113 * l ^ -2 + 0.00013 * l ^ -4)
end

local TAU_R = { rayleighTau(LAMBDA[1]), rayleighTau(LAMBDA[2]), rayleighTau(LAMBDA[3]) }

-- masa de aire relativa (1 en el cénit, ~38 en el horizonte)
function Scattering.airMass(elevationDeg: number): number
	local h = math.max(elevationDeg, -1.5)
	return 1 / (math.sin(math.rad(h)) + 0.50572 * (h + 6.07995) ^ -1.6364)
end

-- la capa de ozono está a ~22 km: su masa de aire se satura antes (~12 en el horizonte)
local function ozoneMass(elevationDeg: number): number
	local s = math.sin(math.rad(math.max(elevationDeg, -6)))
	local r = 22 / 6371
	return (1 + r) / math.sqrt(math.max(s * s + 2 * r, 1e-4))
end

local function smoothstep(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end
Scattering.smoothstep = smoothstep

local function normalize(v: { number }): { number }
	local m = math.max(v[1], v[2], v[3], 1e-6)
	return { v[1] / m, v[2] / m, v[3] / m }
end

export type Result = {
	sunHue: { number }, -- color de la luz solar directa (normalizado, el canal mayor = 1)
	sunTransmittance: number, -- parte de la luz que llega al suelo (0-1)
	skyHue: { number }, -- color del cielo lejos del sol (Rayleigh puro, normalizado)
	day: number, -- 0 noche cerrada, 1 día (crepúsculo civil y náutico en medio)
}

-- humidity 0-1 -> turbidez (beta de Ångström 0.02 aire limpio ... 0.2 muy húmedo/contaminado)
function Scattering.compute(elevationDeg: number, humidity: number): Result
	local beta = 0.02 + 0.18 * math.clamp(humidity, 0, 1)
	local m = Scattering.airMass(elevationDeg)
	local mo = ozoneMass(elevationDeg)
	local T = {}
	local sky = {}
	-- la luz que ilumina el aire alto recorre menos atmósfera que la que llega al suelo
	local ms = math.min(m, 12) * 0.25
	for i = 1, 3 do
		local tauM = beta * LAMBDA[i] ^ -1.3
		T[i] = math.exp(-m * (TAU_R[i] + tauM) - mo * OZONE[i])
		sky[i] = TAU_R[i] * math.exp(-ms * (TAU_R[i] + tauM) - mo * OZONE[i] * 2.5)
	end
	local trans = math.max(T[1], T[2], T[3])
	local hue = normalize(T)
	-- adaptación cromática del ojo/cámara: percibimos el sol menos rojo de lo que mide la física
	for i = 1, 3 do
		hue[i] = hue[i] ^ 0.5
	end
	return {
		sunHue = hue,
		sunTransmittance = trans,
		skyHue = normalize(sky),
		-- el día termina a -6° (crepúsculo civil) y la noche cerrada empieza a -12° (náutico)
		day = smoothstep(-12, 4, elevationDeg),
	}
end

function Scattering.toColor(v: { number }, scale: number?): Color3
	local s = scale or 1
	return Color3.new(math.clamp(v[1] * s, 0, 1), math.clamp(v[2] * s, 0, 1), math.clamp(v[3] * s, 0, 1))
end

function Scattering.mix(a: { number }, b: { number }, t: number): { number }
	return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

return Scattering
