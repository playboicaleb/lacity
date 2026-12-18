--!strict
-- El Guest. Coordenadas X/Z en studs, tiempo en segundos de GetServerTimeNow().
-- Espectro JONSWAP discretizado. La dispersión de mar abierto usa gravedad terrestre
-- en la escala de Core, independiente de la gravedad de los personajes de Roblox.
local Ocean = {}
local tau = 2 * math.pi
local gravity = 9.81 * 2.9
local peak = 1 / 5.6
local significantHeight = 3.6
local chop = 0.72

-- Frecuencias irregulares para evitar un periodo corto. El oleaje principal
-- avanza desde el Pacífico hacia la playa de Westside, con mar cruzada secundaria.
local bands = {
	{ 0.72, -0.88, 2.13 },
	{ 0.89, -0.43, 4.25 },
	{ 0.98, -0.74, 0.19 },
	{ 1.06, -0.55, 5.75 },
	{ 1.21, -1.02, 3.06 },
	{ 1.47, -0.24, 1.17 },
	{ 1.83, -1.38, 5.12 },
	{ 2.37, 0.26, 2.49 },
}
local waves = {}
local variance = 0
for i, band in bands do
	local r = band[1]
	local omega = tau * peak * r
	local sigma = if r <= 1 then 0.07 else 0.09
	local enhancement = math.exp(-0.5 * ((r - 1) / sigma) ^ 2)
	local density = r ^ -5 * math.exp(-1.25 * r ^ -4) * 3.3 ^ enhancement
	local low = if i == 1 then 0.6 else (bands[i - 1][1] + r) / 2
	local high = if i == #bands then 2.65 else (bands[i + 1][1] + r) / 2
	local energy = density * (high - low)
	variance += energy
	table.insert(waves, {
		dx = math.cos(band[2]),
		dz = math.sin(band[2]),
		phase = band[3],
		k = omega ^ 2 / gravity,
		omega = omega,
		amplitude = math.sqrt(2 * energy),
	})
end
-- Hs = 4 sqrt(m0).
for _, wave in waves do
	wave.amplitude *= significantHeight / (4 * math.sqrt(variance))
end

-- Desplazamiento Gerstner desde las coordenadas de reposo de un vértice.
function Ocean.displace(x: number, z: number, t: number, strength: number): (number, number, number)
	local dx, y, dz = 0, 0, 0
	for _, w in waves do
		local a = w.k * (x * w.dx + z * w.dz) - w.omega * t + w.phase
		local side = chop * w.amplitude * math.cos(a)
		dx += w.dx * side
		dz += w.dz * side
		y += w.amplitude * math.sin(a)
	end
	return dx * strength, y * strength, dz * strength
end

-- Invertir el desplazamiento horizontal para consultar un punto fijo del casco.
-- strength es la exposición local del agua (0 en el borde, 1 en mar abierto).
function Ocean.height(x: number, z: number, t: number, strength: number): number
	if strength == 0 then
		return 0
	end
	local u, v = x, z
	for _ = 1, 4 do
		local dx, _, dz = Ocean.displace(u, v, t, strength)
		u, v = x - dx, z - dz
	end
	local _, y = Ocean.displace(u, v, t, strength)
	return y
end
return table.freeze(Ocean)
