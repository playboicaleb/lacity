-- Ejecutar con Luau CLI desde la raíz. Costa continua de la ciudad sin Roblox.
local Surface = require("../../src/shared/Physics/SeaSurface")
local size = 60
local wet = {}
for a = 1, size do
	wet[a] = {}
	for b = 1, size do
		-- Costa en escalera de vóxeles: la arena avanza 1 celda cada 3 columnas.
		wet[a][b] = a > 20 + math.floor(b / 3)
	end
end
local far = Surface.distances(wet, size, 35)
local c0 = os.clock()
for _ = 1, 10 do
	Surface.distances(wet, size, 35)
end
local ms = (os.clock() - c0) * 100
for a = 5, size - 4 do
	for b = 5, size - 4 do
		local s = Surface.strength(wet, a, b)
		if not wet[a][b] then
			assert(s == -1 and far[a][b] == 0)
		else
			assert(s >= 0 and s <= 1 and far[a][b] >= 4)
			-- Atajo de read(): lejos de la arena la fuerza es 1.
			if far[a][b] >= 4 * 4 * 1.0824 then
				assert(s == 1, "Atajo incorrecto")
			end
		end
	end
end
-- Sin escalones: entre celdas vecinas de agua la fuerza cambia poco.
local worst = 0
for a = 6, size - 6 do
	for b = 6, size - 6 do
		if wet[a][b] and wet[a + 1][b] then
			worst = math.max(worst, math.abs(Surface.strength(wet, a, b) - Surface.strength(wet, a + 1, b)))
		end
	end
end
assert(worst <= 0.34, "Salto de fuerza " .. worst)
print(string.format("Costa continua OK · salto máximo %.2f · distancias %.1f ms (CLI)", worst, ms))
