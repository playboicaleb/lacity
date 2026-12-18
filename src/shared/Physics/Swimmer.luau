local W = require(if script then script.Parent.WaterLab else "./WaterLab")
local M = {}

-- Altura de la raíz relativa a Terrain. Histéresis para no rearmar el salto entre crestas.
function M.contact(y, swimming, grounded, locked)
	if grounded and y > 1.55 then
		return false
	end
	return swimming or y < (if locked then 2.5 else 1.65)
end

-- Velocidad orbital del agua + deriva. Se calcula en el mismo reloj que la malla.
function M.flow(config, x, z, time)
	local h = W.height(config, x, z, time)
	local ax, _, az = W.sample(config, x, z, time - 0.05)
	local bx, _, bz = W.sample(config, x, z, time + 0.05)
	local gain = math.min(1, h * 1.6) * 16
	local current = if config.Preset == 6 then 9 else config.Wind * 0.24
	return h, math.clamp((bx - ax) * gain + current, -12, 12), math.clamp((bz - az) * gain, -12, 12)
end

function M.vertical(y, vy, h, dt, axis)
	local limit = if axis == 0 then 7 else 10
	local target = if axis ~= 0
		then axis * limit
		else math.clamp((math.clamp(h * 0.82, -1, 3.6) - 0.78 - y) * 6, -6, 7)
	return math.min(limit, vy + (target - vy) * (1 - math.exp(-12 * dt)))
end
return M
