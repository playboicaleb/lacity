--!strict
-- Una muestra por columna del Terrain. La primera capa bajo Y=0 distingue
-- agua real de arena, calles, terreno sin cargar y el exterior del mapa.
-- La costa de la ciudad es de vóxeles de 4 studs. La fuerza del oleaje y la
-- distancia a la orilla son continuas para que el mar no forme escalones.
local Water = require(if script then script.Parent.WaterLab else "./WaterLab")
local beach = Water.preset(2)
local Surface = {}
local step = 4
local near = 4 -- celdas revisadas para la fuerza del oleaje
local channels = { "LiquidOccupancy" }
local WET = 0.08 -- ocupación de agua mínima para contar la celda como mar

-- Funciones puras sobre una rejilla `wet[a][b]` (true = agua), probadas en tools/ocean/coast.luau.
-- Fuerza 0..1 según la distancia euclídea a la arena más cercana; -1 en seco.
function Surface.strength(wet: { { boolean } }, a: number, b: number): number
	if not wet[a][b] then
		return -1
	end
	local best = near + 1
	for da = -near, near do
		local row = wet[a + da]
		for db = -near, near do
			if not row[b + db] then
				best = math.min(best, math.sqrt(da * da + db * db))
			end
		end
	end
	-- Junto a la arena (1 celda) no hay oleaje; a 4 celdas, oleaje completo.
	return math.clamp((best - 1) / (near - 1), 0, 1)
end

-- Distancia aproximada a la orilla en studs (chaflán 1 / √2), tope `cap` celdas.
function Surface.distances(wet: { { boolean } }, size: number, cap: number): { { number } }
	local d = {}
	for a = 1, size do
		local row = {}
		for b = 1, size do
			row[b] = if wet[a][b] then cap else 0
		end
		d[a] = row
	end
	local diag = math.sqrt(2)
	for a = 1, size do
		for b = 1, size do
			local v = d[a][b]
			if v > 0 then
				if a > 1 then
					v = math.min(v, d[a - 1][b] + 1)
					if b > 1 then
						v = math.min(v, d[a - 1][b - 1] + diag)
					end
					if b < size then
						v = math.min(v, d[a - 1][b + 1] + diag)
					end
				end
				if b > 1 then
					v = math.min(v, d[a][b - 1] + 1)
				end
				d[a][b] = v
			end
		end
	end
	for a = size, 1, -1 do
		for b = size, 1, -1 do
			local v = d[a][b]
			if v > 0 then
				if a < size then
					v = math.min(v, d[a + 1][b] + 1)
					if b > 1 then
						v = math.min(v, d[a + 1][b - 1] + diag)
					end
					if b < size then
						v = math.min(v, d[a + 1][b + 1] + diag)
					end
				end
				if b < size then
					v = math.min(v, d[a][b + 1] + 1)
				end
				d[a][b] = v
			end
		end
	end
	for a = 1, size do
		for b = 1, size do
			d[a][b] = math.min(d[a][b], cap) * step
		end
	end
	return d
end

-- `reach` celdas de margen para medir la distancia a la orilla (color y rompientes).
-- Devuelve la fuerza (−1 en seco), la distancia a la orilla en el agua (studs) y, en tierra,
-- la distancia a la orilla (hasta 32 studs). Todas count×count.
function Surface.read(
	x: number,
	z: number,
	count: number,
	reach: number?
): ({ { number } }, { { number } }, { { number } })
	local margin = math.max(near, reach or near)
	local size = count + 2 * margin
	local start = Vector3.new(x - 2 - margin * step, -4, z - 2 - margin * step)
	local region = Region3.new(start, start + Vector3.new(size * step, 4, size * step))
	local data = workspace.Terrain:ReadVoxelChannels(region, step, channels).LiquidOccupancy
	local wet = {}
	for a = 1, size do
		local row = {}
		for b = 1, size do
			-- Celda de 4 studs entre Y=-4 y 0: con agua desde ~0,3 studs de fondo ya es mar.
			-- Con > 0,5 la orilla quedaba donde la arena está a -2 (unos 9 studs mar adentro
			-- de la línea real de la arena) y la espuma caía bajo el agua.
			row[b] = data[a][1][b] > WET
		end
		wet[a] = row
	end
	local far = if reach then Surface.distances(wet, size, reach) else nil
	-- Distancia hacia tierra adentro para la espuma que sube por la arena.
	local inland = nil
	if reach then
		local dry = {}
		for a = 1, size do
			local row = {}
			for b = 1, size do
				row[b] = not wet[a][b]
			end
			dry[a] = row
		end
		inland = Surface.distances(dry, size, 8)
	end
	local strength, distance, land = {}, {}, {}
	for i = 1, count do
		local row, drow, lrow = {}, {}, {}
		for j = 1, count do
			local d = if far then far[i + margin][j + margin] else 0
			-- La distancia octil supera a la euclídea como mucho un 8,3 %: lejos de la arena no hace falta buscar.
			row[j] = if d >= near * step * 1.0824 then 1 else Surface.strength(wet, i + margin, j + margin)
			drow[j] = d
			lrow[j] = if inland then inland[i + margin][j + margin] else 0
		end
		strength[i], distance[i], land[i] = row, drow, lrow
	end
	return strength, distance, land
end

function Surface.displace(x: number, z: number, t: number, strength: number)
	return Water.sample(beach, x, z, t, nil, 1, strength)
end

local function solve(x: number, z: number, t: number, strength: number): number
	local u, v = x, z
	for _ = 1, 3 do
		local dx, _, dz = Surface.displace(u, v, t, strength)
		u, v = x - dx, z - dz
	end
	local _, y = Surface.displace(u, v, t, strength)
	return y
end

local function strengthAt(x: number, z: number): number
	local cx, cz = math.floor(x / step) * step + 2, math.floor(z / step) * step + 2
	return Surface.read(cx, cz, 1)[1][1]
end

-- Para flotación: nil en seco. Pasar el mismo instante a todos los puntos.
function Surface.height(x: number, z: number, t: number): number?
	local strength = strengthAt(x, z)
	if strength < 0 then
		return nil
	end
	return solve(x, z, t, strength)
end

-- Contacto del nadador en la ciudad, con las mismas cuentas que Swimmer.flow en Water Lab.
-- Devuelve altura (≥ 0) y velocidad horizontal del agua.
function Surface.flow(x: number, z: number, t: number): (number, number, number)
	local strength = strengthAt(x, z)
	if strength < 0 then
		return 0, 0, 0
	end
	local h = math.max(0, solve(x, z, t, strength))
	local ax, _, az = Surface.displace(x, z, t - 0.05, strength)
	local bx, _, bz = Surface.displace(x, z, t + 0.05, strength)
	local gain = math.min(1, h * 1.6) * 16
	local current = beach.Wind * 0.24
	return h, math.clamp((bx - ax) * gain + current, -12, 12), math.clamp((bz - az) * gain, -12, 12)
end
return Surface
