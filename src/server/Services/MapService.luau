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
local RoadGraph = require(script.Parent.RoadGraph)
local LibraryService = require(script.Parent.LibraryService)

local VOXEL = 4 -- resolución del Terrain de Roblox
local CHUNK = 64 -- columnas de voxels por bloque de escritura
local CELL_SIZE = 512 -- celdas de streaming para edificios y puentes
local SKIN = 12 -- grosor de tierra bajo la superficie (studs)
-- La calzada son piezas lisas que siguen la rasante de RoadGraph (no el terreno punto a punto).
local ROAD_THICKNESS = 4
local ROAD_TOP = 0.6 -- la superficie del asfalto queda a rasante + ROAD_TOP
local CURB = 0.8 -- altura del bordillo sobre el asfalto
local SIDEWALK = 8
local ASPHALT = Color3.fromRGB(52, 52, 55)
local ROAD_CLEARANCE = 16 -- altura despejada sobre cada calle
local SEA_LEVEL = 0
-- Los datos salen de Python a 1.5 studs por metro, pero un avatar de Roblox mide ~5 studs
-- (~2.9 studs por metro). Todo el mapa (distancias, alturas, calles y edificios) se multiplica
-- por MAP_SCALE al construirlo, para que casas y edificios tengan tamaño de personaje.
local MAP_SCALE = 2

local MapService = {}

type Grid = {
	originX: number,
	originZ: number,
	cell: number,
	nx: number,
	nz: number,
	heights: { number },
}

