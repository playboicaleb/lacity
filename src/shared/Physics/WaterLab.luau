local Breakers = require(if script then script.Parent.Breakers else "./Breakers")
local Ocean = require(if script then script.Parent.Ocean else "./Ocean")
local M = {
	level = 2200,
	engines = { "Terrain", "Gerstner", "LaCity JONSWAP", "Infinite Ocean" },
	presets = { "Mar tranquilo", "Playa", "Océano abierto", "Mar agitado", "Tormenta", "Río", "Lago" },
}
M.settings = {
	Engine = { 2, 2, 3, 3, 3, 2, 2 },
	Height = { 1, 3, 4, 5, 6, 2, 1 },
	Speed = { 2, 3, 3, 4, 5, 3, 1 },
	Direction = { 1, 1, 2, 3, 1, 4, 1 },
	Wind = { 1, 2, 3, 4, 5, 2, 1 },
}
M.limits = { Engine = 4, Height = 6, Speed = 5, Direction = 8, Wind = 5 }
M.zones = {
	Playa = { 0, 230 },
	Rocas = { -480, 73 },
	Puerto = { -200, 120 },
	Isla = { 320, -340 },
	Navegar = { 0, -300 },
	Buceo = { -80, 50 },
	Tormenta = { -320, -440 },
	Rampa = { 80, 410 },
}
function M.preset(index)
	local s = { Preset = index }
	for k, v in M.settings do
		s[k] = v[index]
	end
	return s
end
function M.infinite()
	return require(script.Parent.InfiniteLab)
end
-- Frecuencias no armónicas, direcciones precalculadas para toda la cuadrícula.
local bands = {}
for i, angle in { -0.65, -0.18, -1.19 } do
	local k = ({ 0.056, 0.181, 0.427 })[i]
	bands[i] =
		{ p = math.cos(angle), q = math.sin(angle), k = k, omega = math.sqrt(28.45 * k), amp = 1 / (i * i) }
end
function M.sample(s, x, z, t, columnFront, detail, seaMask)
	if s.Engine == 4 then
		return M.infinite().waves.Displace(x, z, t * s.Speed / 3, t)
	end
	if s.Engine == 1 then
		return 0, 0, 0
	end
	local a = (s.Direction - 1) * math.pi / 4 + 2.24
	local c, b = math.cos(a), math.sin(a)
	local u, v = c * x + b * z, -b * x + c * z
	local strength = s.Height
		* 0.33
		* (
			seaMask
			or (if s.Engine == 2 then math.clamp((195 - z) / 40, 0, 1) else math.clamp((222 - z) / 76, 0, 1))
		)
	local time = t * s.Speed / 3
	local dx, y, dz = 0, 0, 0
	if s.Engine == 3 then
		dx, y, dz = Ocean.displace(u, v, time, strength)
	else
		for i, band in bands do
			local p, q = band.p, band.q
			local phase = band.k * (p * u + q * v) - band.omega * time
			local amp = strength * band.amp
			-- Filtrar ondas menores que la celda exterior. La física usa el espectro completo.
			if detail and detail < 1 and i > 1 then
				amp *= if i == 3 then detail else math.sqrt(detail)
			end
			local side = 0.65 * amp * math.cos(phase)
			dx += p * side
			dz += q * side
			y += amp * math.sin(phase)
		end
	end
	if s.Engine == 2 then
		local chop = 0.10
			* math.sin(0.54 * x + 0.31 * z - 4.2 * time)
			* math.cos(0.19 * x - 0.28 * z + 2.7 * time)
		local wave = y + chop * strength * (detail or 1)
		if seaMask then
			-- La ciudad tiene su propia costa, sin el banco de arena de la cuenca.
			y = Breakers.swell(s.Height, wave) * seaMask
		else
			y = Breakers.surface(x, z, time, s.Height, wave, columnFront)
		end
	end
	return c * dx - b * dz, y, b * dx + c * dz
end
function M.height(s, x, z, t)
	if s.Engine == 4 then
		return M.infinite().waves.Height(x, z, t * s.Speed / 3, t) - M.level
	end
	local u, v = x, z
	for _ = 1, 3 do
		local dx, _, dz = M.sample(s, u, v, t)
		u, v = x - dx, z - dz
	end
	local _, y = M.sample(s, u, v, t)
	return math.max(0, y)
end
return M
