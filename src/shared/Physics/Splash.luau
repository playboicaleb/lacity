-- Compresión de la energía de impacto para conservar detalle entre un R15 y un coche.
local Splash = {}
function Splash.intensity(mass, vertical, horizontal)
	local speed = math.sqrt(vertical ^ 2 + 0.065 * horizontal ^ 2)
	local energy = 0.5 * math.clamp(mass, 0, 5000) * speed ^ 2
	return math.clamp(math.log(1 + energy / 100) / math.log(10), 0, 5)
end
function Splash.crossed(previous, current)
	return previous ~= nil and previous > 0 and current <= 0
end
function Splash.limit(quality)
	return ({ 24, 40, 64, 88 })[quality]
end
return Splash
