-- Ejecutar con Luau CLI desde la raíz. Comprueba el normal map de ondas finas.
local Ripples = require("../../src/shared/Physics/Ripples")
local t0 = os.clock()
local t = Ripples.tables()
local size = Ripples.SIZE
for _, w in t.waves do
	assert(w.cycles >= 1 and w.cycles == math.floor(w.cycles), "Ciclos no enteros: el bucle saltaría")
end
local first = Ripples.frame(t, 0)
local lo, hi = 255, 0
for o = 0, size * size * 4 - 1, 4 do
	local z = buffer.readu8(first, o + 2)
	lo, hi = math.min(lo, z), math.max(hi, z)
	assert(buffer.readu8(first, o + 3) == 255)
end
-- Normales hacia arriba y con relieve visible.
assert(lo > 180 and lo < 250, "Relieve fuera de rango: " .. lo)
-- El fotograma FRAMES equivale al 0 (bucle perfecto).
local wrap = Ripples.frame(t, Ripples.FRAMES)
assert(buffer.tostring(wrap) == buffer.tostring(first), "El bucle no cierra")
local other = Ripples.frame(t, 1)
assert(buffer.tostring(other) ~= buffer.tostring(first), "Sin animación")
-- Costura: el píxel 0 y el último difieren como dos vecinos interiores.
local function px(b, x, y)
	local o = ((y % size) * size + (x % size)) * 4
	return buffer.readu8(b, o), buffer.readu8(b, o + 1)
end
local worst = 0
for y = 0, size - 1 do
	local a1, b1 = px(first, size - 1, y)
	local a2, b2 = px(first, 0, y)
	worst = math.max(worst, math.abs(a1 - a2), math.abs(b1 - b2))
end
local inner = 0
for y = 0, size - 1 do
	local a1, b1 = px(first, 63, y)
	local a2, b2 = px(first, 64, y)
	inner = math.max(inner, math.abs(a1 - a2), math.abs(b1 - b2))
end
assert(worst <= inner + 2, "Costura visible en el borde")
assert(Ripples.index(0) == 0 and Ripples.index(Ripples.PERIOD - 1e-6) == Ripples.FRAMES - 1)
local per = (os.clock() - t0) / 4
print(string.format("Ondas finas OK · relieve z %d-%d · ~%.0f ms por fotograma (CLI)", lo, hi, per * 1000))
