-- Coordenadas locales, visibilidad y detalle para un eje del parche móvil.
-- Al cruzar una celda, k y el residuo cambian en la misma cantidad.
local function axis(k, n, residual)
	local q = k - residual / 3
	local edge = math.max(0, math.abs(q) - n * 0.6)
	local position = k * 3 + math.sign(q) * edge * edge * 1.45
	local t = math.clamp((n - 0.5 - math.abs(q)) / 3.5, 0, 1)
	local detail = 1 / (1 + edge * edge * 0.48)
	return position, t * t * (3 - 2 * t), detail
end

return axis
