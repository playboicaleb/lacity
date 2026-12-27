--!strict
-- Construye la ciudad a partir de los datos de src/server/MapData/<Zona>/:
--   TerrainInfo + Heights_N  (tools/terrain_to_roblox.py) -> relieve real con Terrain: colinas, playa y mar
--   Streets                  (tools/osm_to_roblox.py)     -> calles pintadas en el terreno y edificios
--
-- Lo ideal es construirlo UNA vez en Studio (modo edición) y guardar el lugar. En la barra de comandos:
--   require(game.ServerScriptService.Server.Services.MapService).build()
-- Si el lugar ya tiene el mapa (atributo MapBuilt en Workspace), al jugar no se vuelve a construir.
-- Si no, se construye al arrancar el servidor, que sirve para probar pero tarda más.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")

local Architecture = require(script.Parent.Architecture)
local AsphaltConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Asphalt)
local RoadGraph = require(script.Parent.RoadGraph)
local RoadMesh = require(script.Parent.RoadMesh)
local Profiles = require(script.Parent.StreetProfiles)
local Mirador = require(script.Parent.Mirador)
local LibraryService = require(script.Parent.LibraryService)

local VOXEL = 4 -- resolución del Terrain de Roblox
local CHUNK = 64 -- columnas de voxels por bloque de escritura
-- Celdas de streaming (Atomic: cada celda llega entera). Con 512 cada celda traía cientos de
-- piezas de golpe y daba tirones al alejarse (Caleb, 2026-12-12); con 128 llegan en trozos
-- pequeños y seguidos. No cambia lo que se construye.
local CELL_SIZE = 128
local SKIN = 12 -- grosor de tierra bajo la superficie (studs)
-- La calzada son piezas lisas que siguen la rasante de RoadGraph (no el terreno punto a punto).
local ROAD_TOP = 0.6 -- la superficie del asfalto queda a rasante + ROAD_TOP
local CURB = require(game:GetService("ReplicatedStorage").Shared.Physics.Curb).height -- altura del bordillo sobre el asfalto
local SIDEWALK = 8
local LANE, MEDIAN, PARKING = 21, 10, 9
local DIVIDER = MEDIAN / 2 + LANE
local PARK_EDGE = DIVIDER + LANE
local T1 = { x = -1987, z = -2105, width = 2 * (PARK_EDGE + PARKING), walk = 16 }
local ROAD_CLEARANCE = 16 -- altura despejada sobre cada calle
local SEA_LEVEL = 0
-- Los datos salen de Python a 1.5 studs por metro, pero un avatar de Roblox mide ~5 studs
-- (~2.9 studs por metro). Todo el mapa (distancias, alturas, calles y edificios) se multiplica
-- por MAP_SCALE al construirlo, para que casas y edificios tengan tamaño de personaje.
local MAP_SCALE = 2
-- Caleb (2026-12-11): sin edificios por ahora; solo parcelas marcadas hasta que las calles queden bien.
-- Los edificios especiales (banco, joyería...) sí se construyen porque el juego los usa.
local TRAFFIC_LIGHTS = false -- modelo de semáforo en revisión
local BUILDINGS = false
-- Caleb (2026-12-11): por ahora tampoco banco, joyería, concesionario... (se vuelven a poner con true)
local BUILD_SPECIALS = false
-- Trazado "solo avenidas" (Caleb, 2026-12-11): sin calles de barrio; las manzanas quedan como parcelas.
local DROP_ROADS = { residential = true, tertiary = true }

local MapService = {}
MapService.lastMesh = nil :: RoadMesh.Mesh?
-- Trazado de la ciudad: "reforma" (MAPA NORMAL desde 2026-12-27, decisión de Caleb: calles
-- nuevas del boceto v5e, solo carreteras grandes con asfalto gris, manzanas de terreno y zona
-- nueva del aeropuerto al este) o "actual" (calles de OpenStreetMap; solo con el botón dev de
-- StreetLab para comparar).
MapService.layout = "reforma"
MapService.asphaltStats = nil :: any -- estilo y altura media por calle (para tools/cloud)

type Grid = {
	originX: number,
	originZ: number,
	cell: number,
	nx: number,
	nz: number,
	heights: { number },
}

type Streets = {
	roads: { { k: string, w: number, p: { number }, b: number?, e: number?, ramp: string? } },
	buildings: { { any } },
	water: { { number } }?,
	pois: { { id: string, label: string, p: { number } } }?,
	airport: { { number } }?,
	frame: Frame?,
}

local WATER_DEPTH = 6

local COLORS = {
	bridge = Color3.fromRGB(150, 150, 155),
	building = {
		Color3.fromRGB(232, 222, 205),
		Color3.fromRGB(214, 196, 170),
		Color3.fromRGB(240, 236, 228),
		Color3.fromRGB(190, 170, 150),
		Color3.fromRGB(205, 215, 220),
	},
}

-- Cede el turno cada ~0.1 s de trabajo para que el servidor no se congele (ni el script
-- supere el tiempo máximo sin ceder). Se puede llamar a menudo: casi siempre no hace nada.
local lastYield = os.clock()
local function maybeYield()
	if os.clock() - lastYield > 0.1 then
		task.wait()
		lastYield = os.clock()
	end
end

-- avance de la construcción (0-1) para la barra de la pantalla de carga
local function progress(p: number)
	workspace:SetAttribute("MapProgress", math.clamp(p, 0, 1))
end

local function decodeJson(module: Instance): any
	return HttpService:JSONDecode(require(module :: ModuleScript) :: any)
end

-- Aplica MAP_SCALE a todo lo que trae Streets (coordenadas, anchos, tamaños y alturas).
local function scaleStreets(streets: any): any
	local function scaleList(list: { number })
		for i, v in list do
			list[i] = v * MAP_SCALE
		end
	end
	for _, road in streets.roads or {} do
		road.w *= MAP_SCALE
		scaleList(road.p)
	end
	for _, b in streets.buildings or {} do
		b[1] *= MAP_SCALE
		b[2] *= MAP_SCALE
		b[3] *= MAP_SCALE
		b[4] *= MAP_SCALE
		b[6] *= MAP_SCALE -- b[5] es el ángulo
	end
	for _, poly in streets.water or {} do
		scaleList(poly)
	end
	for _, poi in streets.pois or {} do
		scaleList(poi.p)
	end
	return streets
end

local function loadGrid(folder: Instance): Grid?
	local infoModule = folder:FindFirstChild("TerrainInfo")
	if not infoModule then
		return nil
	end
	local info = decodeJson(infoModule)
	local chunks = {}
	for n = 1, info.parts do
		table.insert(chunks, require(folder:FindFirstChild("Heights_" .. n) :: ModuleScript) :: any)
	end
	local text: string = table.concat(chunks)

	local lookup = {}
	for i = 1, #info.alphabet do
		lookup[string.byte(info.alphabet, i)] = i - 1
	end
	local heights = table.create(info.nx * info.nz)
	for k = 1, info.nx * info.nz do
		local hi = lookup[string.byte(text, 2 * k - 1)]
		local lo = lookup[string.byte(text, 2 * k)]
		heights[k] = ((hi * 64 + lo) * info.quantum + info.offset) * MAP_SCALE
	end
	return {
		originX = info.originX * MAP_SCALE,
		originZ = info.originZ * MAP_SCALE,
		cell = info.cell * MAP_SCALE,
		nx = info.nx,
		nz = info.nz,
		heights = heights,
	}
end

-- Altura del suelo (studs) en cualquier punto, con interpolación bilineal.
local function heightAt(grid: Grid?, x: number, z: number): number
	if not grid then
		return 0
	end
	local fx = math.clamp((x - grid.originX) / grid.cell, 0, grid.nx - 1.001)
	local fz = math.clamp((z - grid.originZ) / grid.cell, 0, grid.nz - 1.001)
	local i, k = math.floor(fx), math.floor(fz)
	local u, v = fx - i, fz - k
	local h = grid.heights
	local row = k * grid.nx + i + 1
	local a = h[row] * (1 - u) + h[row + 1] * u
	local b = h[row + grid.nx] * (1 - u) + h[row + grid.nx + 1] * u
	return a * (1 - v) + b * v
end

-- Reforma: añade terreno al este (zona del aeropuerto). Cada fila sigue su última altura y se
-- funde en pocas celdas con una meseta suave, para que el borde no quede como un acantilado.
local function extendEast(grid: Grid, studs: number): Grid
	local extra = math.ceil(studs / grid.cell)
	local nx = grid.nx + extra
	local old = grid.heights
	local edge = {}
	for k = 0, grid.nz - 1 do
		edge[k] = math.max(old[k * grid.nx + grid.nx], 4)
	end
	-- meseta: media de la columna del borde, suavizada a lo largo de z
	local heights = table.create(nx * grid.nz)
	for k = 0, grid.nz - 1 do
		local sum, n = 0, 0
		for d = -60, 60 do
			local e = edge[math.clamp(k + d, 0, grid.nz - 1)]
			sum += e
			n += 1
		end
		local plateau = sum / n
		for i = 0, nx - 1 do
			local h
			if i < grid.nx then
				h = old[k * grid.nx + i + 1]
			else
				local t = math.clamp((i - grid.nx + 1) / 30, 0, 1)
				t = t * t * (3 - 2 * t)
				h = edge[k] + (plateau - edge[k]) * t
			end
			heights[k * nx + i + 1] = h
		end
	end
	return {
		originX = grid.originX,
		originZ = grid.originZ,
		cell = grid.cell,
		nx = nx,
		nz = grid.nz,
		heights = heights,
	}
end

-- Reforma: explanada del aeropuerto llana (el relieve se funde con ella en 200 studs alrededor).
local function flattenAirport(grid: Grid, corners: { { number } }): number
	local p = {}
	for i, c in corners do
		p[i] = Vector2.new(c[1] * MAP_SCALE, c[2] * MAP_SCALE)
	end
	local along, across = p[2] - p[1], p[4] - p[1]
	local la, lc = along.Magnitude, across.Magnitude
	local ua, uc = along.Unit, across.Unit
	local center = (p[1] + p[3]) / 2
	local sum, n = 0, 0
	local function local2(x: number, z: number): (number, number)
		local d = Vector2.new(x, z) - p[1]
		return d:Dot(ua), d:Dot(uc)
	end
	for k = 0, grid.nz - 1 do
		for i = 0, grid.nx - 1 do
			local a, c = local2(grid.originX + i * grid.cell, grid.originZ + k * grid.cell)
			if a >= 0 and a <= la and c >= 0 and c <= lc then
				sum += grid.heights[k * grid.nx + i + 1]
				n += 1
			end
		end
	end
	local level = if n > 0 then sum / n else heightAt(grid, center.X, center.Y)
	local FADE = 200
	for k = 0, grid.nz - 1 do
		for i = 0, grid.nx - 1 do
			local a, c = local2(grid.originX + i * grid.cell, grid.originZ + k * grid.cell)
			local out = math.max(-a, a - la, -c, c - lc, 0)
			if out < FADE then
				local t = out / FADE
				t = t * t * (3 - 2 * t)
				local idx = k * grid.nx + i + 1
				grid.heights[idx] = level + (grid.heights[idx] - level) * t
			end
		end
	end
	return level
end

-- Reforma (Caleb, 2026-12-27): marco u/v del boceto (u a lo largo de la costa, v tierra adentro).
type Frame = { o: { number }, u: { number }, v: { number } }
local function frameUV(frame: Frame, x: number, z: number): (number, number)
	local dx, dz = x - frame.o[1] * MAP_SCALE, z - frame.o[2] * MAP_SCALE
	return dx * frame.u[1] + dz * frame.u[2], dx * frame.v[1] + dz * frame.v[2]
end

local function inPolygon(poly: { number }, x: number, z: number): boolean
	local n = #poly // 2
	local inside = false
	local px, pz = poly[2 * n - 1], poly[2 * n]
	for j = 1, n do
		local qx, qz = poly[2 * j - 1], poly[2 * j]
		if (qz > z) ~= (pz > z) and x < (px - qx) * (z - qz) / (pz - qz) + qx then
			inside = not inside
		end
		px, pz = qx, qz
	end
	return inside
end

-- media móvil cuadrada (radio r celdas) en x y luego en z; con 3 pasadas se parece a una gaussiana
local function boxBlur(src: { number }, nx: number, nz: number, r: number): { number }
	local tmp = table.create(nx * nz)
	local out = table.create(nx * nz)
	local w = 2 * r + 1
	for k = 0, nz - 1 do
		local row = k * nx
		local sum = 0
		for i = -r, r do
			sum += src[row + math.clamp(i, 0, nx - 1) + 1]
		end
		for i = 0, nx - 1 do
			tmp[row + i + 1] = sum / w
			sum += src[row + math.min(i + r + 1, nx - 1) + 1] - src[row + math.max(i - r, 0) + 1]
		end
	end
	for i = 0, nx - 1 do
		local sum = 0
		for k = -r, r do
			sum += tmp[math.clamp(k, 0, nz - 1) * nx + i + 1]
		end
		for k = 0, nz - 1 do
			out[k * nx + i + 1] = sum / w
			sum += tmp[math.min(k + r + 1, nz - 1) * nx + i + 1] - tmp[math.max(k - r, 0) * nx + i + 1]
		end
	end
	return out
