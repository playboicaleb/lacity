-- Banco de arena del laboratorio. El plano inclinado cruza el nivel del mar en Z=199.65.
local B = {}
function B.sand(z)
	return (z - 200) * math.tan(0.1) + 7 / math.cos(0.1) - 7
end
function B.front(x, t, height)
	local phase = t * 1.26 + 0.52 * math.sin(x * 0.077 + t * 0.3) + 0.32 * math.sin(x * 0.171 - t * 0.52)
	return 200.5 + math.min(13, height * 2.6) * (0.5 + 0.5 * math.sin(phase)) ^ 1.4
end
function B.surface(x, z, t, height, wave)
	local swell = math.max(0.025, height * 0.195 + wave * 0.66)
	if z < 155 then
		return swell
	end
	local front = B.front(x, t, height)
	if z >= front then
		return 0
	end
	local mix = math.clamp((z - 155) / 39, 0, 1)
	local runup = math.max(0, B.sand(z)) + 0.045 + math.min(0.42, (front - z) * 0.055)
	return swell * (1 - mix) + runup * mix
end
function B.crown(age, power)
	local u = math.clamp(age / (0.46 + power * 0.12), 0, 1)
	return (0.9 + power * 1.75) * 4 * u * (1 - u)
end
return B
