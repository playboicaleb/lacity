--!strict
-- Grafo de calles para el GPS (Caleb, 2026-12-27): la ruta solo puede ir por calles.
-- Se arma con lo que MapService deja en ReplicatedStorage:
--   MiniMap       "x1,z1,x2,z2,ancho;..."  tramos de calzada (cada cadena de calle en trozos)
--   MiniMapCruces "x,z,radio;..."          centro de cada cruce y remate (los tramos acaban en su boca)
-- Los extremos que caen dentro de un cruce se unen a su centro; los que quedan sueltos se pegan
-- al extremo suelto más cercano si está a menos de un ancho de calle.

export type Graph = {
	x: { number },
	z: { number },
	adj: { { number } },
	cost: { { number } },
	edges: { { number } }, -- { nodoA, nodoB }
	main: { { number } }, -- aristas de la red principal (las que usa el GPS)
	segs: { { number } }, -- { x1, z1, x2, z2, ancho } para dibujar
	spokes: { { number } }, -- del centro de cada cruce a la boca de cada calle, mismo formato
	cruces: { { number } }, -- { x, z, radio, ancho de la calle más ancha }
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

local Grafo = {}

local function find(parent: { number }, i: number): number
	while parent[i] ~= i do
		parent[i] = parent[parent[i]]
		i = parent[i]
	end
	return i
end

function Grafo.build(roads: string, cruces: string?): Graph
	local segs = {}
	for line in roads:gmatch("[^;]+") do
		local x1, z1, x2, z2, w = line:match("(-?[%d.]+),(-?[%d.]+),(-?[%d.]+),(-?[%d.]+),([%d.]+)")
		if x1 then
			table.insert(segs, {
				tonumber(x1) :: number,
				tonumber(z1) :: number,
				tonumber(x2) :: number,
				tonumber(z2) :: number,
				tonumber(w) :: number,
			})
		end
	end
	local js = {}
	for line in (cruces or ""):gmatch("[^;]+") do
		local x, z, r = line:match("(-?[%d.]+),(-?[%d.]+),([%d.]+)")
		if x then
			table.insert(js, { tonumber(x) :: number, tonumber(z) :: number, tonumber(r) :: number })
		end
	end

	-- 1. un nodo por extremo distinto (las coordenadas llegan redondeadas a enteros)
	local px, pz, pw = {}, {}, {}
	local index: { [string]: number } = {}
	local function node(x: number, z: number, w: number): number
		local key = x .. "," .. z
		local i = index[key]
		if not i then
			table.insert(px, x)
			table.insert(pz, z)
			table.insert(pw, w)
			i = #px
			index[key] = i
		end
		pw[i] = math.max(pw[i], w)
		return i
	end
	local raw = {}
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, s in segs do
		table.insert(raw, { node(s[1], s[2], s[5]), node(s[3], s[4], s[5]) })
		minX, maxX = math.min(minX, s[1], s[3]), math.max(maxX, s[1], s[3])
		minZ, maxZ = math.min(minZ, s[2], s[4]), math.max(maxZ, s[2], s[4])
	end
	local n = #px
	local degree = table.create(n, 0)
	for _, e in raw do
		degree[e[1]] += 1
		degree[e[2]] += 1
	end

	-- rejilla para buscar extremos cercanos
	local CELL = 64
	local grid: { [number]: { number } } = {}
	local function cellKey(cx: number, cz: number): number
		return cx * 65536 + cz
	end
	for i = 1, n do
		local k = cellKey(math.floor(px[i] / CELL), math.floor(pz[i] / CELL))
		local list = grid[k]
		if not list then
			list = {}
			grid[k] = list
		end
		table.insert(list, i)
	end
	local function near(x: number, z: number, r: number, fn: (number, number) -> ())
		local c0x, c1x = math.floor((x - r) / CELL), math.floor((x + r) / CELL)
		local c0z, c1z = math.floor((z - r) / CELL), math.floor((z + r) / CELL)
		for cx = c0x, c1x do
			for cz = c0z, c1z do
				for _, i in grid[cellKey(cx, cz)] or {} do
					local d = math.sqrt((px[i] - x) ^ 2 + (pz[i] - z) ^ 2)
					if d <= r then
						fn(i, d)
					end
				end
			end
		end
	end

	-- 2. cada cruce es un nodo en su centro; se le unen los extremos que caen en su boca
	local parent = table.create(n + #js, 0)
	for i = 1, n + #js do
		parent[i] = i
	end
	local cx, cz = {}, {}
	for i = 1, n do
		cx[i], cz[i] = px[i], pz[i]
	end
	local spokes = {}
	for k, j in js do
		local id = n + k
		cx[id], cz[id] = j[1], j[2]
		j[4] = 0 -- ancho de la calle más ancha que llega (para dibujar el cruce)
		near(j[1], j[2], j[3] * 1.2 + 6, function(i, d)
			j[4] = math.max(j[4], pw[i])
			if d > 1 then
				-- radio del cruce hasta la boca de la calle: rellena el cruce al dibujarlo
				table.insert(spokes, { j[1], j[2], px[i], pz[i], pw[i] })
			end
			local a, b = find(parent, i), find(parent, id)
			if a ~= b then
				parent[a] = b
			end
		end)
	end
	-- 3. extremos sueltos (sin cruce): se pegan al extremo suelto más cercano
	for i = 1, n do
		if degree[i] == 1 and find(parent, i) == i then
			local best, bestD = nil, math.huge
			near(px[i], pz[i], math.max(8, pw[i]), function(o, d)
				if o ~= i and degree[o] == 1 and d < bestD and find(parent, o) ~= find(parent, i) then
					best, bestD = o, d
				end
			end)
			if best then
				parent[find(parent, i)] = find(parent, best)
			end
		end
	end

	-- 4. nodos finales y aristas
	local remap: { [number]: number } = {}
	local g: Graph = {
		x = {},
		z = {},
		adj = {},
		cost = {},
		edges = {},
		main = {},
		segs = segs,
		spokes = spokes,
		cruces = js,
		minX = minX,
		maxX = maxX,
		minZ = minZ,
		maxZ = maxZ,
	}
	local function final(i: number): number
		local root = find(parent, i)
		local id = remap[root]
		if not id then
			table.insert(g.x, cx[root])
			table.insert(g.z, cz[root])
			table.insert(g.adj, {})
			table.insert(g.cost, {})
			id = #g.x
			remap[root] = id
		end
		return id
	end
	for _, e in raw do
		local a, b = final(e[1]), final(e[2])
		if a ~= b then
			local d = math.sqrt((g.x[a] - g.x[b]) ^ 2 + (g.z[a] - g.z[b]) ^ 2)
			table.insert(g.adj[a], b)
			table.insert(g.cost[a], d)
			table.insert(g.adj[b], a)
			table.insert(g.cost[b], d)
			table.insert(g.edges, { a, b })
		end
	end
	-- solo la pieza conectada mayor sirve para el GPS (un tramo suelto, como una pista
	-- del aeropuerto, no lleva a ningún sitio)
	local comp = table.create(#g.x, 0)
	local best, bestSize = 0, 0
	local id = 0
	for s = 1, #g.x do
		if comp[s] == 0 then
			id += 1
			local stack, size = { s }, 0
			comp[s] = id
			while #stack > 0 do
				local i = table.remove(stack) :: number
				size += 1
				for _, o in g.adj[i] do
					if comp[o] == 0 then
						comp[o] = id
						table.insert(stack, o)
					end
				end
			end
			if size > bestSize then
				best, bestSize = id, size
			end
		end
	end
	for _, e in g.edges do
		if comp[e[1]] == best then
			table.insert(g.main, e)
		end
	end
	return g
end

-- Punto de calle más cercano de la red principal: arista (índice en g.main), fracción (0 = nodo A),
-- el punto y la distancia.
function Grafo.nearest(g: Graph, x: number, z: number): (number?, number, number, number, number)
	local best, bestT, bestX, bestZ, bestD = nil, 0, x, z, math.huge
	for k, e in g.main do
		local ax, az, bx, bz = g.x[e[1]], g.z[e[1]], g.x[e[2]], g.z[e[2]]
		local dx, dz = bx - ax, bz - az
		local len2 = dx * dx + dz * dz
		local t = if len2 > 0 then math.clamp(((x - ax) * dx + (z - az) * dz) / len2, 0, 1) else 0
		local qx, qz = ax + dx * t, az + dz * t
		local d = (qx - x) ^ 2 + (qz - z) ^ 2
		if d < bestD then
			best, bestT, bestX, bestZ, bestD = k, t, qx, qz, d
		end
	end
	return best, bestT, bestX, bestZ, math.sqrt(bestD)
end

-- Ruta por calles de (x1,z1) a (x2,z2): puntos { x, z } desde el punto de calle más cercano al
-- origen hasta el más cercano al destino, y su longitud. nil si no hay camino.
function Grafo.route(g: Graph, x1: number, z1: number, x2: number, z2: number): ({ { number } }?, number)
	local e1, t1, sx, sz = Grafo.nearest(g, x1, z1)
	local e2, t2, tx, tz = Grafo.nearest(g, x2, z2)
	if not e1 or not e2 then
		return nil, 0
	end
	local a1, b1 = g.main[e1][1], g.main[e1][2]
	local a2, b2 = g.main[e2][1], g.main[e2][2]
	-- misma calle: recto por ella
	if e1 == e2 then
		return { { sx, sz }, { tx, tz } }, math.sqrt((tx - sx) ^ 2 + (tz - sz) ^ 2)
	end
	local len1 = math.sqrt((g.x[b1] - g.x[a1]) ^ 2 + (g.z[b1] - g.z[a1]) ^ 2)
	local len2 = math.sqrt((g.x[b2] - g.x[a2]) ^ 2 + (g.z[b2] - g.z[a2]) ^ 2)
	-- coste para salir del destino virtual
	local goal: { [number]: number } = { [a2] = len2 * t2, [b2] = len2 * (1 - t2) }
	if a2 == b2 then
		goal = { [a2] = 0 }
	end
	-- A* con montículo binario
	local dist: { [number]: number } = {}
	local from: { [number]: number } = {}
	local heap: { { number } } = {}
	local function push(item: { number })
		table.insert(heap, item)
		local i = #heap
		while i > 1 do
			local p = i // 2
			if heap[p][1] <= heap[i][1] then
				break
			end
			heap[p], heap[i] = heap[i], heap[p]
			i = p
		end
	end
	local function pop(): { number }?
		local top = heap[1]
		if not top then
			return nil
		end
		local last = table.remove(heap) :: { number }
		if #heap > 0 then
			heap[1] = last
			local i = 1
			while true do
				local l, r, m = i * 2, i * 2 + 1, i
				if heap[l] and heap[l][1] < heap[m][1] then
					m = l
				end
				if heap[r] and heap[r][1] < heap[m][1] then
					m = r
				end
				if m == i then
					break
				end
				heap[m], heap[i] = heap[i], heap[m]
				i = m
			end
		end
		return top
	end
	local function h(i: number): number
		return math.sqrt((g.x[i] - tx) ^ 2 + (g.z[i] - tz) ^ 2)
	end
	for _, s in { { a1, len1 * t1 }, { b1, len1 * (1 - t1) } } do
		if dist[s[1]] == nil or s[2] < dist[s[1]] then
			dist[s[1]] = s[2]
			from[s[1]] = 0
			push({ s[2] + h(s[1]), s[1], s[2] })
		end
	end
	local bestGoal, bestCost = nil, math.huge
	while true do
		local item = pop()
		if not item then
			break
		end
		local f, i, d = item[1], item[2], item[3]
		if f >= bestCost then
			break
		end
		if d > (dist[i] or math.huge) then
			continue
		end
		local exit = goal[i]
		if exit and d + exit < bestCost then
			bestGoal, bestCost = i, d + exit
		end
		for k, o in g.adj[i] do
			local nd = d + g.cost[i][k]
			if nd < (dist[o] or math.huge) then
				dist[o] = nd
				from[o] = i
				push({ nd + h(o), o, nd })
			end
		end
	end
	if not bestGoal then
		return nil, 0
	end
	local pts = { { tx, tz } }
	local i = bestGoal :: number
	while i ~= 0 do
		table.insert(pts, { g.x[i], g.z[i] })
		i = from[i]
	end
	table.insert(pts, { sx, sz })
	-- de origen a destino
	local out = {}
	for k = #pts, 1, -1 do
		table.insert(out, pts[k])
	end
	return out, bestCost
end

-- Piezas conectadas (para comprobar el grafo en un servidor real).
function Grafo.components(g: Graph): { number }
	local seen: { [number]: boolean } = {}
	local sizes = {}
	for s = 1, #g.x do
		if not seen[s] then
			local stack, count = { s }, 0
			seen[s] = true
			while #stack > 0 do
				local i = table.remove(stack) :: number
				count += 1
				for _, o in g.adj[i] do
					if not seen[o] then
						seen[o] = true
						table.insert(stack, o)
					end
				end
			end
			table.insert(sizes, count)
		end
	end
	table.sort(sizes, function(a, b)
		return a > b
	end)
	return sizes
end

return Grafo
