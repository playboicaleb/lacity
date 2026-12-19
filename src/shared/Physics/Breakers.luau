-- Banco de arena del laboratorio. El plano inclinado cruza el nivel del mar en Z=199.65.
local B = {}
function B.sand(z)
	return (z - 200) * math.tan(0.1) + 7 / math.cos(0.1) - 7
end
-- Ruido en una trayectoria cerrada. Evita pasar segundos Unix a math.noise
-- (a esa magnitud el reloj pierde precisión al convertirlo a float).
local function drift(x, t, scale, rate)
	local a = t * rate
	return math.noise(x / scale, 2.7 * math.cos(a), 2.7 * math.sin(a))
end
function B.front(x, t, height)
	local bank = math.noise(x / 46, 7.3) + 0.42 * math.noise(x / 13, 5.1)
	local group = drift(x, t, 48, 0.055)
	local split = drift(x, t, 14, 0.14)
	local phase = t * 1.23 + x * 0.038 + bank * 2.1 + group * 1.9 + split * 0.7
	local incoming = (0.5 + 0.5 * math.sin(phase)) ^ 1.6
	local cross = (0.5 + 0.5 * math.sin(t * 0.847 - x * 0.086 + split * 2.8)) ^ 2
	local run = math.clamp(0.84 + group * 0.54 + bank * 0.16, 0.48, 1.16)
	return 200.5 + math.min(13, height * 2.95) * run * (incoming * 0.82 + cross * 0.28)
end
function B.froth(x, t)
	local eddy = drift(x, t, 10, 0.19)
	local group = drift(x, t, 32, 0.092)
	return math.clamp(5 + group * 5 + eddy * 3, 1.4, 10), math.clamp(0.62 + eddy * 0.92 + group * 0.6, 0, 1)
end
function B.runup(z, front)
	return math.max(0, B.sand(z)) + 0.08 + math.min(0.42, (front - z) * 0.065)
end
function B.swell(height, wave)
	-- Mínimo suave por encima de Terrain, sin aplanar los valles en polígonos.
	local d = height * 0.195 + wave * 0.66 - 0.21
	return 0.21 + 0.5 * (d + math.sqrt(d * d + 0.072))
end
function B.surface(x, z, t, height, wave, columnFront)
	local swell = B.swell(height, wave)
	if z < 155 then
		return swell
	end
	local front = columnFront or B.front(x, t, height)
	if z >= front then
		return 0
	end
	local mix = math.clamp((z - 155) / 39, 0, 1)
	return swell * (1 - mix) + B.runup(z, front) * mix
end
function B.crown(age, power)
	local u = math.clamp(age / (0.46 + power * 0.12), 0, 1)
	return (0.9 + power * 1.75) * 4 * u * (1 - u)
end
return B