type Streets = {
	roads: { { k: string, w: number, p: { number }, b: number? } },
	buildings: { { number } },
	water: { { number } }?,
	pois: { { id: string, label: string, p: { number } } }?,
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

local function surfaceMaterial(grid: Grid, x: number, z: number, h: number): Enum.Material
	if h < 6 then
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
	makePart({
		Name = "Bridge",
		Size = Vector3.new(width, 2, length + width * 0.5),
		CFrame = CFrame.lookAt(mid, b) * CFrame.new(0, -1, 0),
		Color = COLORS.bridge,
		Material = Enum.Material.Concrete,
		Parent = cellFor(city, mid.X, mid.Z),
	})
end

-- Puentes (tablero recto entre sus dos extremos, a la altura de la rasante) y plazas de los
-- cruces: un disco de asfalto plano a la misma altura que todas las calles que llegan.
-- despejes de terreno sobre las calles: se hacen al final, después de rellenar los bordes
local VERGE = 12
local clearOps: { () -> () } = {}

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

local function buildRoads(city: Model, graded: RoadGraph.Graded, streets: Streets)
	local terrain = workspace.Terrain
	for i, ends in graded.bridges do
		local road = streets.roads[i]
		local p = road.p
		local count = #p // 2
		local total = 0
		for j = 2, count do
			total += math.sqrt((p[2 * j - 1] - p[2 * j - 3]) ^ 2 + (p[2 * j] - p[2 * j - 2]) ^ 2)
		end
		local run = 0
		local prev = Vector3.new(p[1], ends[1] + ROAD_TOP, p[2])
		for j = 2, count do
			run += math.sqrt((p[2 * j - 1] - p[2 * j - 3]) ^ 2 + (p[2 * j] - p[2 * j - 2]) ^ 2)
			local t = if total > 0 then run / total else 0
			local cur = Vector3.new(p[2 * j - 1], ends[1] + (ends[2] - ends[1]) * t + ROAD_TOP, p[2 * j])
			deck(city, prev, cur, road.w)
			prev = cur
		end
	end
	for _, pl in graded.plates do
		local top = pl.h + ROAD_TOP
		makePart({
			Name = "Road",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(ROAD_THICKNESS, pl.r * 2, pl.r * 2),
			CFrame = CFrame.new(pl.x, top - ROAD_THICKNESS / 2, pl.z) * CFrame.Angles(0, 0, math.pi / 2),
			Color = ASPHALT,
			Material = Enum.Material.Asphalt,
			Parent = cellFor(city, pl.x, pl.z),
		})
		table.insert(clearOps, function()
			terrain:FillCylinder(
				CFrame.new(pl.x, top + ROAD_CLEARANCE / 2, pl.z),
				ROAD_CLEARANCE,
				pl.r + SIDEWALK,
				Enum.Material.Air
			)
		end)
		maybeYield()
	end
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

local function buildBeach(city: Model, grid: Grid?, streets: Streets)
	if not grid or not LibraryService.size("umbrella") then
		return
	end
	local rng = Random.new(5)
	local umbrellas, towers = 0, 0
	for _, id in { "paseo", "muelle" } do
		local center = poiPos(streets, id)
		if not center then
			continue
		end
		for x = center.X - 900, center.X + 900, 26 do
			maybeYield()
			for z = center.Z - 900, center.Z + 900, 26 do
				local y = heightAt(grid, x, z)
				if y < 1.2 or y > 7 or umbrellas > 160 then
					continue
				end
				-- arena: cerca del mar (algún vecino bajo el agua) y lejos de calles
				local nearSea = heightAt(grid, x - 120, z) < 0.5 or heightAt(grid, x + 120, z) < 0.5
				if not nearSea or rng:NextNumber() > 0.3 or roadClearance(streets, x, z) < 20 then
					continue
				end
				local kind = if towers < 8 and rng:NextNumber() < 0.08 then "lifeguard" else "umbrella"
				local m = LibraryService.prop(kind, if kind == "lifeguard" then 30 else 12, rng)
				if m then
					m:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
					m.Parent = cellFor(city, x, z)
					if kind == "lifeguard" then
						towers += 1
					else
						umbrellas += 1
					end
				end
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
		local bottom = low - 2 -- se hunde un poco para que no flote en cuestas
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
			Color = if kind == "house" then Color3.fromRGB(96, 128, 62) else Color3.fromRGB(175, 172, 165),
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
local WHITE = Color3.fromRGB(232, 232, 226)
local YELLOW = Color3.fromRGB(232, 184, 36)

-- pinta una franja plana sobre el asfalto (no choca ni hace sombra)
local function paint(parent: Instance, cf: CFrame, sx: number, sz: number, color: Color3)
	makePart({
		Name = "Paint",
		Size = Vector3.new(sx, 0.1, sz),
		CFrame = cf * CFrame.new(0, 0.05, 0),
		Color = color,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = parent,
	})
end

local GUTTER = Color3.fromRGB(150, 147, 140)
local PATCH = Color3.fromRGB(40, 40, 43)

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

local function buildStreetDetail(city: Model, graded: RoadGraph.Graded, streets: Streets)
	local terrain = workspace.Terrain
	local rng = Random.new(77)
	local lampSide = 1
	local signals = 0
	local signalDone: { [number]: boolean } = {}
	local function isCross(node: number): boolean
		return graded.plateAt[node] ~= nil and graded.degree[node] >= 3
	end
	-- recorte de la acera en un cruce: la mitad de la calle más ancha y su acera
	local function trimAt(node: number): number
		local pl = graded.plateAt[node]
		if pl and graded.degree[node] >= 3 then
			return pl.width / 2 + SIDEWALK
		end
		return 0
	end

	for n, road in streets.roads do
		local list = graded.segs[n]
		if not list then
			continue
		end
		local w = road.w
		local sidewalks = not NO_SIDEWALK[road.k]
		local lampEvery = LAMP_EVERY[road.k]
		local nextLamp = if lampEvery then lampEvery / 2 else math.huge
		local nextTree = 20
		local nextDash = 10
		local run = 0
		for j, s in list do
			local length = s.len
			if length < 0.5 then
				continue
			end
			local dir = Vector3.new(s.bx - s.ax, 0, s.bz - s.az).Unit
			local right = Vector3.new(-dir.Z, 0, dir.X)
			local function at(t: number, side: number, up: number): Vector3
				return Vector3.new(s.ax, RoadGraph.heightAlong(s, t) + ROAD_TOP + up, s.az)
					+ dir * t
					+ right * side
			end
			-- giro con el tramo anterior y el siguiente: se alarga la pieza para tapar la esquina
			local function turnExt(other: RoadGraph.Seg?): number
				if not other then
					return 0.3
				end
				local o = Vector3.new(other.bx - other.ax, 0, other.bz - other.az)
				if o.Magnitude < 0.01 then
					return 0.3
				end
				local ang = math.acos(math.clamp(o.Unit:Dot(dir), -1, 1))
				return 0.3 + w / 2 * math.tan(math.min(ang, math.rad(25)) / 2)
			end
			-- dirección de la calzada (con su pendiente) en t
			local function slope(t: number): Vector3
				return (at(math.min(t + 1, length), 0, 0) - at(math.max(t - 1, 0), 0, 0)).Unit
			end
			local extStart, extEnd = turnExt(list[j - 1]), turnExt(list[j + 1])
			local cell = cellFor(city, (s.ax + s.bx) / 2, (s.az + s.bz) / 2)
			-- tramo metido dentro de otra calle (calles paralelas juntas tras comprimir el mapa):
			-- no se pone su calzada, para que no queden dos asfaltos a distinta altura
			local midClear, other = roadClearance(streets, (s.ax + s.bx) / 2, (s.az + s.bz) / 2, n)
			local otherW = if other then streets.roads[other].w else 0
			local inside = midClear < -w * 0.25
				and (otherW > w or (otherW == w and (other :: number) < n))
				and roadClearance(streets, s.ax, s.az, n) < 0
				and roadClearance(streets, s.bx, s.bz, n) < 0
			local t0, t1 = trimAt(s.na), trimAt(s.nb)
			for _, piece in RoadGraph.pieces(s) do
				local p0, p1 = piece[1], piece[2]
				local a, b = at(p0, 0, 0), at(p1, 0, 0)
				local along = (b - a).Unit
				local cf = CFrame.lookAt((a + b) / 2, b)
				local e0 = if p0 <= 0.01 then extStart else 0.3
				local e1 = if p1 >= length - 0.01 then extEnd else 0.3
				if not inside then
					local plen = (b - a).Magnitude
					local deckPart = makePart({
						Name = "Road",
						Size = Vector3.new(w, ROAD_THICKNESS, plen + e0 + e1),
						CFrame = cf * CFrame.new(0, -ROAD_THICKNESS / 2, -(e1 - e0) / 2),
						Color = ASPHALT,
						Material = Enum.Material.Asphalt,
						Parent = cell,
					})
					deckPart:SetAttribute("Road", n)
					-- ninguna loma tapa la calle ni sus aceras
					table.insert(clearOps, function()
						terrain:FillBlock(
							cf * CFrame.new(0, ROAD_CLEARANCE / 2 + 0.05, 0),
							Vector3.new(w + 2 * SIDEWALK, ROAD_CLEARANCE, plen),
							Enum.Material.Air
						)
					end)
					-- calle sin aceras: borde de césped a ras del asfalto
					if not sidewalks and math.min(a.Y, b.Y) > 2 then
						for _, side in { -1, 1 } do
							local width = VERGE
							for _, f in { -0.45, 0, 0.45 } do
								local q = (cf * CFrame.new(side * (w / 2 + 0.5), 0, f * plen)).Position
								width = math.min(width, roadClearance(streets, q.X, q.Z, n) - 1)
							end
							if width >= 1 then
								verge(cell, cf * CFrame.new(side * (w / 2 + width / 2), -0.1, 0), width, plen)
							end
						end
					end
				end
				-- líneas: solo fuera de los cruces
				local l0, l1 = math.max(p0, t0 - SIDEWALK + 10), math.min(p1, length - t1 + SIDEWALK - 10)
				if not inside and l1 - l0 > 1 then
					local la, lb = at(l0, 0, 0), at(l1, 0, 0)
					local lcf = CFrame.lookAt((la + lb) / 2, lb)
					local llen = (lb - la).Magnitude
					if LINED[road.k] then
						paint(cell, lcf * CFrame.new(-0.7, 0, 0), 0.5, llen, YELLOW)
						paint(cell, lcf * CFrame.new(0.7, 0, 0), 0.5, llen, YELLOW)
					end
					-- dos carriles por sentido en las calles anchas: discontinuas blancas
					if w >= 56 then
						local d = math.max(nextDash, run + l0)
						while d + 10 <= run + l1 do
							local mid = at(d - run + 5, 0, 0)
							local dcf = CFrame.lookAt(mid, mid + along)
							for _, side in { -1, 1 } do
								paint(cell, dcf * CFrame.new(side * w / 4, 0, 0), 0.5, 10, WHITE)
							end
							d += 30
						end
						nextDash = d
					end
				end
				if not inside then
					local plen = (b - a).Magnitude
					-- cuneta de hormigón junto al bordillo (como en las calles de LA)
					if sidewalks then
						for _, side in { -1, 1 } do
							detail(
								cell,
								cf * CFrame.new(side * (w / 2 - 1.2), 0, 0),
								2.4,
								plen,
								GUTTER,
								Enum.Material.Concrete
							)
						end
					elseif road.k == "motorway" or road.k == "trunk" then
						for _, side in { -1, 1 } do
							paint(cell, cf * CFrame.new(side * (w / 2 - 2), 0, 0), 0.6, plen, WHITE)
						end
					end
					-- parches de asfalto más oscuro y tapas de alcantarilla, al azar
					if rng:NextNumber() < plen / 260 then
						local pl = rng:NextNumber(8, math.min(30, plen))
						local px = rng:NextNumber(-w / 2 + 6, w / 2 - 6)
						local pz = rng:NextNumber(-(plen - pl) / 2, (plen - pl) / 2)
						detail(
							cell,
							cf * CFrame.new(px, 0, pz),
							rng:NextNumber(5, 12),
							pl,
							PATCH,
							Enum.Material.Asphalt
						)
					end
					if rng:NextNumber() < plen / 180 then
						local pz = rng:NextNumber(-plen / 2 + 3, plen / 2 - 3)
						makePart({
							Name = "Manhole",
							Shape = Enum.PartType.Cylinder,
							Size = Vector3.new(0.12, 4.2, 4.2),
							CFrame = cf
								* CFrame.new(rng:NextNumber(-w / 4, w / 4), 0.03, pz)
								* CFrame.Angles(0, 0, math.pi / 2),
							Color = Color3.fromRGB(58, 56, 52),
							Material = Enum.Material.DiamondPlate,
							CanCollide = false,
							CanQuery = false,
							CastShadow = false,
							Parent = cell,
						})
					end
				end
				-- aceras (con bordillo de 0.8) recortadas en los cruces
				local w0, w1 = math.max(p0, t0), math.min(p1, length - t1)
				if sidewalks and w1 - w0 > 2 then
					for _, side in { -1, 1 } do
						local off = side * (w / 2 + SIDEWALK / 2)
						local sa, sb = at(w0, off, 0), at(w1, off, 0)
						local mid = (sa + sb) / 2
						local clash = false
						for _, q in { sa:Lerp(sb, 0.1), mid, sa:Lerp(sb, 0.9) } do
							if roadClearance(streets, q.X, q.Z, n) < SIDEWALK / 2 then
								clash = true
								break
							end
						end
						if not clash then
							makePart({
								Name = "Sidewalk",
								Size = Vector3.new(SIDEWALK, 3, (sb - sa).Magnitude + 0.2),
								CFrame = CFrame.lookAt(mid, sb) * CFrame.new(0, CURB - 1.5, 0),
								Color = Color3.fromRGB(196, 192, 184),
								Material = Enum.Material.Concrete,
								Parent = cell,
							})
							-- borde de césped a ras de la acera hasta la calle de al lado (sin muros ni huecos)
							local vlen = (sb - sa).Magnitude
							local scf = CFrame.lookAt(mid, sb)
							local width = VERGE
							for _, f in { -0.45, 0, 0.45 } do
								local q = (scf * CFrame.new(side * (SIDEWALK / 2 + 0.5), 0, f * vlen)).Position
								width = math.min(width, roadClearance(streets, q.X, q.Z, n) - 1)
							end
							if width >= 1 and mid.Y > 2 then
								verge(
									cell,
									scf * CFrame.new(side * (SIDEWALK / 2 + width / 2), CURB - 0.2, 0),
									width,
									vlen + 0.2
								)
							end
						end
					end
				end
			end
			if inside then
				run += length
				continue
			end
			-- final de calle (sin salida): el terreno sube hasta el asfalto para que no quede un escalón
			for _, endInfo in { { s.na, 0, -1 }, { s.nb, length, 1 } } do
				local node, tEnd, sign = endInfo[1], endInfo[2], endInfo[3]
				if graded.degree[node] ~= 1 then
					continue
				end
				local e = at(tEnd, 0, 0) + dir * sign * (VERGE / 2 + 0.5)
				if e.Y > 3 and roadClearance(streets, e.X, e.Z, n) > VERGE / 2 then
					terrain:FillBlock(
						CFrame.lookAt(e, e + dir) * CFrame.new(0, -1.2 - 3, 0),
						Vector3.new(w + 2 * SIDEWALK, 6, VERGE),
						Enum.Material.Grass
					)
				end
			end
			-- pasos de peatones y línea de detención al llegar a un cruce
			for _, endInfo in { { s.na, 0, 1 }, { s.nb, length, -1 } } do
				local node, tEnd, sign = endInfo[1], endInfo[2], endInfo[3]
				if not sidewalks or not isCross(node) or length < trimAt(node) + 12 then
					continue
				end
				local edge = trimAt(node) - SIDEWALK
				for _, d in { edge + 1, edge + 8 } do
					local t = tEnd + sign * d
					local c = at(t, 0, 0)
					paint(cell, CFrame.lookAt(c, c + slope(t)), w, 1, WHITE)
				end
				-- rejilla de desagüe en la cuneta, junto al paso de peatones
				local tg = tEnd + sign * (edge + 14)
				local g = at(tg, sign * -(w / 2 - 1.2), 0)
				detail(
					cell,
					CFrame.lookAt(g, g + slope(tg)),
					2.2,
					4,
					Color3.fromRGB(35, 35, 35),
					Enum.Material.DiamondPlate
				)
				-- línea de detención solo en el carril que llega al cruce
				local t = tEnd + sign * (edge + 12)
				local c = at(t, sign * -w / 4, 0)
				paint(cell, CFrame.lookAt(c, c + slope(t)), w / 2 - 1, 1.2, WHITE)
			end
			-- semáforo (avenidas) o señal (resto) en la esquina del final del tramo, si es un cruce
			if sidewalks and isCross(s.nb) and not signalDone[s.nb] and length > t1 + 4 then
				signalDone[s.nb] = true
				local kindAt = if LINED[road.k] and signals < 120 then "traffic" else "sign"
				local post = if kindAt == "sign" and rng:NextNumber() > 0.25
					then nil
					else LibraryService.prop(kindAt, if kindAt == "traffic" then 26 else 12, rng)
				if post then
					if kindAt == "traffic" then
						signals += 1
					end
					local ppos = at(length - t1 + 2, w / 2 + 3, CURB)
					post:PivotTo(CFrame.lookAt(ppos, ppos - dir))
					post.Parent = cell
				end
			end
			-- árboles en la acera: palmeras en avenidas (muy de Los Ángeles), árboles en calles de barrio
			local treeKind = if LINED[road.k] then "palm" elseif road.k == "residential" then "tree" else nil
			while sidewalks and treeKind and run + length >= nextTree do
				local along = nextTree - run
				nextTree += if treeKind == "palm" then 48 else 60
				if along < t0 + 6 or along > length - t1 - 6 then
					continue
				end
				local tree = LibraryService.prop(treeKind, rng:NextNumber(26, 38), rng)
				if not tree then
					break
				end
				local side = if rng:NextNumber() < 0.5 then -1 else 1
				local tpos = at(along, side * (w / 2 + SIDEWALK - 2.5), CURB)
				tree:PivotTo(CFrame.new(tpos) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
				tree.Parent = cell
			end
			-- faroles cada cierto trecho, alternando lado, mirando a la calzada
			while sidewalks and run + length >= nextLamp do
				local along = nextLamp - run
				nextLamp += lampEvery or math.huge
				if along < t0 or along > length - t1 then
					continue -- no en medio de un cruce
				end
				local lamp = LibraryService.prop("lamp", 22, rng)
				if not lamp then
					break
				end
				local side = right * lampSide
				local pos = at(along, lampSide * (w / 2 + 2), CURB)
				lamp:PivotTo(CFrame.fromMatrix(pos, -side, Vector3.yAxis))
				lamp.Parent = cell
				-- banca o basurero junto al farol, mirando a la calle
				local extra = LibraryService.prop("furniture", rng:NextNumber(4, 7), rng)
				if extra and rng:NextNumber() < 0.6 and along + 8 < length - t1 then
					local fpos = at(along + 8, lampSide * (w / 2 + 4), CURB)
					extra:PivotTo(CFrame.lookAt(fpos, fpos - side))
					extra.Parent = cell
				end
				-- parada de bus en las avenidas, cada varias farolas
				if road.k == "primary" and rng:NextNumber() < 0.15 and along + 25 < length - t1 then
					local stop = LibraryService.prop("busstop", 12, rng)
					if stop then
						local spos = at(along + 25, lampSide * (w / 2 + 4.5), CURB)
						stop:PivotTo(CFrame.lookAt(spos, spos - side))
						stop.Parent = cell
					end
				end
				lampSide = -lampSide
			end
			run += length
			maybeYield()
		end
		maybeYield()
	end
	-- ninguna loma ni relleno queda sobre el asfalto o las aceras
	for k, op in clearOps do
		op()
		if k % 50 == 0 then
			maybeYield()
		end
	end
	table.clear(clearOps)
end

-- Puntos de interés: un marcador con etiqueta "POI" (para misiones, mapa y HUD) y un letrero
-- visible de lejos para orientarse. Los nombres son provisionales.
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
		sign.Size = UDim2.fromOffset(220, 40)
		sign.StudsOffset = Vector3.new(0, 40, 0)
		sign.AlwaysOnTop = true
		sign.MaxDistance = 3000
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
	if workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
		return
	end
	if preferred then
		local spawn = Instance.new("SpawnLocation")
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
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.Position = Vector3.new(x, heightAt(grid, x, 0) + 1, 0)
	spawn.Parent = workspace
end

function MapService.build()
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
	local spawnAt: Vector3? = nil
	for _, zone in mapData:GetChildren() do
		if not zone:IsA("Folder") then
			continue
		end
		local grid = loadGrid(zone)
		local streetsModule = zone:FindFirstChild("Streets")
		local streets = if streetsModule then scaleStreets(decodeJson(streetsModule)) else nil
		local graded: RoadGraph.Graded? = nil
		if streets then
			-- calles que se cruzan sin punto común: se les da uno, para que compartan altura
			local removed, snapped = RoadGraph.clean(streets)
			print(
				("[MapService] limpieza: %d calles duplicadas o sueltas fuera, %d extremos unidos"):format(
					removed,
					snapped
				)
			)
			RoadGraph.connectCrossings(streets)
		end
		if grid then
			firstGrid = firstGrid or grid
			if streets and streets.water then
				carveWater(grid, streets.water)
			end
			if streets then
				-- la ciudad entera se asienta sobre un suelo nivelado y suave
				RoadGraph.smoothGround(grid, streets)
				densifyRoads(grid, streets)
				local g = RoadGraph.grade(streets, function(x, z)
					return heightAt(grid, x, z)
				end)
				graded = g
				-- el terreno se aplana bajo las calles ANTES de esculpirlo
				RoadGraph.flatten(
					grid,
					g,
					function(i)
						return streets.roads[i].w
					end,
					SIDEWALK,
					function()
						-- por debajo del asfalto; los bordes se rellenan después hasta la acera
						return -1.5
					end
				)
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
			end
		end
		if streets and graded then
			local t = os.clock()
			local function stage(name: string)
				print(("[MapService] %s %.1f s"):format(name, os.clock() - t))
				t = os.clock()
			end
			buildRoads(city, graded, streets)
			stage("calles")
			progress(0.68)
			buildStreetDetail(city, graded, streets)
			stage("aceras")
			progress(0.78)
			local sites = findSites(grid, streets)
			stage("sitios")
			buildBuildings(city, grid, streets, sites)
			stage("edificios")
			progress(0.93)
			buildSpecials(city, grid, sites)
			buildBeach(city, grid, streets)
			buildMarina(city, grid, streets, sites)
			stage("especiales")
			progress(0.98)
			local pois = buildPois(city, grid, streets)
			spawnAt = spawnAt or pois.centro
			table.insert(credits, streets.attribution)
		end
		print(("[MapService] Zona %s lista"):format(zone.Name))
	end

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
		terrain.Decoration = true
	end)
	terrain.WaterReflectance = 1
	terrain.WaterTransparency = 0.7
	terrain.WaterWaveSize = 0.2
	terrain.WaterWaveSpeed = 8
	terrain.WaterColor = Color3.fromRGB(20, 95, 120)
	terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(95, 125, 60))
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
