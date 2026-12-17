-- Modelo reducido de dos lados de un chasis rígido, sin red, render ni contactos de carrocería.
-- Mismo límite de carga que el juego. Posición positiva hacia arriba. Fuerza
-- constante entre muestras. Se mide la oscilación una vez pasado el primer segundo.
local suspension = require("../../src/shared/Physics/Suspension")
local g = 196.2
local function run(pattern, omega, gain, old)
	local time, step, maxResidual = 0, 0, 0
	local y, v, roll, rate = 0.1, -0.8, 0.16, 0
	while time < 3 do
		local dt = 1 / pattern[1 + step % #pattern]
		local k, c = suspension.gains(omega, dt)
		if old then
			k, c = omega ^ 2, 1.36 * omega
		end
		local function load(height, speed)
			if height > 1.15 then
				return 0
			end
			return math.clamp(g - k * height - c * speed, 0, 3.5 * g)
		end
		local a = load(y + roll, v + rate)
		local b = load(y - roll, v - rate)
		local acceleration = (a + b) / 2 - g
		local angular = (a - b) * gain / 2
		y += (v + 0.5 * acceleration * dt) * dt
		roll += (rate + 0.5 * angular * dt) * dt
		v += acceleration * dt
		rate += angular * dt
		time += dt
		step += 1
		if time > 1 then
			maxResidual = math.max(maxResidual, math.abs(y) + math.abs(roll))
		end
	end
	return maxResidual
end
-- El factor de balanceo es brazo² / radio de giro². Varía con vía y ancho.
for _, pattern in { { 60 }, { 30 }, { 20 }, { 15 }, { 10 }, { 60, 60, 15, 30, 10 } } do
	local before, after = 0, 0
	for _, freq in { 2.55, 3.05 } do
		for _, gain in { 1, 1.8, 2.4, 3 } do
			local omega = 2 * math.pi * freq
			before = math.max(before, run(pattern, omega, gain, true))
			after = math.max(after, run(pattern, omega, gain, false))
		end
	end
	print(("%s Hz: %.5f -> %.5f studs"):format(table.concat(pattern, "/"), before, after))
	assert(after < 0.03)
end
