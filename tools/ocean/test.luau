-- Ejecutar con Luau CLI desde la raíz. No necesita Roblox ni red.
local ocean = require("../../src/shared/Physics/Ocean")
local hi, lo = 0, 0
local t0 = 1797616000
for i = 0, 1200 do
	local t = t0 + i / 12
	local x, z = -3200 + (i % 7) * 4, 800 + math.floor(i / 7) * 4
	for _, strength in { 0, 1 / 3, 2 / 3, 1 } do
		local dx, y, dz = ocean.displace(x, z, t, strength)
		local h = ocean.height(x + dx, z + dz, t, strength)
		assert(math.abs(h - y) < 0.001, "El casco y la ola se separan")
		assert(h == ocean.height(x + dx, z + dz, t, strength), "La fase depende del orden de consulta")
		if strength == 0 then
			assert(dx == 0 and dz == 0 and h == 0)
		end
		hi, lo = math.max(hi, y), math.min(lo, y)
	end
end
assert(hi > 1 and lo < -1)
print("Oleaje: alturas, orilla, inversión horizontal y reloj compartido OK")
