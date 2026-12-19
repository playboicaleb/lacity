--!strict
-- Una muestra por columna del Terrain. La primera capa bajo Y=0 distingue
-- agua real de arena, calles, terreno sin cargar y el exterior del mapa.
local Water = require(script.Parent.WaterLab)
local beach = Water.preset(2)
local Surface = {}
local step = 4
local channels = { "LiquidOccupancy" }

-- Incluye tres celdas de margen para fundir las olas al llegar a la playa.
-- La misma consulta sirve para la malla y para una pequeña zona bajo un barco.
function Surface.read(x: number, z: number, count: number): { { number } }
	local start = Vector3.new(x - 2 - 3 * step, -4, z - 2 - 3 * step)
	local region = Region3.new(start, start + Vector3.new((count + 6) * step, 4, (count + 6) * step))
	local data = workspace.Terrain:ReadVoxelChannels(region, step, channels).LiquidOccupancy
	local result = {}
	for i = 1, count do
		local row = {}
		for j = 1, count do
			local a, b = i + 3, j + 3
			local strength = -1
			if data[a][1][b] > 0.5 then
				strength = 0
				for r = 1, 3 do
					if
						math.min(
							data[a - r][1][b],
							data[a + r][1][b],
							data[a][1][b - r],
							data[a][1][b + r],
							data[a - r][1][b - r],
							data[a + r][1][b + r],
							data[a + r][1][b - r],
							data[a - r][1][b + r]
						) <= 0.5
					then
						break
					end
					strength = r / 3
				end
			end
			row[j] = strength
		end
		result[i] = row
	end
	return result
end

function Surface.displace(x: number, z: number, t: number, strength: number)
	return Water.sample(beach, x, z, t, nil, 1, strength)
end

-- Para flotación: nil en seco. Pasar el mismo instante a todos los puntos.
function Surface.height(x: number, z: number, t: number): number?
	local cx, cz = math.floor(x / step) * step + 2, math.floor(z / step) * step + 2
	local strength = Surface.read(cx, cz, 1)[1][1]
	if strength < 0 then
		return nil
	end
	local u, v = x, z
	for _ = 1, 3 do
		local dx, _, dz = Surface.displace(u, v, t, strength)
		u, v = x - dx, z - dz
	end
	local _, y = Surface.displace(u, v, t, strength)
	return y
end
return Surface
