--!strict
-- La fuerza se mantiene entre dos PreSimulation. Limitar k*dt² y c*dt
-- evita sobrecorregir el balanceo con el mismo amortiguador a pocos FPS.
local function gains(omega: number, dt: number): (number, number)
	local limit = 0.48 / math.max(dt, 1 / 240)
	return math.min(omega, limit) ^ 2, math.min(1.36 * omega, limit)
end
return table.freeze({ gains = gains })