end

-- Rellena cauces de agua de OSM (el canal junto a la marina) con el relieve de alrededor.
-- No toca la dársena que se queda ni la orilla del mar (v < 300 studs).
local function fillChannels(grid: Grid, polys: { { number } }, keep: { { number } }, frame: Frame)
	local nx, nz, cell, hs = grid.nx, grid.nz, grid.cell, grid.heights
	local mask: { [number]: boolean } = {}
	for _, poly in polys do
		local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
		for j = 1, #poly, 2 do
			minX, maxX = math.min(minX, poly[j]), math.max(maxX, poly[j])
			minZ, maxZ = math.min(minZ, poly[j + 1]), math.max(maxZ, poly[j + 1])
		end
		local pad = 4 * cell -- orillas del cauce
		local i0 = math.max(0, math.floor((minX - pad - grid.originX) / cell))
		local i1 = math.min(nx - 1, math.ceil((maxX + pad - grid.originX) / cell))
		local k0 = math.max(0, math.floor((minZ - pad - grid.originZ) / cell))
		local k1 = math.min(nz - 1, math.ceil((maxZ + pad - grid.originZ) / cell))
		local core: { [number]: boolean } = {}
		for k = k0, k1 do
			for i = i0, i1 do
				if inPolygon(poly, grid.originX + i * cell, grid.originZ + k * cell) then
					core[k * nx + i + 1] = true
				end
			end
		end
		for idx in core do
			local i, k = (idx - 1) % nx, (idx - 1) // nx
			for dk = -4, 4 do
				for di = -4, 4 do
					local i2, k2 = i + di, k + dk
					if i2 >= 0 and i2 < nx and k2 >= 0 and k2 < nz and di * di + dk * dk <= 16 then
						mask[k2 * nx + i2 + 1] = true
					end
				end
			end
		end
	end
	for idx in mask do
		local i, k = (idx - 1) % nx, (idx - 1) // nx
		local x, z = grid.originX + i * cell, grid.originZ + k * cell
		local _, v = frameUV(frame, x, z)
		local kept = v < 300
		for _, poly in keep do
			kept = kept or inPolygon(poly, x, z)
		end
		if kept then
			mask[idx] = nil
		end
	end
	-- cada celda del cauce toma la media del suelo de fuera del cauce en 12 celdas a la redonda
	local R = 12
	local new = {}
	for idx in mask do
		local i, k = (idx - 1) % nx, (idx - 1) // nx
		local sum, n = 0, 0
		for dk = -R, R, 2 do
			for di = -R, R, 2 do
				local i2, k2 = i + di, k + dk
				if i2 >= 0 and i2 < nx and k2 >= 0 and k2 < nz then
					local j = k2 * nx + i2 + 1
					if not mask[j] and hs[j] >= 0 then
						sum += hs[j]
						n += 1
					end
				end
			end
		end
		new[idx] = if n > 0 then sum / n else math.max(hs[idx], 3)
	end
	for idx, h in new do
		hs[idx] = math.max(h, 3)
	end
end

-- Zonas de edificios casi llanas (Caleb, 2026-12-27): el relieve se cambia por una versión muy
-- suavizada, con la mitad de desnivel y un 15 % de las ondulaciones, y se funde con el original
-- en 500 studs alrededor. El mar y la playa no se tocan.
local function flattenZones(grid: Grid, rects: { { number } }, frame: Frame)
	local nx, nz, cell, hs = grid.nx, grid.nz, grid.cell, grid.heights
	local land = table.create(nx * nz)
	for j = 1, nx * nz do
		land[j] = math.max(hs[j], 2)
	end
	local b = land
	for _ = 1, 3 do
		b = boxBlur(b, nx, nz, 16)
	end
	local FADE, BASE, KEEP_RELIEF, KEEP_WAVES = 500, 8, 0.55, 0.15
	for k = 0, nz - 1 do
		for i = 0, nx - 1 do
			local idx = k * nx + i + 1
			local h = hs[idx]
			if h < 0 then
				continue
			end
			local u, v = frameUV(frame, grid.originX + i * cell, grid.originZ + k * cell)
			local w = 0
			for _, r in rects do
				local out = math.max(
					r[1] * MAP_SCALE - u,
					u - r[3] * MAP_SCALE,
					r[2] * MAP_SCALE - v,
					v - r[4] * MAP_SCALE,
					0
				)
				local t = math.clamp(1 - out / FADE, 0, 1)
				w = math.max(w, t * t * (3 - 2 * t))
			end
			local s = math.clamp((v - 450) / 400, 0, 1) -- la playa queda como estaba
			w *= s * s * (3 - 2 * s)
			if w > 0 then
				local target = BASE + (b[idx] - BASE) * KEEP_RELIEF + (h - b[idx]) * KEEP_WAVES
				hs[idx] = h + (target - h) * w
			end
		end
	end
end

