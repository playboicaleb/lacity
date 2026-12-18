local Ocean = require(if script then script.Parent.Ocean else "./Ocean")
local M = {
	level = 2200,
	engines = { "Terrain", "Gerstner", "LaCity JONSWAP", "Infinite Ocean" },
	presets = { "Mar tranquilo", "Playa", "Océano abierto", "Mar agitado", "Tormenta", "Río", "Lago" },
}
M.settings = {
	Engine = { 2, 3, 3, 3, 3, 2, 2 },
	Height = { 1, 3, 4, 5, 6, 2, 1 },
	Speed = { 2, 3, 3, 4, 5, 3, 1 },
	Direction = { 1, 1, 2, 3, 1, 4, 1 },
	Wind = { 1, 2, 3, 4, 5, 2, 1 },
}
M.limits = { Engine = 4, Height = 6, Speed = 5, Direction = 8, Wind = 5 }
M.zones = {
	Playa = { 0, 230 },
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
function M.sample(s, x, z, t)
	if s.Engine == 4 then
		return M.infinite().waves.Displace(x, z, t * s.Speed / 3, t)
	end
	if s.Engine == 1 then
		return 0, 0, 0
	end
	local a = (s.Direction - 1) * math.pi / 4 + 2.24
	local c, b = math.cos(a), math.sin(a)
	local u, v = c * x + b * z, -b * x + c * z
	local strength = s.Height * 0.33 * math.clamp((222 - z) / 76, 0, 1)
	local time = t * s.Speed / 3
	local dx, y, dz = 0, 0, 0
	if s.Engine == 3 then
		dx, y, dz = Ocean.displace(u, v, time, strength)
	else
		for i = 1, 3 do
			local angle = ({ -0.65, -0.22, -1.15 })[i]
			local p, q = math.cos(angle), math.sin(angle)
			local k = 0.056 * i * i
			local phase = k * (p * u + q * v) - math.sqrt(28.45 * k) * time
			local amp = strength / (i * i)
			local side = 0.65 * amp * math.cos(phase)
			dx += p * side
			dz += q * side
			y += amp * math.sin(phase)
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
