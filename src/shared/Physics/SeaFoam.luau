-- Espuma rota en manchas, con detalle fino de burbujas. Una imagen para todo el laboratorio.
local F = { size = 192 }
local function noise(u, v, n, seed)
	local x, y = u * n, v * n
	local sx, sy = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
	return (math.noise(x, y, seed) * (1 - sx) + math.noise(x - n, y, seed) * sx) * (1 - sy)
		+ (math.noise(x, y - n, seed) * (1 - sx) + math.noise(x - n, y - n, seed) * sx) * sy
end
function F.density(u, v)
	local bank = noise(u, v, 4, 1.3)
	local bend = noise(u, v, 9, 8.7)
	local x = (u + 0.08 * bend) % 1
	local y = (v + 0.17 * bank) % 1
	local lace = noise(x, y, 17, 3.4)
	local fine = noise(x, y, 51, 6.8)
	local mass = 0.29 + bank * 0.67 + bend * 0.46 + lace * 0.54 + fine * 0.42
	local edge = math.max(0, 1 - math.abs(lace + fine * 0.32) * 13)
	return math.clamp(mass + edge * 0.29, 0, 1)
end
function F.bake(pause)
	local n = F.size
	local pixels = buffer.create(n * n * 4)
	for y = 0, n - 1 do
		for x = 0, n - 1 do
			local value = math.floor(F.density(x / n, y / n) * 255 + 0.5)
			buffer.writeu32(pixels, (y * n + x) * 4, 0x00FFFFFF + value * 0x1000000)
		end
		if pause and y % 6 == 5 then
			pause()
		end
	end
	return pixels
end
-- El mismo punto de playa conserva sus coordenadas aunque cambie la cuadrícula.
function F.uv(x, z, t)
	local warp = math.noise(x * 0.083, z * 0.13, 1.85)
	return x * 0.086 + warp * 0.18 + 0.06 * math.sin(z * 0.4 + t * 0.87),
		z * 0.12 + warp * 0.24 + 0.048 * math.cos(x * 0.23 - t * 0.71)
end
return F