-- Edificios de la playa (Caleb, 2026-12-27: "los edificios flotan"): bajo cada huella de la Memoria
-- el terreno queda LLANO a la altura media de la huella, con un borde suave. Así cualquier edificio
-- nuevo que entre en la Memoria se apoya entero en el suelo. rects = {u0, v0, u1, v1} en studs.
local PAD_MARGIN, PAD_FADE = 8, 48
local function flattenPads(grid: Grid, rects: { { number } }, frame: Frame, margin: number?, fade: number?)
	local padMargin, padFade = margin or PAD_MARGIN, fade or PAD_FADE
	local nx, nz, cell, hs = grid.nx, grid.nz, grid.cell, grid.heights
	-- 1. altura objetivo de cada huella: media del terreno dentro
	local targets = table.create(#rects, 0)
	local cellsOf: { { number } } = {}
	for n, r in rects do
		-- caja en el mundo que contiene la huella con su borde (las esquinas del rectángulo u/v)
		local m = padMargin + padFade
		local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
		for _, c in
			{ { r[1] - m, r[2] - m }, { r[3] + m, r[2] - m }, { r[1] - m, r[4] + m }, { r[3] + m, r[4] + m } }
		do
			local x = frame.o[1] * MAP_SCALE + c[1] * frame.u[1] + c[2] * frame.v[1]
			local z = frame.o[2] * MAP_SCALE + c[1] * frame.u[2] + c[2] * frame.v[2]
			minX, maxX, minZ, maxZ =
				math.min(minX, x), math.max(maxX, x), math.min(minZ, z), math.max(maxZ, z)
		end
		local list = {}
		local sum, cnt = 0, 0
		for k = math.max(0, math.floor((minZ - grid.originZ) / cell)), math.min(nz - 1, math.ceil((maxZ - grid.originZ) / cell)) do
			for i = math.max(0, math.floor((minX - grid.originX) / cell)), math.min(nx - 1, math.ceil((maxX - grid.originX) / cell)) do
				local idx = k * nx + i + 1
				table.insert(list, idx)
				local u, v = frameUV(frame, grid.originX + i * cell, grid.originZ + k * cell)
				if u >= r[1] and u <= r[3] and v >= r[2] and v <= r[4] and hs[idx] >= 0 then
					sum += hs[idx]
					cnt += 1
				end
			end
		end
		targets[n] = if cnt > 0 then sum / cnt else heightAt(grid, (minX + maxX) / 2, (minZ + maxZ) / 2)
		cellsOf[n] = list
	end
	-- 2. cada celda toma la huella que más pesa (la más cercana): sin escalones entre vecinas
	local best: { [number]: { number } } = {}
	for n, r in rects do
		for _, idx in cellsOf[n] do
			local i, k = (idx - 1) % nx, (idx - 1) // nx
			local u, v = frameUV(frame, grid.originX + i * cell, grid.originZ + k * cell)
			local out = math.max(
				r[1] - padMargin - u,
				u - r[3] - padMargin,
				r[2] - padMargin - v,
				v - r[4] - padMargin,
				0
			)
			local t = math.clamp(1 - out / padFade, 0, 1)
			local w = t * t * (3 - 2 * t)
			local b = best[idx]
			if w > 0 and (not b or w > b[1]) then
				best[idx] = { w, targets[n] }
			end
		end
	end
	for idx, b in best do
		if hs[idx] >= 0 then
			hs[idx] += (b[2] - hs[idx]) * b[1]
		end
	end
end

-- Hunde el terreno dentro de los polígonos de agua interior (puertos deportivos, lagos).
-- Parte los tramos largos de calle donde el relieve se curva, para que la calzada siga el suelo
-- y dos calles que se cruzan queden a la misma altura (antes un tramo recto de ~90 studs
-- quedaba hasta 10 studs por encima o por debajo de la calle que lo cruzaba).
local function densifyRoads(grid: Grid, streets: Streets)
	local function split(out: { number }, ax: number, az: number, bx: number, bz: number, depth: number)
		local mx, mz = (ax + bx) / 2, (az + bz) / 2
		local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
		local bend = math.abs(heightAt(grid, mx, mz) - (heightAt(grid, ax, az) + heightAt(grid, bx, bz)) / 2)
		if depth < 4 and len > 14 and bend > 0.4 then
			split(out, ax, az, mx, mz, depth + 1)
			split(out, mx, mz, bx, bz, depth + 1)
		else
			table.insert(out, bx)
			table.insert(out, bz)
		end
	end
	for _, road in streets.roads do
		if road.b then
			continue
		end
		local p = road.p
		local out = { p[1], p[2] }
		for j = 3, #p - 1, 2 do
			split(out, p[j - 2], p[j - 1], p[j], p[j + 1], 0)
		end
		road.p = out
	end
end

local function carveWater(grid: Grid, polygons: { { number } })
	for _, poly in polygons do
		local n = #poly // 2
		local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
		for j = 1, n do
			local x, z = poly[2 * j - 1], poly[2 * j]
			minX, maxX = math.min(minX, x), math.max(maxX, x)
			minZ, maxZ = math.min(minZ, z), math.max(maxZ, z)
		end
		local i0 = math.max(0, math.floor((minX - grid.originX) / grid.cell))
		local i1 = math.min(grid.nx - 1, math.ceil((maxX - grid.originX) / grid.cell))
		local k0 = math.max(0, math.floor((minZ - grid.originZ) / grid.cell))
		local k1 = math.min(grid.nz - 1, math.ceil((maxZ - grid.originZ) / grid.cell))
		for k = k0, k1 do
			local z = grid.originZ + k * grid.cell
			for i = i0, i1 do
				local x = grid.originX + i * grid.cell
				-- punto dentro del polígono (regla par-impar)
				local inside = false
				local px, pz = poly[2 * n - 1], poly[2 * n]
				for j = 1, n do
					local qx, qz = poly[2 * j - 1], poly[2 * j]
					if (qz > z) ~= (pz > z) and x < (px - qx) * (z - qz) / (pz - qz) + qx then
						inside = not inside
					end
					px, pz = qx, qz
				end
				if inside then
					local index = k * grid.nx + i + 1
					grid.heights[index] = math.min(grid.heights[index], -WATER_DEPTH)
				end
			end
		end
	end
end

-- Westside: distancia longitudinal desde el extremo NO hacia la marina.
-- Los anchos son distancias de la inundación en cuatro direcciones, no el ancho
-- perpendicular de arena. Atenuar frente al balcón y volver al perfil original
-- antes de la bocana. Las transiciones suaves evitan escalones entre zonas.
local ORIGINAL_WIDTH = 280
local MAX_WIDTH = 590
local SHORE_FADE = 90

local function blend(distance: number, start: number, finish: number): number
	local t = math.clamp((distance - start) / (finish - start), 0, 1)
	return t * t * (3 - 2 * t)
end

local function beachWidth(x: number, z: number): number
	local along = (x + 3800) * 0.63 + (z + 2800) * 0.7766
	local offshore = (z + 2800) * 0.63 - (x + 3800) * 0.7766
	local urban = blend(along, 0, 850) * (1 - blend(along, 5550, 6450))
	local balcony = blend(along, 850, 1350) * (1 - blend(along, 2140, 2900))
	-- No prolongar bancos de arena aislados en el límite oeste de la malla.
	local coast = urban * (1 - blend(offshore, 530, 700))
	return ORIGINAL_WIDTH + coast * (MAX_WIDTH - ORIGINAL_WIDTH - 230 * balcony)
end

local function widenBeach(grid: Grid): { Vector3 }
	local nx, nz, cell, hs = grid.nx, grid.nz, grid.cell, grid.heights
	local maxD = math.ceil((MAX_WIDTH + SHORE_FADE) / cell)
	local dist: { [number]: number } = {}
	local queue, head = {}, 1
	for k = 0, nz - 1 do
		for i = 0, nx - 1 do
			local idx = k * nx + i + 1
			if hs[idx] >= 0 then
				for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					local i2, k2 = i + o[1], k + o[2]
					if i2 >= 0 and i2 < nx and k2 >= 0 and k2 < nz then
						local j = k2 * nx + i2 + 1
						if hs[j] < 0 and not dist[j] then
							dist[j] = 1
							table.insert(queue, j)
						end
					end
				end
			end
		end
	end
	while head <= #queue do
		local j = queue[head]
		head += 1
		local d = dist[j]
		if d < maxD then
			local i, k = (j - 1) % nx, (j - 1) // nx
			for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				local i2, k2 = i + o[1], k + o[2]
				if i2 >= 0 and i2 < nx and k2 >= 0 and k2 < nz then
					local j2 = k2 * nx + i2 + 1
					if hs[j2] < 0 and not dist[j2] then
						dist[j2] = d + 1
						table.insert(queue, j2)
					end
				end
			end
		end
	end
	local function water(x: number, z: number): boolean
		local i = math.floor((x - grid.originX) / cell + 0.5)
		local k = math.floor((z - grid.originZ) / cell + 0.5)
		if i < 0 or i >= nx or k < 0 or k >= nz then
			return true
		end
		return hs[k * nx + i + 1] < 0
	end
	local function open(x: number, z: number): boolean
		for _, a in { 180, 145, 215 } do
			local dx, dz = math.cos(math.rad(a)), math.sin(math.rad(a))
			for r = cell, 650, cell do
				if not water(x + dx * r, z + dz * r) then
					return false
				end
			end
		end
		return true
	end
	local raised = {}
	local sand = {}
	for j, d in dist do
		local i, k = (j - 1) % nx, (j - 1) // nx
		local x, z = grid.originX + i * cell, grid.originZ + k * cell
		local m = d * cell
		local width = beachWidth(x, z)
		-- En los vóxeles de 4 studs, el fondo somero aún aflora como arena.
		-- Acortar la transición solo donde se amplió la costa.
		local fade = SHORE_FADE - 45 * blend(width, ORIGINAL_WIDTH, 360)
		if d <= math.ceil((width + fade) / cell) and open(x, z) then
			local h = if m <= width
				then 3.5 - 3.0 * m / width
				else 0.5 - 4.5 * math.min(1, (m - width) / fade)
			table.insert(raised, { j, h })
			if m <= width - 20 then
				table.insert(sand, Vector3.new(x, h, z))
			end
		end
	end
	for _, r in raised do
		hs[r[1]] = math.max(hs[r[1]], r[2])
	end
	return sand
end

-- Texturas propias del terreno (arena de playa, mojada, césped, pradera, tierra): necesitan el
-- paso de Studio (TexturePack). Hasta entonces false: sin franja mojada y con los colores viejos.
local OWN_TERRAIN_TEXTURES = true

local function surfaceMaterial(grid: Grid, x: number, z: number, h: number): Enum.Material
	if h < 6 then
		-- franja de arena mojada junto al agua (Mud = "LaCity Wet Sand"), con borde irregular
		if OWN_TERRAIN_TEXTURES and h < 0.55 + 0.3 * math.noise(x / 40, z / 40, 3.3) then
			return Enum.Material.Mud
		end
		return Enum.Material.Sand
	end
	local dx = heightAt(grid, x + VOXEL, z) - heightAt(grid, x - VOXEL, z)
	local dz = heightAt(grid, x, z + VOXEL) - heightAt(grid, x, z - VOXEL)
	local slope = math.sqrt(dx * dx + dz * dz) / (2 * VOXEL)
	if slope > 1.0 then
		return Enum.Material.Rock
	elseif slope > 0.55 then
		return Enum.Material.Ground
	end
	-- manchas grandes de tierra seca y de hierba más verde para que el césped no sea un color
	-- liso hasta el horizonte (ruido fijo: el mapa sale igual en cada servidor)
	-- Zonas (Caleb, 2026-12-27): Grass = césped de barrio, LeafyGrass = pradera con hierba 3D y
	-- flores (colinas altas y manchas grandes), Ground = tierra rojiza de colina.
	local n = math.noise(x / 220, z / 220, 0.37) + 0.45 * math.noise(x / 55, z / 55, 7.1)
	if n > 0.38 then
		return Enum.Material.Ground
	elseif n < -0.18 or h > 120 + 30 * math.noise(x / 300, z / 300, 1.9) then
		return Enum.Material.LeafyGrass
	end
	return Enum.Material.Grass
end

local function buildTerrain(grid: Grid)
	local terrain = workspace.Terrain
	local x0 = math.ceil(grid.originX / VOXEL) * VOXEL
	local z0 = math.ceil(grid.originZ / VOXEL) * VOXEL
	local x1 = math.floor((grid.originX + (grid.nx - 1) * grid.cell) / VOXEL) * VOXEL
	local z1 = math.floor((grid.originZ + (grid.nz - 1) * grid.cell) / VOXEL) * VOXEL

	for cz = z0, z1 - 1, CHUNK * VOXEL do
		progress(0.1 + 0.5 * (cz - z0) / math.max(1, z1 - z0))
		for cx = x0, x1 - 1, CHUNK * VOXEL do
			maybeYield()
			local w = math.min(CHUNK, (x1 - cx) // VOXEL)
			local d = math.min(CHUNK, (z1 - cz) // VOXEL)

			local tops, mats = table.create(w), table.create(w)
			local lo, hi = math.huge, -math.huge
			for i = 1, w do
				tops[i], mats[i] = table.create(d), table.create(d)
				local x = cx + (i - 0.5) * VOXEL
				for k = 1, d do
					local z = cz + (k - 0.5) * VOXEL
					local h = heightAt(grid, x, z)
					tops[i][k] = h
					mats[i][k] = surfaceMaterial(grid, x, z, h)
					lo, hi = math.min(lo, h), math.max(hi, h)
				end
			end

			local y0 = math.floor((lo - SKIN) / VOXEL) * VOXEL
			local y1 = math.ceil(math.max(hi, SEA_LEVEL) / VOXEL) * VOXEL + VOXEL
			local layers = (y1 - y0) // VOXEL

			local materials, occupancy = table.create(w), table.create(w)
			for i = 1, w do
				local mx, ox = table.create(layers), table.create(layers)
				materials[i], occupancy[i] = mx, ox
				for l = 1, layers do
					local bottom = y0 + (l - 1) * VOXEL
					local my, oy = table.create(d), table.create(d)
					mx[l], ox[l] = my, oy
					for k = 1, d do
						local ground = math.clamp((tops[i][k] - bottom) / VOXEL, 0, 1)
						if ground > 0 then
							my[k], oy[k] = mats[i][k], ground
						elseif bottom < SEA_LEVEL then
							my[k], oy[k] = Enum.Material.Water, math.clamp((SEA_LEVEL - bottom) / VOXEL, 0, 1)
						else
							my[k], oy[k] = Enum.Material.Air, 0
						end
					end
				end
			end

			local region =
				Region3.new(Vector3.new(cx, y0, cz), Vector3.new(cx + w * VOXEL, y1, cz + d * VOXEL))
			terrain:WriteVoxels(region, VOXEL, materials, occupancy)
			maybeYield()
		end
	end
end

local function cellFor(city: Model, x: number, z: number): Model
	local name = ("Cell_%d_%d"):format(x // CELL_SIZE, z // CELL_SIZE)
	local cell = city:FindFirstChild(name) :: Model?
	if not cell then
		local newCell = Instance.new("Model")
		newCell.Name = name
		newCell.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		newCell.Parent = city
		cell = newCell
	end
	return cell :: Model
end

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	return part
end

-- Tablero de puente o calle sobre el agua: una Part entre dos puntos.
local function deck(city: Model, a: Vector3, b: Vector3, width: number)
	local length = (b - a).Magnitude
	if length < 0.1 then
		return
	end
	local mid = (a + b) / 2
	local props = {
		Name = "Bridge",
		Size = Vector3.new(width, 2, length + width * 0.5),
		CFrame = CFrame.lookAt(mid, b) * CFrame.new(0, -1, 0),
		Color = COLORS.bridge,
		Material = Enum.Material.Concrete,
		Parent = cellFor(city, mid.X, mid.Z),
	}
	if MapService.layout == "reforma" then
		-- reforma: tableros con el mismo asfalto gris que las calles
		local style = AsphaltConfig.Styles.fresh
		props.Material = Enum.Material.Asphalt
		if game:GetService("MaterialService"):FindFirstChild(style.variant) then
			props.MaterialVariant = style.variant
			props.Color = style.color
		else
			props.Color = Color3.fromRGB(52, 52, 55)
		end
	end
	makePart(props)
end

-- Puentes: tablero recto entre sus dos extremos, a la altura de la rasante.
local VERGE = 12
local SURFACE_T = 2 -- grosor de la calzada continua

local function buildBridges(city: Model, graded: RoadGraph.Graded, streets: Streets, grid: Grid?)
	-- Reforma: autopista elevada (road.e = altura sobre el suelo, en datos) y rampas (road.ramp =
	-- "a" o "b": el extremo que se apoya en el tablero). El resto, puentes normales.
	local decks: { Vector3 } = {}
	local function smoothstep(t: number): number
		t = math.clamp(t, 0, 1)
		return t * t * (3 - 2 * t)
	end
	local function ground(x: number, z: number): number
		local sum = 0
		for _, o in { { 0, 0 }, { 60, 0 }, { -60, 0 }, { 0, 60 }, { 0, -60 } } do
			sum += heightAt(grid, x + o[1], z + o[2])
		end
		return math.max(sum / 5, SEA_LEVEL)
	end
	local function pillarsAndWalls(pts: { Vector3 }, width: number)
		local since = 0
		for j = 2, #pts do
			local a, b = pts[j - 1], pts[j]
			local len = (b - a).Magnitude
			if len < 0.1 then
				continue
			end
			local cf = CFrame.lookAt((a + b) / 2, b)
			for _, side in { -1, 1 } do
				makePart({
					Name = "Barrera",
					Size = Vector3.new(1.4, 3.2, len + 1),
					CFrame = cf * CFrame.new(side * (width / 2 - 0.7), 1.6, 0),
					Color = Color3.fromRGB(196, 194, 188),
					Material = Enum.Material.Concrete,
					Parent = cellFor(city, cf.Position.X, cf.Position.Z),
				})
			end
			since += len
			if since >= 140 then
				since = 0
				local g = heightAt(grid, b.X, b.Z)
				local h = b.Y - 2 - g
				if h > 6 then
					makePart({
						Name = "Pilar",
						Size = Vector3.new(14, h + 4, 10),
						CFrame = CFrame.new(b.X, g - 2 + (h + 4) / 2, b.Z),
						Color = Color3.fromRGB(176, 172, 164),
						Material = Enum.Material.Concrete,
						Parent = cellFor(city, b.X, b.Z),
					})
				end
			end
		end
	end
	local function run(road: any, ends: { number }, pass: number)
		local p = road.p
		local count = #p // 2
		local dist = { 0 }
		for j = 2, count do
			dist[j] = dist[j - 1]
				+ math.sqrt((p[2 * j - 1] - p[2 * j - 3]) ^ 2 + (p[2 * j] - p[2 * j - 2]) ^ 2)
		end
		local total = dist[count]
		local ys = {}
		if road.e then
			if pass ~= 1 then
				return
			end
			local lift = road.e * MAP_SCALE
			for j = 1, count do
				local t = if total > 0 then dist[j] / total else 0
				local base = math.max(ground(p[2 * j - 1], p[2 * j]), ends[1] + (ends[2] - ends[1]) * t)
				local up = smoothstep(math.min(dist[j], total - dist[j]) / 420)
				ys[j] = base + lift * up
			end
			-- suavizado: la rasante del tablero no sigue cada bache del terreno
			for _ = 1, 4 do
				local copy = table.clone(ys)
				for j = 2, count - 1 do
					ys[j] = (copy[j - 1] + copy[j] * 2 + copy[j + 1]) / 4
				end
			end
		elseif road.ramp then
			if pass ~= 2 then
				return
			end
			local k = if road.ramp == "a" then 1 else count
			local at = Vector3.new(p[2 * k - 1], 0, p[2 * k])
			local deckY, best = nil, math.huge
			for _, d in decks do
				local dd = (Vector3.new(d.X, 0, d.Z) - at).Magnitude
				if dd < best then
					best, deckY = dd, d.Y
				end
			end
			for j = 1, count do
				local t = if total > 0 then dist[j] / total else 0
				local groundY = ends[1] + (ends[2] - ends[1]) * t
				local w = if road.ramp == "a" then 1 - t else t
				ys[j] = if deckY
					then groundY + (deckY - ROAD_TOP - groundY) * smoothstep(w * 1.15)
					else groundY
			end
		else
			if pass ~= 1 then
				return
			end
			for j = 1, count do
				local t = if total > 0 then dist[j] / total else 0
				ys[j] = ends[1] + (ends[2] - ends[1]) * t
			end
		end
		local pts = {}
		for j = 1, count do
			pts[j] = Vector3.new(p[2 * j - 1], ys[j] + ROAD_TOP, p[2 * j])
			if road.e then
				table.insert(decks, pts[j])
			end
		end
		for j = 2, count do
			deck(city, pts[j - 1], pts[j], road.w)
		end
		if road.e or road.ramp then
			pillarsAndWalls(pts, road.w)
		end
	end
	for pass = 1, 2 do
		for i, ends in graded.bridges do
			run(streets.roads[i], ends, pass)
		end
	end
end

-- franja de césped (pieza) junto a la calle: su parte de arriba queda en cf
local function verge(parent: Instance, cf: CFrame, width: number, length: number)
	makePart({
		Name = "Verge",
		Size = Vector3.new(width, 6, length),
		CFrame = cf * CFrame.new(0, -3, 0),
		Color = workspace.Terrain:GetMaterialColor(Enum.Material.Grass),
		Material = Enum.Material.Grass,
		Parent = parent,
	})
end

-- Triángulo sólido con su cara de arriba exactamente en a, b, c (dos cuñas).
local function triangle(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	thick: number,
	props: { [string]: any }
)
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	if ac:Cross(ab).Magnitude < 1e-4 then
		return
	end
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	local down = if right.Y > 0 then -right * thick / 2 else right * thick / 2
	for k = 1, 2 do
		local w = Instance.new("WedgePart")
		w.Anchored = true
		w.TopSurface = Enum.SurfaceType.Smooth
		w.BottomSurface = Enum.SurfaceType.Smooth
		for key, value in props do
			(w :: any)[key] = value
		end
		if k == 1 then
			w.Size = Vector3.new(thick, height, math.abs(ab:Dot(back)))
			w.CFrame = CFrame.fromMatrix((a + b) / 2 + down, right, up, back)
		else
			w.Size = Vector3.new(thick, height, math.abs(ac:Dot(back)))
			w.CFrame = CFrame.fromMatrix((a + c) / 2 + down, -right, up, -back)
		end
		w.Parent = parent
	end
end

-- Cuadrilátero L0, R0, R1, L1 con su cara de arriba en esos puntos: una pieza si es rectángulo,
-- si no, dos triángulos. Vecinos que comparten vértices encajan sin huecos.
local function quad(parent: Instance, q: { Vector3 }, thick: number, props: { [string]: any })
	local L0, R0, R1, L1 = q[1], q[2], q[3], q[4]
	local across, along = R0 - L0, L1 - L0
	local rect = (across - (R1 - L1)).Magnitude < 0.05
		and along.Magnitude > 0.05
		and math.abs(across.Unit:Dot(along.Unit)) < 0.002
	if rect then
		local x, f = across.Unit, along.Unit
		local up = x:Cross(f)
		if up.Y < 0 then
			x = -x
			up = -up
		end
		local center = (L0 + R0 + R1 + L1) / 4
		local part = makePart(props)
		part.Size = Vector3.new(across.Magnitude, thick, along.Magnitude)
		part.CFrame = CFrame.fromMatrix(center - up * thick / 2, x, up)
		part.Parent = parent
		return
	end
	triangle(parent, L0, R0, R1, thick, props)
	triangle(parent, L0, R1, L1, thick, props)
end

-- Edificios especiales de la tienda (banco, joyería...): cada uno busca, cerca de su barrio,
-- un sitio llano sin calles encima; los edificios del mapa que caen ahí no se construyen.
local SPECIALS = {
	{ kind = "special:bank", poi = "centro" },
	{ kind = "special:jewelry", poi = "centro" },
	{ kind = "special:gas", poi = "paseo" },
	{ kind = "special:dealer", poi = "marina" },
	{ kind = "special:police", poi = "centro" },
	{ kind = "special:mansion", poi = "mirador" },
	{ kind = "special:mansion", poi = "mirador" },
	{ kind = "special:mansion", poi = "mirador" },
}

type Site = { kind: string, pos: Vector3, radius: number, yaw: number }

local function poiPos(streets: Streets, id: string): Vector3?
	for _, poi in streets.pois or {} do
		if poi.id == id then
			return Vector3.new(poi.p[1], 0, poi.p[2])
		end
	end
	return nil
end

-- Índice espacial de tramos de calle para saber rápido si algo pisa una calzada.
local INDEX_CELL = 128
type RoadIndex = { [number]: { { number } } } -- celda -> { ax, az, bx, bz, halfWidth, roadId }
local roadIndexCache: { [Streets]: RoadIndex } = {}

local function roadIndex(streets: Streets): RoadIndex
	local cached = roadIndexCache[streets]
	if cached then
		return cached
	end
	local index: RoadIndex = {}
	for id, road in streets.roads do
		local p = road.p
		for j = 2, #p // 2 do
			local ax, az, bx, bz = p[2 * j - 3], p[2 * j - 2], p[2 * j - 1], p[2 * j]
			local seg = { ax, az, bx, bz, road.w / 2, id }
			local pad = road.w / 2
			for cx = (math.min(ax, bx) - pad) // INDEX_CELL, (math.max(ax, bx) + pad) // INDEX_CELL do
				for cz = (math.min(az, bz) - pad) // INDEX_CELL, (math.max(az, bz) + pad) // INDEX_CELL do
					local k = cx * 65536 + cz
					local list = index[k]
					if not list then
						list = {}
						index[k] = list
					end
					table.insert(list, seg)
				end
			end
		end
	end
	roadIndexCache[streets] = index
	return index
end

-- distancia de un punto al borde de la calzada más cercana (negativa = dentro de la calle).
-- Solo mira hasta ~1 celda de distancia; más lejos devuelve INDEX_CELL.
local function roadClearance(streets: Streets, x: number, z: number, ignoreRoad: number?): (number, number?)
	local index = roadIndex(streets)
	local best, bestRoad = INDEX_CELL, nil
	local gx, gz = x // INDEX_CELL, z // INDEX_CELL
	for cx = gx - 1, gx + 1 do
		for cz = gz - 1, gz + 1 do
			for _, seg in index[cx * 65536 + cz] or {} do
				if seg[6] == ignoreRoad then
					continue
				end
				local ax, az, dx, dz = seg[1], seg[2], seg[3] - seg[1], seg[4] - seg[2]
				local len2 = dx * dx + dz * dz
				local t = if len2 > 0 then math.clamp(((x - ax) * dx + (z - az) * dz) / len2, 0, 1) else 0
				local d = math.sqrt((x - ax - dx * t) ^ 2 + (z - az - dz * t) ^ 2) - seg[5]
				if d < best then
					best, bestRoad = d, seg[6]
				end
			end
		end
	end
	return best, bestRoad
end

local function findSites(grid: Grid?, streets: Streets): { Site }
	local sites: { Site } = {}
	for _, sp in SPECIALS do
		local size = LibraryService.size(sp.kind)
		local center = poiPos(streets, sp.poi)
		if not size or not center then
			continue
		end
		local radius = math.max(size.X, size.Z) / 2 + 6
		local found = false
		for r = 0, 900, 45 do
			for k = 0, 15 do
				local ang = k * math.pi / 8
				local x, z = center.X + math.cos(ang) * r, center.Z + math.sin(ang) * r
				local y = heightAt(grid, x, z)
				if y < 3 then
					continue
				end
				local flat = true
				for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
					if math.abs(heightAt(grid, x + o[1] * radius, z + o[2] * radius) - y) > 10 then
						flat = false
					end
				end
				local free = flat and roadClearance(streets, x, z) > math.min(radius * 0.75, INDEX_CELL - 1)
				for _, other in sites do
					if
						(Vector3.new(x, 0, z) - Vector3.new(other.pos.X, 0, other.pos.Z)).Magnitude
						< radius + other.radius
					then
						free = false
					end
				end
				if free then
					table.insert(
						sites,
						{ kind = sp.kind, pos = Vector3.new(x, y, z), radius = radius, yaw = 0 }
					)
					found = true
					break
				end
				if r == 0 then
					break
				end
			end
			if found then
				break
			end
		end
		if not found then
			warn("[MapService] sin sitio para " .. sp.kind)
		end
	end
	return sites
end

local function buildSpecials(city: Model, grid: Grid?, sites: { Site })
	for _, site in sites do
		local model = LibraryService.get(site.kind)
		if not model then
			continue
		end
		model:PivotTo(CFrame.new(site.pos) * CFrame.Angles(0, site.yaw, 0))
		-- el pivote de algunos modelos no está en la base: se apoya por su caja real
		local cf, size = model:GetBoundingBox()
		local ground = site.pos.Y
		for _, o in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 }, { 0, 0 } } do
			local x, z = cf.X + o[1] * size.X / 2, cf.Z + o[2] * size.Z / 2
			ground = math.max(ground, heightAt(grid, x, z))
		end
		local floor = ground + 1
		model:PivotTo(model:GetPivot() + Vector3.new(0, floor - (cf.Y - size.Y / 2), 0))
		cf, size = model:GetBoundingBox()
		-- sin césped ni lomas dentro: se vacía el terreno de la caja y se pone una explanada debajo
		local flat = CFrame.new(cf.X, floor, cf.Z) * (cf - cf.Position)
		workspace.Terrain:FillBlock(
			flat * CFrame.new(0, size.Y / 2 + 2, 0),
			Vector3.new(size.X + 8, size.Y + 4, size.Z + 8),
			Enum.Material.Air
		)
		local depth = floor - site.pos.Y + 14
		makePart({
			Name = "Plaza",
			Size = Vector3.new(size.X + 12, depth, size.Z + 12),
			CFrame = flat * CFrame.new(0, -depth / 2 + 0.01, 0),
			Color = Color3.fromRGB(180, 176, 168),
			Material = Enum.Material.Pavement,
			Parent = cellFor(city, cf.X, cf.Z),
		})
		model.Name = site.kind:sub(9)
		model:SetAttribute("Special", site.kind:sub(9))
		CollectionService:AddTag(model, "Special")
		model.Parent = city
	end
end

-- Playa: sombrillas y torres de salvavidas en la arena cerca del paseo y el muelle
local function buildMarina(city: Model, grid: Grid?, streets: Streets, sites: { Site })
	local center = poiPos(streets, "marina")
	if not grid or not center or not LibraryService.size("yacht") then
		return
	end
	local rng = Random.new(9)
	local placed: { Vector3 } = {}
	for r = 60, 900, 40 do
		for k = 0, 11 do
			if #placed >= 10 then
				return
			end
			local ang = k * math.pi / 6 + r
			local x, z = center.X + math.cos(ang) * r, center.Z + math.sin(ang) * r
			-- agua profunda alrededor (el casco no toca tierra)
			local deep = heightAt(grid, x, z) < -2
				and heightAt(grid, x + 40, z) < -1
				and heightAt(grid, x - 40, z) < -1
				and heightAt(grid, x, z + 40) < -1
				and heightAt(grid, x, z - 40) < -1
			local pos = Vector3.new(x, SEA_LEVEL - 2, z)
			for _, q in placed do
				if (q - pos).Magnitude < 90 then
					deep = false
				end
			end
			for _, site in sites do
				if (Vector3.new(site.pos.X, pos.Y, site.pos.Z) - pos).Magnitude < site.radius + 60 then
					deep = false
				end
			end
			if deep then
				local yacht = LibraryService.prop("yacht", rng:NextNumber(30, 40), rng)
				if yacht then
					yacht:PivotTo(CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
					yacht.Parent = cellFor(city, x, z)
					table.insert(placed, pos)
				end
			end
		end
	end
end

local function buildBeach(city: Model, grid: Grid?, streets: Streets, sand: { Vector3 })
	if not grid or not LibraryService.size("umbrella") then
		return
	end
	-- sombrillas y torres de socorrista repartidas por la arena ancha (widenBeach)
	local rng = Random.new(5)
	local umbrellas, towers = 0, 0
	-- Mantener el presupuesto de intentos de la playa original al crecer la arena.
	local chance = math.min(0.12, 390 / math.max(1, #sand))
	for k, p in sand do
		if k % 200 == 0 then
			maybeYield()
		end
		if umbrellas >= 220 or rng:NextNumber() > chance or roadClearance(streets, p.X, p.Z) < 30 then
			continue
		end
		local y = heightAt(grid, p.X, p.Z)
		local kind = if towers < 12 and rng:NextNumber() < 0.06 then "lifeguard" else "umbrella"
		local m = LibraryService.prop(kind, if kind == "lifeguard" then 30 else 12, rng)
		if m then
			m:PivotTo(CFrame.new(p.X, y, p.Z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
			m.Parent = cellFor(city, p.X, p.Z)
			if kind == "lifeguard" then
				towers += 1
			else
				umbrellas += 1
			end
		end
	end
end

local function buildBuildings(city: Model, grid: Grid?, streets: Streets, sites: { Site })
	-- barrio de cada edificio = punto de interés más cercano (cambia colores y estilos)
	local AREA_OF_POI = { paseo = "venice", marina = "marina" }
	local function areaAt(x: number, z: number): string
		local best, area = math.huge, "santamonica"
		for _, poi in streets.pois or {} do
			local d = (poi.p[1] - x) ^ 2 + (poi.p[2] - z) ^ 2
			if d < best then
				best, area = d, AREA_OF_POI[poi.id] or "santamonica"
			end
		end
		return area
	end
	for n, b in streets.buildings do
		local cx, cz, sx, sz, rot, h = b[1], b[2], b[3], b[4], b[5], b[6]
		local taken = false
		for _, site in sites do
			if
				(Vector3.new(cx, 0, cz) - Vector3.new(site.pos.X, 0, site.pos.Z)).Magnitude
				< site.radius + math.max(sx, sz) / 2
			then
				taken = true
			end
		end
		-- tras comprimir el mapa, algunos solares pisan la calzada: esos no se construyen
		if taken or roadClearance(streets, cx, cz) < math.min(sx, sz) / 2 then
			continue
		end
		local angle = math.rad(-rot)
		local c, s = math.cos(angle), math.sin(angle)
		local low, high = math.huge, -math.huge
		for _, corner in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 }, { 0, 0 } } do
			local lx, lz = corner[1] * sx / 2, corner[2] * sz / 2
			local g = heightAt(grid, cx + lx * c + lz * s, cz - lx * s + lz * c)
			low, high = math.min(low, g), math.max(high, g)
		end
		if not BUILDINGS then
			-- parcela vacía: un bordillo bajo marca el solar (el edificio se pondrá más adelante)
			local plot = Instance.new("Model")
			plot.Name = "Plot"
			plot:SetAttribute("Size", Vector3.new(sx, h, sz))
			plot:SetAttribute("Rot", rot)
			if type(b[7]) == "string" then
				plot:SetAttribute("Use", b[7])
			end
			CollectionService:AddTag(plot, "Plot")
			-- bordillo en tramos de 8 studs que siguen el suelo (en cuesta no queda un muro)
			local rotCf = CFrame.Angles(0, math.rad(-rot), 0)
			for _, e in { { 0, 1, sx }, { 0, -1, sx }, { 1, 0, sz }, { -1, 0, sz } } do
				local along = if e[1] == 0 then Vector3.xAxis else Vector3.zAxis
				local pieces = math.max(1, math.ceil(e[3] / 8))
				local len = e[3] / pieces
				for i = 1, pieces do
					local t = -e[3] / 2 + (i - 0.5) * len
					local loc = along * t + Vector3.new(e[1] * (sx - 1) / 2, 0, e[2] * (sz - 1) / 2)
					local wpos = Vector3.new(cx, 0, cz) + rotCf:VectorToWorldSpace(loc)
					local g = heightAt(grid, wpos.X, wpos.Z)
					makePart({
						Name = "PlotEdge",
						Size = if e[1] == 0
							then Vector3.new(len + 0.05, 2, 1)
							else Vector3.new(1, 2, len + 0.05),
						CFrame = CFrame.new(wpos.X, g - 0.5, wpos.Z) * rotCf,
						Color = Color3.fromRGB(170, 166, 158),
						Material = Enum.Material.Concrete,
						Parent = plot,
					})
				end
			end
			plot.Parent = cellFor(city, cx, cz)
			continue
		end
		local bottom = low - 2 -- se hunde un poco para que no flote en cuestas
		-- en cuesta, el edificio se mete en la ladera en vez de quedar sobre una losa gris alta
		high = math.min(high, low + 1.5)
		local parent = cellFor(city, cx, cz)
		-- el script de Python mide el ángulo de X hacia Z; en Roblox el giro en Y va al revés
		local base = CFrame.new(cx, high, cz) * CFrame.Angles(0, angle, 0)
		local area = areaAt(cx, cz)
		local kind = if h <= 22 and math.max(sx, sz) <= 50
			then "house"
			elseif h <= 45 then "shop"
			elseif h <= 100 then "midrise"
			else "tower"
		-- zócalo de acera (tapa el desnivel en cuestas y hace de plaza alrededor)
		makePart({
			Name = "Foundation",
			Size = Vector3.new(sx, high - bottom + 0.6, sz),
			CFrame = base * CFrame.new(0, -(high - bottom) / 2 + 0.3, 0),
			-- las casas tienen jardín; el resto, acera
			Color = if kind == "house"
				then workspace.Terrain:GetMaterialColor(Enum.Material.Grass)
				else Color3.fromRGB(175, 172, 165),
			Material = if kind == "house" then Enum.Material.Grass else Enum.Material.Pavement,
			Parent = parent,
		})
		local rng = Random.new(n)
		-- edificios de la tienda: todos los altos y unas pocas tiendas (pesan ~350 piezas cada uno)
		local tryStore = kind ~= "shop" or rng:NextNumber() < 0.4
		local fromStore = if tryStore then LibraryService.pick(kind, area, sx, sz, rng, h) else nil
		local onTop = base * CFrame.new(0, 0.6, 0)
		if fromStore then
			fromStore:PivotTo(onTop)
			fromStore.Parent = parent
		else
			Architecture.build(parent, onTop, sx, h, sz, area, n)
		end
		maybeYield()
	end
end

-- Calles: calzada lisa que sigue la rasante (RoadGraph), aceras con bordillo que se cortan en los
-- cruces, líneas (doble amarilla en el centro, discontinuas blancas entre carriles), pasos de
-- peatones y línea de detención en los cruces, y faroles, palmeras y semáforos de la tienda.
local LINED = { primary = true, secondary = true, tertiary = true, trunk = true }
local NO_SIDEWALK = { motorway = true, motorway_link = true, trunk_link = true, mountain = true }
local LAMP_EVERY = { primary = 130, secondary = 130, tertiary = 150, residential = 190, trunk = 150 }
-- pintura algo gastada: con colores puros las líneas brillaban como neón al sol
local WHITE = Color3.fromRGB(212, 212, 206)
local YELLOW = Color3.fromRGB(204, 164, 58)

-- zonas de asfalto de la reforma (Config/Asphalt.Zones): marco del boceto mientras se construye
local zoneFrame: Frame? = nil
local function zoneAt(x: number, z: number): string?
	local frame = zoneFrame
	if not frame then
		return nil
	end
	local u, v = frameUV(frame, x, z)
	u, v = u / MAP_SCALE, v / MAP_SCALE
	local Z = AsphaltConfig.Zones
	if v < Z.coastV then
		return "costero"
	end
	local c = Z.centro
	if u >= c[1] and u <= c[3] and v >= c[2] and v <= c[4] then
		return "nuevo"
	end
	return "gastado"
end

-- MaterialVariant de una lista por zona, solo si existe en MaterialService (si no, material liso)
local function zoneVariant(list: { [string]: string }, zone: string?): string
	local name = zone and list[zone]
	if name and game:GetService("MaterialService"):FindFirstChild(name) then
		return name
	end
	return ""
end

-- pinta una franja plana sobre el asfalto (no choca ni hace sombra)
local function paint(parent: Instance, cf: CFrame, sx: number, sz: number, color: Color3)
	local p = cf.Position
	local variant = zoneVariant(AsphaltConfig.PAINT, zoneAt(p.X, p.Z))
	makePart({
		Name = "Paint",
		Size = Vector3.new(sx, 0.1, sz),
		CFrame = cf * CFrame.new(0, 0.05, 0),
		Color = color,
		Material = if variant ~= "" then Enum.Material.Plastic else Enum.Material.SmoothPlastic,
		MaterialVariant = variant,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = parent,
	})
end

local GUTTER = Color3.fromRGB(150, 147, 140)

-- Asfalto por tipo de calle (Config/Asphalt): MaterialVariant compartida + tono de la pieza.
-- Si la variante no está cargada se deja vacía (manda el override "Asphalt 1" del pack) con el tono
-- antiguo, para no ver el asfalto blanco.
local function asphaltLook(style: AsphaltConfig.Style): (string, Color3)
	if game:GetService("MaterialService"):FindFirstChild(style.variant) then
		return style.variant, style.color
	end
	return "", Color3.fromRGB(52, 52, 55)
end

-- desgaste: lámina fina de asfalto con otro tono a la altura `top` sobre la calzada
-- (cada tipo a su altura para que no parpadeen al solaparse)
local function wear(
	parent: Instance,
	cf: CFrame,
	sx: number,
	sz: number,
	style: AsphaltConfig.Style,
	top: number
)
	local variant, color = asphaltLook(style)
	makePart({
		Name = "Wear",
		Size = Vector3.new(sx, 0.04, sz),
		CFrame = cf * CFrame.new(0, top - 0.02, 0),
		Color = color,
		Material = Enum.Material.Asphalt,
		MaterialVariant = variant,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = parent,
	})
end

-- capa fina sobre el asfalto con material propio (cuneta, parches)
local function detail(
	parent: Instance,
	cf: CFrame,
	sx: number,
	sz: number,
	color: Color3,
	material: Enum.Material
)
	makePart({
		Name = "Detail",
		Size = Vector3.new(sx, 0.06, sz),
		CFrame = cf * CFrame.new(0, 0.03, 0),
		Color = color,
		Material = material,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = parent,
	})
end

-- Calles como una sola superficie continua (RoadMesh): cintas de asfalto que se unen en inglete y
-- polígonos en los cruces que encajan con todas las calles que llegan. Encima: aceras con
-- bordillo, cunetas, líneas, pasos de peatones, línea de detención, faroles, palmeras y semáforos.
local function buildStreets(
	city: Model,
	mesh: RoadMesh.Mesh,
	streets: Streets,
	zone: Model?,
	preview: boolean?
)
	local terrain = workspace.Terrain
	local curb = if preview then Profiles.curb else CURB
	local function target(x: number, z: number): Model?
		if zone and math.abs(x + 1920) < 680 and math.abs(z + 1892) < 680 then
			return cellFor(zone, x, z)
		end
		if preview then
			return nil
		end
		return cellFor(city, x, z)
	end
	local rng = Random.new(77)
	local function v3(p: { number }, up: number): Vector3
		return Vector3.new(p[1], p[2] + up, p[3])
	end
	-- estilo de asfalto por calle de OSM: tipo, tramos recién asfaltados y calles junto al mar
	local ySum, yN = {}, {}
	for _, s in mesh.segs do
		ySum[s.road] = (ySum[s.road] or 0) + s.a[2] + s.b[2]
		yN[s.road] = (yN[s.road] or 0) + 2
	end
	local styleOf: { [number]: string } = {}
	local styleCount: { [string]: number } = {}
	zoneFrame = if MapService.layout == "reforma" and AsphaltConfig.ZONES then streets.frame else nil
	local function roadStyle(r: number?, x: number?, z: number?): string
		if zoneFrame then
			-- Caleb (2026-12-27): asfalto propio por zonas; autopista y ramales siempre nuevos
			local road = r and streets.roads[r]
			if road and (road.k == "motorway" or road.k == "motorway_link") then
				return "nuevo"
			end
			if not (x and z) and road then
				local n = #road.p // 2
				local m = math.max(1, n // 2)
				x, z = road.p[2 * m - 1], road.p[2 * m]
			end
			local st = (x and z and zoneAt(x, z)) or "gastado"
			if
				AsphaltConfig.Styles[st]
				and game:GetService("MaterialService"):FindFirstChild(AsphaltConfig.Styles[st].variant)
			then
				return st
			end
			return "fresh" -- texturas propias aún no cargadas: gris único de antes
		end
		if not r then
			return "secondary"
		end
		local cached = styleOf[r]
		if cached then
			return cached
		end
		if MapService.layout == "reforma" then
			-- Caleb (2026-12-22): en la reforma TODAS las calles con el mismo asfalto gris
			styleOf[r] = "fresh"
			styleCount.fresh = (styleCount.fresh or 0) + 1
			return "fresh"
		end
		local road = streets.roads[r]
		local st = AsphaltConfig.ByKind[road and road.k or ""] or "secondary"
		local y = if yN[r] then ySum[r] / yN[r] else math.huge
		if st ~= "motorway" and y < AsphaltConfig.COAST_Y then
			st = "coastal"
		elseif
			(st == "avenue" or st == "secondary")
			and Random.new(r * 7919):NextNumber() < AsphaltConfig.FRESH_SHARE
		then
			st = "fresh"
		end
		styleOf[r] = st
		styleCount[st] = (styleCount[st] or 0) + 1
		return st
	end
	local propsByStyle: { [string]: { [string]: any } } = {}
	local function roadPropsFor(st: string): { [string]: any }
		local props = propsByStyle[st]
		if not props then
			local variant, color = asphaltLook(AsphaltConfig.Styles[st])
			props =
				{ Name = "Road", Color = color, Material = Enum.Material.Asphalt, MaterialVariant = variant }
			propsByStyle[st] = props
		end
		return props
	end
	-- un cruce toma el asfalto de la calle más importante que llega a él
	local nodeStyle: { [number]: string } = {}
	for _, arm in mesh.arms do
		local st = roadStyle(arm.road)
		local cur = nodeStyle[arm.node]
		if not cur or AsphaltConfig.Rank[st] > AsphaltConfig.Rank[cur] then
			nodeStyle[arm.node] = st
		end
	end
	local walkBase =
		{ Name = "Sidewalk", Color = Color3.fromRGB(196, 192, 184), Material = Enum.Material.Concrete }
	local walkByZone: { [string]: { [string]: any } } = {}
	local function walkPropsAt(x: number, z: number): { [string]: any }
		local zn = zoneAt(x, z)
		local variant = zoneVariant(AsphaltConfig.WALK, zn)
		if variant == "" or not zn then
			return walkBase
		end
		local props = walkByZone[zn]
		if not props then
			-- la textura ya trae el tono del hormigón: color casi blanco
			props = {
				Name = "Sidewalk",
				Color = Color3.fromRGB(246, 244, 240),
				Material = Enum.Material.Concrete,
				MaterialVariant = variant,
			}
			walkByZone[zn] = props
		end
		return props
	end
	local clearOps: { () -> () } = {}

	-- 1. superficie: calzada, aceras y cruces
	for k, q in mesh.quads do
		local p = q.p
		local c = target((p[1][1] + p[3][1]) / 2, (p[1][3] + p[3][3]) / 2)
		if not c then
			continue
		end
		if q.kind == "road" then
			quad(
				c,
				{ v3(p[1], ROAD_TOP), v3(p[2], ROAD_TOP), v3(p[3], ROAD_TOP), v3(p[4], ROAD_TOP) },
				SURFACE_T,
				roadPropsFor(roadStyle(q.road, (p[1][1] + p[3][1]) / 2, (p[1][3] + p[3][3]) / 2))
			)
		elseif q.road or q.kind == "corner" then
			-- la acera no se pone si pisa la calzada de otra calle (las esquinas ya encajan en su cruce)
			local clash = false
			if q.road and not preview then
				for _, pt in { p[1], p[4], { (p[1][1] + p[3][1]) / 2, 0, (p[1][3] + p[3][3]) / 2 } } do
					if roadClearance(streets, pt[1], pt[3], q.road) < 0.5 then
						clash = true
					end
				end
			end
			if clash then
				continue
			end
			-- RoadMesh ya corta las bocas. La distancia al eje OSM original descartaba
			-- paños completos, incluso al cambiar el ancho de la calle.
			if preview and q.kind == "walk" and q.start and q.finish and q.length then
				local start, finish, total = q.start, q.finish, q.length
				local points = { start, finish }
				for _, d in { 1, 3, 15, 18, total - 18, total - 15, total - 3, total - 1 } do
					if d > start and d < finish then
						table.insert(points, d)
					end
				end
				table.sort(points)
				local function edgeAt(d: number)
					local f = (d - start) / math.max(0.001, finish - start)
					local dist = math.min(d, total - d)
					local drop = math.clamp(math.min((dist - 1) / 2, (18 - dist) / 3), 0, 1) * (curb - 0.04)
					local outer = v3(p[1], ROAD_TOP + curb):Lerp(v3(p[4], ROAD_TOP + curb), f)
					local inner = v3(p[2], ROAD_TOP + curb - drop):Lerp(v3(p[3], ROAD_TOP + curb - drop), f)
					return outer, inner
				end
				for i = 2, #points do
					if points[i] - points[i - 1] < 0.02 then
						continue
					end
					local a, b = edgeAt(points[i - 1])
					local d, e = edgeAt(points[i])
					quad(c, { a, b, e, d }, curb + SURFACE_T, walkPropsAt(a.X, a.Z))
				end
				continue
			end
			local top = ROAD_TOP + curb
			quad(
				c,
				{ v3(p[1], top), v3(p[2], top), v3(p[3], top), v3(p[4], top) },
				curb + SURFACE_T,
				walkPropsAt((p[1][1] + p[3][1]) / 2, (p[1][3] + p[3][3]) / 2)
			)
		end
		if k % 40 == 0 then
			maybeYield()
		end
	end
	for k, t in mesh.tris do
		local p = t.p
		local c = target(p[1][1], p[1][3])
		if not c then
			continue
		end
		local st = if zoneFrame
			then roadStyle(t.road, (p[1][1] + p[2][1] + p[3][1]) / 3, (p[1][3] + p[2][3] + p[3][3]) / 3)
			elseif t.node and nodeStyle[t.node] then nodeStyle[t.node]
			else roadStyle(t.road)
		triangle(c, v3(p[1], ROAD_TOP), v3(p[2], ROAD_TOP), v3(p[3], ROAD_TOP), SURFACE_T, roadPropsFor(st))
		if k % 40 == 0 then
			maybeYield()
		end
	end
	for _, j in mesh.junctions do
		local top = j.p[2] + ROAD_TOP
		table.insert(clearOps, function()
			terrain:FillCylinder(
				CFrame.new(j.p[1], top + ROAD_CLEARANCE / 2 + 0.05, j.p[3]),
				ROAD_CLEARANCE,
				j.r + SIDEWALK,
				Enum.Material.Air
			)
		end)
	end

	-- 2. detalle por tramo
	local medianRng = Random.new(144)
	local lampSide = 1
	local nextLamp: { [number]: number } = {}
	for k, s in mesh.segs do
		local road = streets.roads[s.road]
		local a, b = v3(s.a, ROAD_TOP), v3(s.b, ROAD_TOP)
		local len = (b - a).Magnitude
		if len < 0.3 then
			continue
		end
		local section = s.section
		local medianWidth = if section then section.median else MEDIAN
		local hw = (s.hwA + s.hwB) / 2
		local w = hw * 2
		local cf = CFrame.lookAt((a + b) / 2, b)
		local cell = target(cf.X, cf.Z)
		if not cell then
			continue
		end
		local dir = (b - a).Unit
		local right = cf.RightVector
		local function at(t: number, side: number, up: number): Vector3
			return a + dir * t + right * side + Vector3.new(0, up, 0)
		end
		table.insert(clearOps, function()
			terrain:FillBlock(
				cf * CFrame.new(0, ROAD_CLEARANCE / 2 + 0.05, 0),
				Vector3.new(w + 2 * s.walkWidth, ROAD_CLEARANCE, len),
				Enum.Material.Air
			)
		end)
		-- líneas (fuera de los 14 studs junto a cada extremo de la cinta, donde van los pasos)
		local setback = if preview then 20 else 14
		local l0 = math.max(0, setback - s.s0)
		local l1 = math.min(len, s.chainLen - setback - s.s0)
		if l1 - l0 > 1 then
			local la, lb = at(l0, 0, 0), at(l1, 0, 0)
			local lcf = CFrame.lookAt((la + lb) / 2, lb)
			if s.boulevard then
				makePart({
					Name = "Median",
					Size = Vector3.new(medianWidth, curb, l1 - l0 + 0.04),
					CFrame = lcf * CFrame.new(0, curb / 2, 0),
					Color = Color3.fromRGB(134, 144, 99),
					Material = Enum.Material.Grass,
					Parent = cell,
				})
				for _, side in { -1, 1 } do
					paint(
						cell,
						lcf * CFrame.new(side * (if section then hw - section.parking else PARK_EDGE), 0, 0),
						0.4,
						l1 - l0,
						WHITE
					)
					paint(cell, lcf * CFrame.new(side * (medianWidth / 2 + 0.3), 0, 0), 0.4, l1 - l0, YELLOW)
				end
				local t = math.ceil((s.s0 + l0 - 36) / 54) * 54 + 36 - s.s0
				while not preview and t < l1 and s.s0 + t < s.chainLen - 32 do
					local palm = LibraryService.prop("palm", 34, medianRng)
					if palm then
						palm:PivotTo(CFrame.new(at(t, 0, curb)))
						palm.Parent = cell
					end
					t += 54
				end
			elseif LINED[road.k] then
				paint(cell, lcf * CFrame.new(-0.7, 0, 0), 0.5, l1 - l0, YELLOW)
				paint(cell, lcf * CFrame.new(0.7, 0, 0), 0.5, l1 - l0, YELLOW)
			end
			if section and section.lanes >= 4 then
				local lane = section.lane
				local d = math.floor((s.s0 + l0) / 30) * 30 - s.s0
				while d < l1 do
					local lo, hi = math.max(l0, d), math.min(l1, d + 10)
					if hi - lo > 0.1 then
						local mid = at((lo + hi) / 2, 0, 0)
						for _, side in { -1, 1 } do
							for n = 1, section.lanes / 2 - 1 do
								paint(
									cell,
									CFrame.lookAt(mid, mid + dir)
										* CFrame.new(
											side * ((if s.boulevard then medianWidth / 2 else 0) + lane * n),
											0,
											0
										),
									0.42,
									hi - lo,
									WHITE
								)
							end
						end
					end
					d += 30
				end
			elseif not section and w >= 56 then
				local d = math.ceil((s.s0 + l0) / 30) * 30 - s.s0
				while d + 10 <= l1 do
					local mid = at(d + 5, 0, 0)
					local dcf = CFrame.lookAt(mid, mid + dir)
					for _, side in { -1, 1 } do
						paint(
							cell,
							dcf * CFrame.new(side * (if s.boulevard then DIVIDER else hw / 2), 0, 0),
							0.5,
							10,
							WHITE
						)
					end
					d += 30
				end
			end
		end
		-- cuneta junto al bordillo, o línea de borde en autopistas
		if s.walk then
			for _, side in { -1, 1 } do
				detail(
					cell,
					cf * CFrame.new(side * (hw - 1.2), 0, 0),
					2.4,
					len,
					GUTTER,
					Enum.Material.Concrete
				)
			end
		elseif road.k == "motorway" or road.k == "trunk" then
			for _, side in { -1, 1 } do
				paint(cell, cf * CFrame.new(side * (hw - 2), 0, 0), 0.6, len, WHITE)
			end
		end
		-- desgaste del asfalto (Config/Asphalt): suciedad junto al bordillo, parches y grietas selladas
		local st = roadStyle(s.road, (s.a[1] + s.b[1]) / 2, (s.a[3] + s.b[3]) / 2)
		local W = AsphaltConfig.Wear
		if len > 6 then
			local dirtW = if s.walk then 2.5 else 1.6
			local dirtX = if s.walk then hw - 3.65 else hw - 0.8
			for _, side in { -1, 1 } do
				wear(cell, cf * CFrame.new(side * dirtX, 0, 0), dirtW, len, W.dirt, 0.03)
			end
		end
		if st ~= "fresh" and st ~= "nuevo" then
			if rng:NextNumber() < len * AsphaltConfig.PATCH_PER_STUD then
				local pl = rng:NextNumber(8, math.max(8.1, math.min(30, len)))
				local px = rng:NextNumber(-hw + 6, math.max(-hw + 6.1, hw - 6))
				local pz = rng:NextNumber(-math.max(0, len - pl) / 2, math.max(0, len - pl) / 2 + 0.01)
				local look = if rng:NextNumber() < 0.6 then W.patch else W.patchOld
				wear(cell, cf * CFrame.new(px, 0, pz), rng:NextNumber(5, 12), pl, look, 0.05)
			end
			if rng:NextNumber() < len * AsphaltConfig.SEAL_PER_STUD then
				local across = rng:NextNumber() < 0.35
				local sl = if across
					then rng:NextNumber(hw * 0.5, hw * 1.4)
					else rng:NextNumber(10, math.max(10.1, math.min(34, len)))
				local px = if across
					then rng:NextNumber(-hw / 3, hw / 3)
					else rng:NextNumber(-hw + 4, math.max(-hw + 4.1, hw - 4))
				local pz = rng:NextNumber(-len / 2 + 2, math.max(-len / 2 + 2.1, len / 2 - 2))
				local yaw = if across
					then math.pi / 2 + rng:NextNumber(-0.3, 0.3)
					else rng:NextNumber(-0.25, 0.25)
				wear(cell, cf * CFrame.new(px, 0, pz) * CFrame.Angles(0, yaw, 0), 0.35, sl, W.seal, 0.07)
			end
		end
		-- Conservar la secuencia de desgaste y mobiliario tras retirar las tapas.
		if rng:NextNumber() < len / 180 then
			rng:NextNumber()
			rng:NextNumber()
		end
		-- borde de césped a ras de la acera (o del asfalto) hasta la calle de al lado
		local edge = if s.walk then hw + s.walkWidth else hw
		local level = if s.walk then curb - 0.2 else -0.1
		for _, side in { -1, 1 } do
			local width = VERGE
			for _, f in { -0.45, 0, 0.45 } do
				local q = (cf * CFrame.new(side * (edge + 0.5), 0, f * len)).Position
				-- deja sitio a la acera de la calle de al lado (antes el césped la tapaba)
				width = math.min(width, roadClearance(streets, q.X, q.Z, s.road) - 1 - SIDEWALK)
			end
			if width >= 1 and math.min(a.Y, b.Y) > 2 then
				verge(cell, cf * CFrame.new(side * (edge + width / 2), level, 0), width, len)
			end
		end
		-- árboles y faroles en la acera
		if s.walk then
			local treeKind = if LINED[road.k] then "palm" elseif road.k == "residential" then "tree" else nil
			if preview and (road.k == "trunk" or (a.Y + b.Y) / 2 < AsphaltConfig.COAST_Y) then
				local t = math.ceil((s.s0 - 110) / Profiles.landmark) * Profiles.landmark + 110 - s.s0
				while t < len and t + s.s0 < s.chainLen - 25 do
					local landmark = LibraryService.prop("palm", 44, medianRng)
					if landmark then
						local pos = at(t, hw + s.walkWidth - 3, curb)
						landmark:PivotTo(CFrame.new(pos))
						Mirador.placeProp(landmark, cell, pos)
					end
					t += Profiles.landmark
				end
			end
			if treeKind then
				local every = if treeKind == "palm" then 48 else 60
				local t = math.ceil((s.s0 + 1) / every) * every - s.s0
				while t < len do
					if s.s0 + t > 16 and s.s0 + t < s.chainLen - 16 then
						local tree = LibraryService.prop(treeKind, rng:NextNumber(26, 38), rng)
						if tree then
							local side = if rng:NextNumber() < 0.5 then -1 else 1
							local tpos = at(t, side * (hw + s.walkWidth - 2.5), curb)
							tree:PivotTo(
								CFrame.new(tpos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
							)
							Mirador.placeProp(tree, cell, tpos)
						end
					end
					t += every
				end
			end
			local every = LAMP_EVERY[road.k]
			if every then
				local key = s.road
				local t = (nextLamp[key] or every / 2) - s.s0
				if t < 0 then
					t = (math.ceil((s.s0 - every / 2) / every) * every + every / 2) - s.s0
				end
				while t < len do
					if s.s0 + t > 18 and s.s0 + t < s.chainLen - 18 then
						local lamp = LibraryService.prop("lamp", 22, rng)
						if lamp then
							local pos = at(t, lampSide * (hw + 2), curb)
							local side = right * lampSide
							lamp:PivotTo(CFrame.fromMatrix(pos, -side, Vector3.yAxis))
							Mirador.placeProp(lamp, cell, pos)
							local extra = LibraryService.prop("furniture", rng:NextNumber(4, 7), rng)
							if extra and rng:NextNumber() < 0.6 and t + 8 < len then
								local fpos = at(t + 8, lampSide * (hw + 4), curb)
								extra:PivotTo(CFrame.lookAt(fpos, fpos - side))
								Mirador.placeProp(extra, cell, fpos)
							end
							if road.k == "primary" and rng:NextNumber() < 0.15 and t + 25 < len then
								local stop = LibraryService.prop("busstop", 12, rng)
								if stop then
									local spos = at(t + 25, lampSide * (hw + 4.5), curb)
									stop:PivotTo(CFrame.lookAt(spos, spos - side))
									Mirador.placeProp(stop, cell, spos)
								end
							end
							lampSide = -lampSide
						end
					end
					t += every
				end
				nextLamp[key] = s.s0 + t
			end
		end
		if k % 20 == 0 then
			maybeYield()
		end
	end

	-- 3. cruces: pasos de peatones, línea de detención y semáforo en cada brazo
	local signals = 0
	local signalDone: { [number]: boolean } = {}
	local painted: { [number]: { Vector3 } } = {}
	for _, arm in mesh.arms do
		if not arm.cross or not arm.walk then
			continue
		end
		local road = streets.roads[arm.road]
		local p = v3(arm.p, ROAD_TOP)
		local u = Vector3.new(arm.u[1], 0, arm.u[2])
		-- un solo paso de peatones por sitio: cruces muy juntos no repiten franjas encima
		local mid = p + u * 5.5
		local gx, gz = mid.X // 14, mid.Z // 14
		local dup = false
		for ox = -1, 1 do
			for oz = -1, 1 do
				for _, q in painted[(gx + ox) * 100000 + gz + oz] or {} do
					if (q - mid).Magnitude < 14 then
						dup = true
					end
				end
			end
		end
		if dup then
			continue
		end
		local key = gx * 100000 + gz
		painted[key] = painted[key] or {}
		table.insert(painted[key], mid)
		local cell = target(p.X, p.Z)
		if not cell then
			continue
		end
		local hw = arm.hw
		if preview then
			local midPoint = p + u * 9
			for x = -hw + 2, hw - 1, 4 do
				paint(
					cell,
					CFrame.lookAt(midPoint, midPoint + u) * CFrame.new(x, 0, 0),
					1.85,
					Profiles.crossing,
					WHITE
				)
			end
		else
			for _, d in { 2, 9 } do
				local c = p + u * d
				paint(cell, CFrame.lookAt(c, c + u), hw * 2, 1, WHITE)
			end
		end
		-- el tráfico que llega al cruce va en -u; su carril es el de su derecha
		local rightIn = Vector3.new(u.Z, 0, -u.X)
		local stopWidth = if arm.section and arm.boulevard
			then arm.section.lanes / 2 * arm.section.lane
			else hw - 1
		local sl = p
			+ u * (if preview then 19 else 13)
			+ rightIn
				* (if preview and arm.boulevard
					then Profiles.avenida.median / 2 + stopWidth / 2
					elseif arm.boulevard then DIVIDER
					else hw / 2)
		paint(
			cell,
			CFrame.lookAt(sl, sl + u),
			if preview then stopWidth elseif arm.boulevard then 2 * LANE else hw - 1,
			1.2,
			WHITE
		)
		-- marcas de frenada sutiles en los carriles que llegan a cruces de avenidas
		local armStyle = roadStyle(arm.road)
		if
			(armStyle == "avenue" or armStyle == "coastal" or armStyle == "motorway")
			and rng:NextNumber() < AsphaltConfig.TIRE_SHARE
		then
			local lanes = if arm.boulevard
				then { DIVIDER - LANE / 2, DIVIDER + LANE / 2 }
				elseif hw * 2 >= 56 then { hw / 4, hw * 3 / 4 }
				else { hw / 2 }
			for _, lc in lanes do
				for _, wheel in { -2.6, 2.6 } do
					local mlen = rng:NextNumber(12, 22)
					local m = p + u * (15 + mlen / 2) + rightIn * (lc + wheel + rng:NextNumber(-0.3, 0.3))
					wear(cell, CFrame.lookAt(m, m + u), 1.1, mlen, AsphaltConfig.Wear.tire, 0.085)
				end
			end
		end
		if not signalDone[arm.node] then
			signalDone[arm.node] = true
			local kindAt = if LINED[road.k] and signals < 120 then "traffic" else "sign"
			local post = if (kindAt == "traffic" and not TRAFFIC_LIGHTS)
					or (kindAt == "sign" and rng:NextNumber() > 0.25)
				then nil
				else LibraryService.prop(kindAt, if kindAt == "traffic" then 26 else 12, rng)
			if post then
				if kindAt == "traffic" then
					signals += 1
					post:SetAttribute("TrafficLight", true)
				end
				local ppos = p + u * 4 + rightIn * (hw + 3) + Vector3.new(0, curb, 0)
				post:PivotTo(CFrame.lookAt(ppos, ppos + u))
				post.Parent = cell
			end
		end
	end

	if preview then
		return
	end
	-- 4. ninguna loma queda sobre el asfalto o las aceras
	for k, op in clearOps do
		op()
		if k % 50 == 0 then
			maybeYield()
		end
	end
	local parts = {}
	for st, n in styleCount do
		table.insert(parts, ("%s=%d"):format(st, n))
	end
	print("[MapService] asfalto por calle: " .. table.concat(parts, " "))
	MapService.asphaltStats = { styles = styleOf, ySum = ySum, yN = yN }
end

-- Puntos de interés: un marcador con etiqueta "POI" (para misiones, mapa y HUD) y un letrero
-- visible de lejos para orientarse. Los nombres son provisionales.
-- Reforma: explanada del aeropuerto con dos pistas (marcador provisional; el aeropuerto de verdad
-- se diseña después). Esquinas en unidades de datos, en orden alrededor de la explanada.
local function buildAirport(city: Model, grid: Grid?, streets: Streets)
	local corners = streets.airport
	if not corners then
		return
	end
	local p = {}
	for i, c in corners do
		p[i] = Vector3.new(c[1] * MAP_SCALE, 0, c[2] * MAP_SCALE)
	end
	local along = p[2] - p[1] -- dirección de las pistas
	local across = p[4] - p[1]
	local center = (p[1] + p[3]) / 2
	-- altura real del terreno ya construido (la rejilla puede diferir unos studs del vóxel)
	task.wait() -- el terreno recién esculpido no responde a rayos hasta el siguiente paso
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local y = -math.huge
	for _, q in { center, p[1], p[2], p[3], p[4] } do
		local probe = q + (center - q) * 0.1
		local hit = workspace:Raycast(Vector3.new(probe.X, 2000, probe.Z), Vector3.new(0, -4000, 0), params)
		y = math.max(y, if hit then hit.Position.Y else heightAt(grid, probe.X, probe.Z))
	end
	local frame = CFrame.lookAt(center, center + along.Unit) * CFrame.Angles(0, math.rad(90), 0)
	local folder = Instance.new("Model")
	folder.Name = "Aeropuerto"
	folder.Parent = city
	makePart({
		Name = "Explanada",
		Size = Vector3.new(along.Magnitude, 4, across.Magnitude),
		CFrame = CFrame.new(center.X, y - 1.5, center.Z) * frame.Rotation,
		Color = Color3.fromRGB(196, 192, 180),
		Material = Enum.Material.Concrete,
		Parent = folder,
	})
	for _, offset in { 0.25, 0.65 } do
		local c = p[1] + along / 2 + across * offset
		makePart({
			Name = "Pista",
			Size = Vector3.new(along.Magnitude * 0.85, 0.3, 120),
			CFrame = CFrame.new(c.X, y + 0.65, c.Z) * frame.Rotation,
			Color = Color3.fromRGB(70, 70, 72),
			Material = Enum.Material.Asphalt,
			Parent = folder,
		})
	end
end

local function buildPois(city: Model, grid: Grid?, streets: Streets): { [string]: Vector3 }
	local found = {}
	local folder = Instance.new("Folder")
	folder.Name = "PointsOfInterest"
	folder.Parent = city
	for _, poi in streets.pois or {} do
		local x, z = poi.p[1], poi.p[2]
		local y = math.max(heightAt(grid, x, z), SEA_LEVEL)
		local marker = makePart({
			Name = poi.id,
			Size = Vector3.new(4, 4, 4),
			CFrame = CFrame.new(x, y + 2, z),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			Parent = folder,
		})
		marker:SetAttribute("Label", poi.label)
		CollectionService:AddTag(marker, "POI")
		local sign = Instance.new("BillboardGui")
		-- letrero del lugar: solo se ve de cerca y queda detrás de edificios y del HUD (antes se
		-- veía desde toda la ciudad, siempre encima, y tapaba los botones)
		sign.Size = UDim2.fromOffset(150, 26)
		sign.StudsOffset = Vector3.new(0, 30, 0)
		sign.AlwaysOnTop = false
		sign.LightInfluence = 0
		sign.MaxDistance = 450
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Text = poi.label
		text.TextScaled = true
		text.Font = Enum.Font.GothamBold
		text.TextColor3 = Color3.new(1, 1, 1)
		text.TextStrokeTransparency = 0.3
		text.Parent = sign
		sign.Parent = marker
		found[poi.id] = marker.Position
	end
	return found
end

local function ensureSpawn(grid: Grid?, preferred: Vector3?)
	-- al reconstruir (cambio de trazado) el punto de aparición propio se recoloca
	local own = workspace:FindFirstChild("CitySpawn")
	if own then
		own:Destroy()
	end
	if workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
		return
	end
	if preferred then
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "CitySpawn"
		spawn.Anchored = true
		spawn.Size = Vector3.new(12, 1, 12)
		spawn.Position = Vector3.new(preferred.X, heightAt(grid, preferred.X, preferred.Z) + 1, preferred.Z)
		spawn.Parent = workspace
		return
	end
	-- busca tierra firme cerca del centro, avanzando hacia el este (tierra adentro)
	local x = 0
	while heightAt(grid, x, 0) < 8 and x < 2000 do
		x += 16
	end
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "CitySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.Position = Vector3.new(x, heightAt(grid, x, 0) + 1, 0)
	spawn.Parent = workspace
end

-- Solo el servidor prepara la variante. No se vuelve a esculpir el terreno al alternar.
local prepare: (() -> ())? = nil
local swap: ((boolean) -> ())? = nil
function MapService.prepareStreets()
	if prepare then
		prepare()
	end
	return swap ~= nil
end
function MapService.previewStreets(enabled: boolean)
	if swap then
		swap(enabled)
	end
end

function MapService.build()
	prepare = nil
	swap = nil
	local mapData = script.Parent.Parent:FindFirstChild("MapData")
	if not mapData then
		warn("[MapService] No hay MapData. Ejecuta tools/terrain_to_roblox.py y tools/osm_to_roblox.py.")
		return
	end
	local started = os.clock()
	progress(0)
	LibraryService.load()
	progress(0.1)
	workspace.Terrain:Clear()
	local old = workspace:FindFirstChild("City")
	if old then
		old:Destroy()
	end
	local city = Instance.new("Model")
	city.Name = "City"
	city.Parent = workspace

	local credits = {}
	local firstGrid: Grid? = nil
	local beachSand: { Vector3 } = {}
	local spawnAt: Vector3? = nil
	for _, zone in mapData:GetChildren() do
		if not zone:IsA("Folder") then
			continue
		end
		local grid = loadGrid(zone)
		-- huellas de los edificios de la Memoria: se aplanan tras suavizar el suelo de la ciudad
		local padRects: { { number } }? = nil
		local padFrame: Frame? = nil
		local streetsModule = zone:FindFirstChild("Streets")
		local streets = if streetsModule then scaleStreets(decodeJson(streetsModule)) else nil
		local graded: RoadGraph.Graded? = nil
		local mesh: RoadMesh.Mesh? = nil
		local reformaModule = zone:FindFirstChild("Reforma")
		local reforma = MapService.layout == "reforma" and streets ~= nil and reformaModule ~= nil
		if reforma and streets and reformaModule then
			-- trazado nuevo: fuera todas las calles de OSM; las manzanas pasan a ser las parcelas
			local data = decodeJson(reformaModule)
			local scaled = scaleStreets({ roads = data.roads, buildings = data.plots, pois = data.pois })
			streets.roads = scaled.roads
			streets.buildings = scaled.buildings
			streets.pois = scaled.pois
			streets.airport = data.airport
			streets.frame = data.frame
			-- de las aguas de OSM solo queda la dársena de la marina (sin lago ni canal)
			local water = scaleStreets({ water = data.water or {} }).water
			streets.water = water
			if grid then
				grid = extendEast(grid, data.extendEast * MAP_SCALE)
				if data.airport then
					flattenAirport(grid :: Grid, data.airport)
				end
				if data.frame then
					if data.fill then
						fillChannels(
							grid :: Grid,
							scaleStreets({ water = data.fill }).water,
							water,
							data.frame
						)
					end
					if data.flat then
						flattenZones(grid :: Grid, data.flat, data.frame)
					end
				end
			end
			-- edificios de la playa: terreno llano bajo cada huella y calles de servicio con aparcamiento
			local memoriaModule = zone:FindFirstChild("Memoria")
			if memoriaModule then
				local mem = decodeJson(memoriaModule)
				if data.frame then
					local rects = {}
					for _, e in mem.edificios do
						-- pad = torre + su garaje (un solo nivel); si no hay, la huella de la torre
						if e.pad or e.uv then
							table.insert(rects, e.pad or e.uv)
						end
					end
					padRects, padFrame = rects, data.frame
				end
				for _, c in mem.calles or {} do
					table.insert(streets.roads, { k = c.k, w = c.w, p = c.p })
				end
			end
		end
		if streets and reforma then
			RoadGraph.clean(streets)
			RoadGraph.connectCrossings(streets)
		elseif streets then
			-- calles que se cruzan sin punto común: se les da uno, para que compartan altura
			local removed, snapped = RoadGraph.clean(streets)
			print(
				("[MapService] limpieza: %d calles duplicadas o sueltas fuera, %d extremos unidos"):format(
					removed,
					snapped
				)
			)
			RoadGraph.connectCrossings(streets)
			local byKind, loose = RoadGraph.prune(streets, DROP_ROADS, 320)
			if zone.Name == "Westside" then
				Mirador.connect(streets)
			end
			print(
				("[MapService] trazado: %d calles de barrio fuera, %d ramales o islas fuera"):format(
					byKind,
					loose
				)
			)
		end
		if grid then
			firstGrid = firstGrid or grid
			if streets and streets.water then
				carveWater(grid, streets.water)
			end
			beachSand = widenBeach(grid)
			if streets then
				-- la ciudad entera se asienta sobre un suelo nivelado y suave
				RoadGraph.smoothGround(grid, streets)
				-- después del suavizado (que si no lo deshace) y antes de la rasante: las calles
				-- siguen el suelo ya llano bajo los edificios
				if padRects and padFrame then
					flattenPads(grid, padRects, padFrame)
				end
				densifyRoads(grid, streets)
				local g = RoadGraph.grade(streets, function(x, z)
					return heightAt(grid, x, z)
				end)
				graded = g
				-- el terreno se aplana bajo las calles ANTES de esculpirlo
				-- la superficie continua de las calles, y el relieve aplanado debajo
				mesh = RoadMesh.build(
					g,
					streets,
					SIDEWALK,
					NO_SIDEWALK,
					if zone.Name == "Westside" then T1 else nil
				)
				RoadMesh.flatten(grid, mesh :: RoadMesh.Mesh, SIDEWALK)
				-- segunda pasada, solo dentro de cada huella (torre + garaje): los taludes de las
				-- calles vecinas no pueden volver a inclinar el suelo bajo un edificio
				if padRects and padFrame then
					flattenPads(grid, padRects, padFrame, 12, 12)
				end
				local st = {}
				for k, v in g.stats do
					table.insert(st, ("%s=%.2f"):format(k, v))
				end
				print("[MapService] rasante " .. table.concat(st, " "))
			end
			maybeYield()
			buildTerrain(grid)
			table.insert(credits, decodeJson(zone:FindFirstChild("TerrainInfo") :: Instance).attribution)
		else
			-- zona sin relieve: suelo plano para que las calles tengan dónde apoyarse
			workspace.Terrain:FillBlock(
				CFrame.new(0, -6, 0),
				Vector3.new(8192, 12, 8192),
				Enum.Material.Grass
			)
			if streets then
				graded = RoadGraph.grade(streets, function()
					return 0
				end)
				mesh = RoadMesh.build(graded, streets, SIDEWALK, NO_SIDEWALK)
			end
		end
		if streets and graded and mesh then
			local t = os.clock()
			local function stage(name: string)
				print(("[MapService] %s %.1f s"):format(name, os.clock() - t))
				t = os.clock()
			end
			buildBridges(city, graded, streets, grid)
			if zone.Name == "Westside" and not reforma then
				local original = Instance.new("Model")
				original.Name = "T1Actual"
				original.Parent = city
				buildStreets(city, mesh, streets, original, false)
				local base = mesh
				local graph = graded
				prepare = function()
					prepare = nil
					local variant = Instance.new("Model")
					variant.Name = "T1Prueba"
					local alt = RoadMesh.build(graph, streets, SIDEWALK, NO_SIDEWALK, T1, Profiles)
					buildStreets(city, alt, streets, variant, true)
					swap = function(enabled)
						local show, hide =
							if enabled then variant else original, if enabled then original else variant
						show.Parent = city
						hide.Parent = nil
						MapService.lastMesh = if enabled then alt else base
					end
				end
			else
				buildStreets(city, mesh, streets, nil, false)
			end
			MapService.lastMesh = mesh -- para la medición automática (tools/cloud)
			-- calles para el minimapa del cliente: "x1,z1,x2,z2,ancho;..."
			local mini = {}
			for _, sg in mesh.segs do
				table.insert(
					mini,
					("%d,%d,%d,%d,%d"):format(sg.a[1], sg.a[3], sg.b[1], sg.b[3], (sg.hwA + sg.hwB))
				)
			end
			local storage = game:GetService("ReplicatedStorage")
			local value = storage:FindFirstChild("MiniMap") or Instance.new("StringValue")
			value.Name = "MiniMap"
			value.Value = table.concat(mini, ";")
			value.Parent = storage
			-- cruces y remates para el grafo del GPS (Shared/Mapa/Grafo): "x,z,radio;..."
			local cruces = {}
			for _, j in mesh.junctions do
				table.insert(cruces, ("%d,%d,%d"):format(j.p[1], j.p[3], math.ceil(j.r)))
			end
			local jv = storage:FindFirstChild("MiniMapCruces") or Instance.new("StringValue")
			jv.Name = "MiniMapCruces"
			jv.Value = table.concat(cruces, ";")
			jv.Parent = storage
			stage("calles")
			if zone.Name == "Westside" and not reforma then
				local variant, color = asphaltLook(AsphaltConfig.Styles.parking)
				Mirador.build(city, variant, color)
			end
			if reforma then
				buildAirport(city, grid, streets)
			end
			progress(0.78)
			progress(0.78)
			local sites = findSites(grid, streets)
			stage("sitios")
			buildBuildings(city, grid, streets, sites)
			stage("edificios")
			progress(0.93)
			if BUILD_SPECIALS then
				buildSpecials(city, grid, sites)
			end
			buildBeach(city, grid, streets, beachSand)
			buildMarina(city, grid, streets, sites)
			stage("especiales")
			progress(0.98)
			local pois = buildPois(city, grid, streets)
			spawnAt = spawnAt or pois.centro
			table.insert(credits, streets.attribution)
		end
		print(("[MapService] Zona %s lista"):format(zone.Name))
	end

	-- texturas realistas por tipo de superficie (guía Duvall Drive)
	require(script.Parent.Surfaces).apply(city)
	ensureSpawn(firstGrid, spawnAt)
	city:SetAttribute("Credits", table.concat(credits, " · "))
	progress(1)
	workspace:SetAttribute("MapBuilt", true)
	print(("[MapService] Mapa construido en %.1f s"):format(os.clock() - started))
end

-- Mensaje en pantalla mientras se construye la ciudad (sin personaje todavía).
local function showLoading(player: Player): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "MapLoading"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(20, 30, 45)
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.fromScale(0.5, 0.47)
	label.Size = UDim2.new(0.8, 0, 0, 40)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextSize = 26
	label.Font = Enum.Font.GothamBold
	label.Text = "Construyendo la ciudad..."
	label.Parent = bg
	local track = Instance.new("Frame")
	track.AnchorPoint = Vector2.new(0.5, 0)
	track.Position = UDim2.fromScale(0.5, 0.52)
	track.Size = UDim2.new(0.6, 0, 0, 14)
	track.BackgroundColor3 = Color3.fromRGB(45, 58, 78)
	track.BorderSizePixel = 0
	track.Parent = bg
	Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.fromRGB(255, 205, 110)
	fill.BorderSizePixel = 0
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)
	local function update()
		local p = workspace:GetAttribute("MapProgress") or 0
		fill.Size = UDim2.fromScale(p, 1)
		label.Text = ("Construyendo la ciudad... %d %%"):format(math.floor(p * 100))
	end
	update()
	local conn = workspace:GetAttributeChangedSignal("MapProgress"):Connect(update)
	gui.Destroying:Connect(function()
		conn:Disconnect()
	end)
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

-- Pasto 3D en el terreno y agua con reflejos (se aplica siempre, también con el mapa ya guardado)
local function terrainLook()
	local terrain = workspace.Terrain
	pcall(function()
		-- pasto nativo apagado por ahora (Config/Vegetation: GRASS)
		terrain.Decoration = require(game:GetService("ReplicatedStorage").Shared.Config.Vegetation).Grass
	end)
	local beach = require(game:GetService("ReplicatedStorage").Shared.Physics.BeachLook)
	terrain.WaterReflectance = beach.reflectance
	terrain.WaterTransparency = beach.transparency
	-- Mantener algo de movimiento en el horizonte y en dispositivos sin EditableMesh.
	terrain.WaterWaveSize = 0.08
	terrain.WaterWaveSpeed = 8
	terrain.WaterColor = beach.color
	-- arena, césped y tierra usan texturas propias (tools/terrain/procedural.py) que ya traen su
	-- color: el color del terreno las tiñe, así que va en blanco
	for _, m in
		{
			Enum.Material.Grass,
			Enum.Material.LeafyGrass,
			Enum.Material.Ground,
			Enum.Material.Sand,
			Enum.Material.Mud,
		}
	do
		terrain:SetMaterialColor(m, Color3.new(1, 1, 1))
	end
	terrain:SetMaterialColor(Enum.Material.Asphalt, Color3.fromRGB(70, 70, 72))
end

function MapService.start()
	terrainLook()
	if workspace:GetAttribute("MapBuilt") then
		return
	end
	-- Nadie aparece hasta que el terreno y el punto de aparición existen; si no, se cae al vacío.
	local Players = game:GetService("Players")
	Players.CharacterAutoLoads = false
	local waiting: { [Player]: ScreenGui } = {}
	local function hold(player: Player)
		task.spawn(function()
			waiting[player] = showLoading(player)
		end)
	end
	local joined = Players.PlayerAdded:Connect(hold)
	for _, player in Players:GetPlayers() do
		hold(player)
	end
	task.spawn(function()
		local ok, err = pcall(MapService.build)
		if not ok then
			warn("[MapService] Error al construir el mapa: " .. tostring(err))
		end
		joined:Disconnect()
		Players.CharacterAutoLoads = true
		for _, player in Players:GetPlayers() do
			local gui = waiting[player]
			if gui then
				gui:Destroy()
			end
			if player.Parent and not player.Character then
				player:LoadCharacter()
			end
		end
	end)
end

return MapService
