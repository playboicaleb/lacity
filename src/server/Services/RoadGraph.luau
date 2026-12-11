--!strict
-- Rasante de las calles (sin APIs de Roblox, se puede probar fuera del juego).
--
-- Antes cada tramo tomaba la altura del terreno por su cuenta: dos calles que se cruzaban en una
-- cuesta quedaban a distinta altura y había escalones. Ahora:
--   1. Todas las calles forman una sola red: un punto compartido tiene UNA altura.
--   2. Las alturas se suavizan a lo largo de la red y la pendiente se limita (MAX_GRADE).
--   3. Los cruces (y las curvas cerradas) son "plazas" planas: todas las calles que llegan salen
--      a nivel y empiezan a subir o bajar fuera del cruce. Así nunca chocan dos inclinaciones.
--   4. El terreno se aplana debajo de cada calle y sus aceras antes de esculpirlo.

local RoadGraph = {}

local MAX_GRADE = 0.12 -- pendiente máxima de una calle (12 %, como una calle empinada de LA)
local TURN_PLATE = math.rad(25) -- curvas más cerradas que esto también son planas
local SMOOTH_PASSES = 8
local GRADE_PASSES = 3000
local JUNCTION_WALK = 8 -- ancho de acera que se reserva en los cruces (igual que SIDEWALK)
local MIN_HEIGHT = 2 -- calles sobre el agua (muelles): tablero sobre el mar

export type Seg = {
	road: number,
	ax: number,
	az: number,
	bx: number,
	bz: number,
	ha: number,
	hb: number,
	fa: number, -- tramo plano al principio (dentro de un cruce)
	fb: number, -- tramo plano al final
	len: number,
	na: number, -- nodos de la red en cada extremo
	nb: number,
}

export type Plate = { x: number, z: number, h: number, r: number, node: number, width: number }

export type Graded = {
	segs: { [number]: { Seg } }, -- por calle (no puentes)
	net: any, -- la red: nodos (x, z, h, maxW, plateR) y aristas (nbr)
	bridges: { [number]: { number } }, -- calle puente -> { hA, hB }
	plates: { Plate },
	nodeOf: (x: number, z: number) -> number?,
	plateAt: { [number]: Plate }, -- nodo -> plaza
	degree: { number },
	stats: { [string]: number },
}

local function key(x: number, z: number): number
	return math.round(x / 3) * 100000 + math.round(z / 3)
end

-- altura de un tramo a una distancia t de su principio
function RoadGraph.heightAlong(s: Seg, t: number): number
	if t <= s.fa then
		return s.ha
	elseif t >= s.len - s.fb then
		return s.hb
	end
	local run = s.len - s.fa - s.fb
	if run <= 0 then
		return (s.ha + s.hb) / 2
	end
	return s.ha + (s.hb - s.ha) * (t - s.fa) / run
end

-- tramos rectos (inicio, fin) de un segmento: plano / rampa / plano
function RoadGraph.pieces(s: Seg): { { number } }
	local out = {}
	local cuts = { 0, s.fa, s.len - s.fb, s.len }
	for i = 1, 3 do
		local t0, t1 = cuts[i], cuts[i + 1]
		if t1 - t0 > 0.05 then
			table.insert(out, { t0, t1 })
		end
	end
	return out
end

-- Limpia la red que sale de OpenStreetMap tras comprimir el mapa:
--  * quita calles duplicadas (avenidas de doble sentido que OSM dibuja como dos calles y que,
--    al comprimir, quedan una encima de otra),
--  * une los extremos sueltos con la calle más cercana (calles que acababan a pocos metros de
--    otra sin tocarla).
function RoadGraph.clean(streets: any): (number, number)
	local roads = streets.roads
	local HASH = 128
	local function buildHash(skip: { [number]: boolean }): { [number]: { { number } } }
		local hash: { [number]: { { number } } } = {}
		for i, r in roads do
			if r.b or skip[i] then
				continue
			end
			local p = r.p
			for j = 2, #p // 2 do
				local ax, az, bx, bz = p[2 * j - 3], p[2 * j - 2], p[2 * j - 1], p[2 * j]
				local pad = r.w + 40
				for cx = (math.min(ax, bx) - pad) // HASH, (math.max(ax, bx) + pad) // HASH do
					for cz = (math.min(az, bz) - pad) // HASH, (math.max(az, bz) + pad) // HASH do
						local k = cx * 100000 + cz
						hash[k] = hash[k] or {}
						table.insert(hash[k], { ax, az, bx, bz, i, j })
					end
				end
			end
		end
		return hash
	end
	local function project(sg: { number }, x: number, z: number): (number, number, number, number)
		local dx, dz = sg[3] - sg[1], sg[4] - sg[2]
		local len2 = dx * dx + dz * dz
		local t = if len2 > 0 then math.clamp(((x - sg[1]) * dx + (z - sg[2]) * dz) / len2, 0, 1) else 0
		local px, pz = sg[1] + dx * t, sg[2] + dz * t
		return math.sqrt((x - px) ^ 2 + (z - pz) ^ 2), t, px, pz
	end

	-- 1. duplicadas: se quita la más estrecha si el 70 % de su recorrido pisa otra calle
	local removed: { [number]: boolean } = {}
	local hash = buildHash({})
	local order = {}
	for i, r in roads do
		if not r.b then
			table.insert(order, i)
		end
	end
	table.sort(order, function(a, b)
		return roads[a].w < roads[b].w or (roads[a].w == roads[b].w and a > b)
	end)
	local nRemoved = 0
	for _, i in order do
		local r = roads[i]
		local p = r.p
		local total, covered = 0, 0
		for j = 2, #p // 2 do
			local ax, az, bx, bz = p[2 * j - 3], p[2 * j - 2], p[2 * j - 1], p[2 * j]
			local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
			local steps = math.max(1, math.ceil(len / 10))
			for k = 1, steps do
				local f = (k - 0.5) / steps
				local x, z = ax + (bx - ax) * f, az + (bz - az) * f
				total += 1
				for _, sg in hash[(x // HASH) * 100000 + z // HASH] or {} do
					local o = sg[5]
					if o == i or removed[o] or roads[o].w < r.w then
						continue
					end
					-- solo cuenta otra calle paralela (no la que cruza ni la que la continúa)
					local d, t = project(sg, x, z)
					if t <= 0.001 or t >= 0.999 or d >= (r.w + roads[o].w) * 0.35 then
						continue
					end
					local ox, oz = sg[3] - sg[1], sg[4] - sg[2]
					local cos = math.abs(ox * (bx - ax) + oz * (bz - az))
						/ math.max(1e-6, math.sqrt(ox * ox + oz * oz) * len)
					if cos > 0.85 then
						covered += 1
						break
					end
				end
			end
		end
		if total > 0 and covered / total >= 0.7 then
			removed[i] = true
			nRemoved += 1
		end
	end
	local kept = {}
	for i, r in roads do
		if not removed[i] then
			table.insert(kept, r)
		end
	end
	streets.roads = kept
	roads = kept

	-- 2. extremos sueltos: se llevan a la calle más cercana
	local use: { [number]: number } = {}
	for _, r in roads do
		local p = r.p
		local n = #p // 2
		for j = 1, n do
			local k = key(p[2 * j - 1], p[2 * j])
			use[k] = (use[k] or 0) + (if j == 1 or j == n then 1 else 2)
		end
	end
	hash = buildHash({})
	local inserts: { [number]: { [number]: { { number } } } } = {}
	local nSnapped = 0
	for i, r in roads do
		if r.b then
			continue
		end
		local p = r.p
		local n = #p // 2
		for _, j in { 1, n } do
			local x, z = p[2 * j - 1], p[2 * j]
			if use[key(x, z)] ~= 1 then
				continue
			end
			local best, bestD = nil, math.huge
			for _, sg in hash[(x // HASH) * 100000 + z // HASH] or {} do
				if sg[5] == i then
					continue
				end
				local d = project(sg, x, z)
				if d < math.max(r.w, 24) + roads[sg[5]].w / 2 + 40 and d < bestD then
					best, bestD = sg, d
				end
			end
			if best then
				local _, t, px, pz = project(best, x, z)
				local len = math.sqrt((best[3] - best[1]) ^ 2 + (best[4] - best[2]) ^ 2)
				if t * len < 8 then
					px, pz = best[1], best[2]
				elseif (1 - t) * len < 8 then
					px, pz = best[3], best[4]
				else
					local byRoad = inserts[best[5]] or {}
					inserts[best[5]] = byRoad
					byRoad[best[6]] = byRoad[best[6]] or {}
					table.insert(byRoad[best[6]], { t, px, pz })
				end
				p[2 * j - 1], p[2 * j] = px, pz
				nSnapped += 1
			end
		end
	end
	for i, byRoad in inserts do
		local p = roads[i].p
		local out = { p[1], p[2] }
		for j = 2, #p // 2 do
			local extra = byRoad[j]
			if extra then
				table.sort(extra, function(m, o)
					return m[1] < o[1]
				end)
				for _, e in extra do
					table.insert(out, e[2])
					table.insert(out, e[3])
				end
			end
			table.insert(out, p[2 * j - 1])
			table.insert(out, p[2 * j])
		end
		roads[i].p = out
	end

	-- 3. trozos sueltos que no llegan a ninguna parte (menos de MIN_PIECE de calle): fuera
	local MIN_PIECE = 1500
	local owner: { [number]: number } = {}
	local parentOf: { [number]: number } = {}
	local function find(a: number): number
		while parentOf[a] ~= a do
			parentOf[a] = parentOf[parentOf[a]]
			a = parentOf[a]
		end
		return a
	end
	for i, r in roads do
		parentOf[i] = i
		local p = r.p
		for j = 1, #p // 2 do
			local k = key(p[2 * j - 1], p[2 * j])
			local o = owner[k]
			if o then
				local a, b = find(o), find(i)
				if a ~= b then
					parentOf[a] = b
				end
			else
				owner[k] = i
			end
		end
	end
	local size: { [number]: number } = {}
	for i, r in roads do
		local p = r.p
		local len = 0
		for j = 2, #p // 2 do
			len += math.sqrt((p[2 * j - 1] - p[2 * j - 3]) ^ 2 + (p[2 * j] - p[2 * j - 2]) ^ 2)
		end
		local g = find(i)
		size[g] = (size[g] or 0) + len
	end
	local final = {}
	for i, r in roads do
		if size[find(i)] >= MIN_PIECE or r.b then
			table.insert(final, r)
		else
			nRemoved += 1
		end
	end
	streets.roads = final
	return nRemoved, nSnapped
end

-- Calles que se cruzan sin compartir un punto (pasa tras comprimir el mapa): se les añade el
-- punto del cruce a las dos para que queden a la misma altura. Los puentes no se tocan.
function RoadGraph.connectCrossings(streets: any): number
	local CELL = 200
	local segs = {}
	for i, r in streets.roads do
		if r.b then
			continue
		end
		local p = r.p
		for j = 2, #p // 2 do
			table.insert(segs, { p[2 * j - 3], p[2 * j - 2], p[2 * j - 1], p[2 * j], i, j })
		end
	end
	local cells: { [number]: { number } } = {}
	for n, s in segs do
		for cx = math.min(s[1], s[3]) // CELL, math.max(s[1], s[3]) // CELL do
			for cz = math.min(s[2], s[4]) // CELL, math.max(s[2], s[4]) // CELL do
				local k = cx * 100000 + cz
				cells[k] = cells[k] or {}
				table.insert(cells[k], n)
			end
		end
	end
	local seen: { [number]: boolean } = {}
	local inserts: { [number]: { [number]: { { number } } } } = {} -- calle -> tramo -> {t, x, z}
	local function add(s: { number }, t: number, x: number, z: number)
		local byRoad = inserts[s[5]] or {}
		inserts[s[5]] = byRoad
		byRoad[s[6]] = byRoad[s[6]] or {}
		table.insert(byRoad[s[6]], { t, x, z })
	end
	local count = 0
	for _, list in cells do
		for i = 1, #list do
			for j = i + 1, #list do
				local a, b = segs[list[i]], segs[list[j]]
				local k = list[i] * 1000000 + list[j]
				if a[5] == b[5] or seen[k] then
					continue
				end
				seen[k] = true
				local d1x, d1z, d2x, d2z = a[3] - a[1], a[4] - a[2], b[3] - b[1], b[4] - b[2]
				local den = d1x * d2z - d1z * d2x
				if math.abs(den) < 1e-6 then
					continue
				end
				local t = ((b[1] - a[1]) * d2z - (b[2] - a[2]) * d2x) / den
				local u = ((b[1] - a[1]) * d1z - (b[2] - a[2]) * d1x) / den
				if t > 0.02 and t < 0.98 and u > 0.02 and u < 0.98 then
					local x, z = a[1] + d1x * t, a[2] + d1z * t
					add(a, t, x, z)
					add(b, u, x, z)
					count += 1
				end
			end
		end
	end
	for i, byRoad in inserts do
		local p = streets.roads[i].p
		local out = { p[1], p[2] }
		for j = 2, #p // 2 do
			local extra = byRoad[j]
			if extra then
				table.sort(extra, function(m, n)
					return m[1] < n[1]
				end)
				for _, e in extra do
					table.insert(out, e[2])
					table.insert(out, e[3])
				end
			end
			table.insert(out, p[2 * j - 1])
			table.insert(out, p[2 * j])
		end
		streets.roads[i].p = out
	end
	return count
end

-- Suelo de la ciudad: el relieve se suaviza mucho cerca de las calles (como se nivela una ciudad
-- real), para que todas las calles, aceras y jardines se apoyen en un mismo suelo sin desniveles
-- bruscos entre calles vecinas. Lejos de las calles el relieve queda como era. El mar no se toca.
-- Trazado "solo avenidas" (Caleb, 2026-12-11): fuera las calles de barrio, los ramales sin salida
-- cortos y los trozos sueltos que no se unen a la red principal. Se llama después de
-- connectCrossings, cuando las calles que se cruzan ya comparten un punto.
function RoadGraph.prune(streets: any, drop: { [string]: boolean }, stub: number): (number, number)
	local roads = streets.roads
	local kept = {}
	for _, r in roads do
		if not drop[r.k] then
			table.insert(kept, r)
		end
	end
	local byKind = #roads - #kept
	-- vecinos de cada calle: comparten un punto, o un extremo queda a menos de NEAR studs de
	-- otra calle (los datos de OSM no siempre cierran las uniones en T)
	local NEAR, CELL = 8, 64
	local function neighbours(list: { any }): { { [number]: boolean } }
		local cells: { [number]: { { number } } } = {}
		for i, r in list do
			local p = r.p
			for j = 2, #p // 2 do
				local x1, z1, x2, z2 = p[2 * j - 3], p[2 * j - 2], p[2 * j - 1], p[2 * j]
				for cx = (math.min(x1, x2) - NEAR) // CELL, (math.max(x1, x2) + NEAR) // CELL do
					for cz = (math.min(z1, z2) - NEAR) // CELL, (math.max(z1, z2) + NEAR) // CELL do
						local k = cx * 100000 + cz
						cells[k] = cells[k] or {}
						table.insert(cells[k], { x1, z1, x2, z2, i })
					end
				end
			end
		end
		local nb = {}
		for i, r in list do
			nb[i] = {}
			local p = r.p
			-- todos los puntos de la calle (no solo los extremos): así cuentan los cruces
			for j = 1, #p // 2 do
				local x, z = p[2 * j - 1], p[2 * j]
				for _, sg in cells[(x // CELL) * 100000 + z // CELL] or {} do
					if sg[5] ~= i then
						local ax, az = sg[3] - sg[1], sg[4] - sg[2]
						local l2 = ax * ax + az * az
						local t = if l2 > 0
							then math.clamp(((x - sg[1]) * ax + (z - sg[2]) * az) / l2, 0, 1)
							else 0
						local dx, dz = sg[1] + ax * t - x, sg[2] + az * t - z
						if dx * dx + dz * dz < NEAR * NEAR then
							nb[i][sg[5]] = true
						end
					end
				end
			end
		end
		return nb
	end
	local function endFree(list: { any }, i: number): boolean
		-- ¿algún extremo no toca ninguna otra calle?
		local r = list[i]
		local p = r.p
		for _, e in { 1, #p // 2 } do
			local x, z = p[2 * e - 1], p[2 * e]
			local touch = false
			for k, o in list do
				if k ~= i and not touch then
					local q = o.p
					for j = 2, #q // 2 do
						local ax, az = q[2 * j - 1] - q[2 * j - 3], q[2 * j] - q[2 * j - 2]
						local l2 = ax * ax + az * az
						local t = if l2 > 0
							then math.clamp(((x - q[2 * j - 3]) * ax + (z - q[2 * j - 2]) * az) / l2, 0, 1)
							else 0
						local dx, dz = q[2 * j - 3] + ax * t - x, q[2 * j - 2] + az * t - z
						if dx * dx + dz * dz < NEAR * NEAR then
							touch = true
							break
						end
					end
				end
			end
			if not touch then
				return true
			end
		end
		return false
	end
	local removed = 0
	-- 1. ramales: calles cortas con un extremo que no toca ninguna otra (dos pasadas)
	for _ = 1, 2 do
		local nextList = {}
		for i, r in kept do
			local p = r.p
			local len = 0
			for j = 2, #p // 2 do
				len += math.sqrt((p[2 * j - 1] - p[2 * j - 3]) ^ 2 + (p[2 * j] - p[2 * j - 2]) ^ 2)
			end
			if len < stub and endFree(kept, i) then
				removed += 1
			else
				table.insert(nextList, r)
			end
		end
		kept = nextList
	end
	-- 2. islas: grupos de calles conectadas entre sí
	local nb = neighbours(kept)
	local parent = {}
	for i = 1, #kept do
		parent[i] = i
	end
	local function find(a: number): number
		while parent[a] ~= a do
			parent[a] = parent[parent[a]]
			a = parent[a]
		end
		return a
	end
	for i, set in nb do
		for o in set do
			parent[find(o)] = find(i)
		end
	end
	-- se quitan las islas pequeñas; una calle larga suelta (como la de la costa norte) se queda
	-- se quitan las islas pequeñas; una calle larga suelta se queda
	local size = {}
	for i, r in kept do
		local p = r.p
		local len = 0
		for j = 2, #p // 2 do
			len += math.sqrt((p[2 * j - 1] - p[2 * j - 3]) ^ 2 + (p[2 * j] - p[2 * j - 2]) ^ 2)
		end
		local c = find(i)
		size[c] = (size[c] or 0) + len
	end
	local final = {}
	for i, r in kept do
		if size[find(i)] >= stub * 4 then
			table.insert(final, r)
		else
			removed += 1
		end
	end
	streets.roads = final
	return nRemoved, nSnapped
end

-- Calles que se cruzan sin compartir un punto (pasa tras comprimir el mapa): se les añade el
-- punto del cruce a las dos para que queden a la misma altura. Los puentes no se tocan.
function RoadGraph.connectCrossings(streets: any): number
	local CELL = 200
	local segs = {}
	for i, r in streets.roads do
		if r.b then
			continue
		end
		local p = r.p
		for j = 2, #p // 2 do
			table.insert(segs, { p[2 * j - 3], p[2 * j - 2], p[2 * j - 1], p[2 * j], i, j })
		end
	end
	local cells: { [number]: { number } } = {}
	for n, s in segs do
		for cx = math.min(s[1], s[3]) // CELL, math.max(s[1], s[3]) // CELL do
			for cz = math.min(s[2], s[4]) // CELL, math.max(s[2], s[4]) // CELL do
				local k = cx * 100000 + cz
				cells[k] = cells[k] or {}
				table.insert(cells[k], n)
			end
		end
	end
	local seen: { [number]: boolean } = {}
	local inserts: { [number]: { [number]: { { number } } } } = {} -- calle -> tramo -> {t, x, z}
	local function add(s: { number }, t: number, x: number, z: number)
		local byRoad = inserts[s[5]] or {}
		inserts[s[5]] = byRoad
		byRoad[s[6]] = byRoad[s[6]] or {}
		table.insert(byRoad[s[6]], { t, x, z })
	end
	local count = 0
	for _, list in cells do
		for i = 1, #list do
			for j = i + 1, #list do
				local a, b = segs[list[i]], segs[list[j]]
				local k = list[i] * 1000000 + list[j]
				if a[5] == b[5] or seen[k] then
					continue
				end
				seen[k] = true
				local d1x, d1z, d2x, d2z = a[3] - a[1], a[4] - a[2], b[3] - b[1], b[4] - b[2]
				local den = d1x * d2z - d1z * d2x
				if math.abs(den) < 1e-6 then
					continue
				end
				local t = ((b[1] - a[1]) * d2z - (b[2] - a[2]) * d2x) / den
				local u = ((b[1] - a[1]) * d1z - (b[2] - a[2]) * d1x) / den
				if t > 0.02 and t < 0.98 and u > 0.02 and u < 0.98 then
					local x, z = a[1] + d1x * t, a[2] + d1z * t
					add(a, t, x, z)
					add(b, u, x, z)
					count += 1
				end
			end
		end
	end
	for i, byRoad in inserts do
		local p = streets.roads[i].p
		local out = { p[1], p[2] }
		for j = 2, #p // 2 do
			local extra = byRoad[j]
			if extra then
				table.sort(extra, function(m, n)
					return m[1] < n[1]
				end)
				for _, e in extra do
					table.insert(out, e[2])
					table.insert(out, e[3])
				end
			end
			table.insert(out, p[2 * j - 1])
			table.insert(out, p[2 * j])
		end
		streets.roads[i].p = out
	end
	return count
end

-- Suelo de la ciudad: el relieve se suaviza mucho cerca de las calles (como se nivela una ciudad
-- real), para que todas las calles, aceras y jardines se apoyen en un mismo suelo sin desniveles
-- bruscos entre calles vecinas. Lejos de las calles el relieve queda como era. El mar no se toca.
-- Trazado "solo avenidas" (Caleb, 2026-12-11): fuera las calles de barrio, los ramales sin salida
-- cortos y los trozos sueltos que no se unen a la red principal. Se llama después de
-- connectCrossings, cuando las calles que se cruzan ya comparten un punto.
function RoadGraph.prune(streets: any, drop: { [string]: boolean }, stub: number): (number, number)
	local roads = streets.roads
	local kept = {}
	for _, r in roads do
		if not drop[r.k] then
			table.insert(kept, r)
		end
	end
	local byKind = #roads - #kept
	-- vecinos de cada calle: comparten un punto, o un extremo queda a menos de NEAR studs de
	-- otra calle (los datos de OSM no siempre cierran las uniones en T)
	local NEAR, CELL = 8, 64
	local function neighbours(list: { any }): { { [number]: boolean } }
		local cells: { [number]: { { number } } } = {}
		for i, r in list do
			local p = r.p
			for j = 2, #p // 2 do
				local x1, z1, x2, z2 = p[2 * j - 3], p[2 * j - 2], p[2 * j - 1], p[2 * j]
				for cx = (math.min(x1, x2) - NEAR) // CELL, (math.max(x1, x2) + NEAR) // CELL do
					for cz = (math.min(z1, z2) - NEAR) // CELL, (math.max(z1, z2) + NEAR) // CELL do
						local k = cx * 100000 + cz
						cells[k] = cells[k] or {}
						table.insert(cells[k], { x1, z1, x2, z2, i })
					end
				end
			end
		end
		local nb = {}
		for i, r in list do
			nb[i] = {}
			local p = r.p
			-- todos los puntos de la calle (no solo los extremos): así cuentan los cruces
			for j = 1, #p // 2 do
				local x, z = p[2 * j - 1], p[2 * j]
				for _, sg in cells[(x // CELL) * 100000 + z // CELL] or {} do
					if sg[5] ~= i then
						local ax, az = sg[3] - sg[1], sg[4] - sg[2]
						local l2 = ax * ax + az * az
						local t = if l2 > 0
							then math.clamp(((x - sg[1]) * ax + (z - sg[2]) * az) / l2, 0, 1)
							else 0
						local dx, dz = sg[1] + ax * t - x, sg[2] + az * t - z
						if dx * dx + dz * dz < NEAR * NEAR then
							nb[i][sg[5]] = true
						end
					end
				end
			end
		end
		return nb
	end
	local function endFree(list: { any }, i: number): boolean
		-- ¿algún extremo no toca ninguna otra calle?
		local r = list[i]
		local p = r.p
		for _, e in { 1, #p // 2 } do
			local x, z = p[2 * e - 1], p[2 * e]
			local touch = false
			for k, o in list do
				if k ~= i and not touch then
					local q = o.p
					for j = 2, #q // 2 do
						local ax, az = q[2 * j - 1] - q[2 * j - 3], q[2 * j] - q[2 * j - 2]
						local l2 = ax * ax + az * az
						local t = if l2 > 0
							then math.clamp(((x - q[2 * j - 3]) * ax + (z - q[2 * j - 2]) * az) / l2, 0, 1)
							else 0
						local dx, dz = q[2 * j - 3] + ax * t - x, q[2 * j - 2] + az * t - z
						if dx * dx + dz * dz < NEAR * NEAR then
							touch = true
							break
						end
					end
				end
			end
			if not touch then
				return true
			end
		end
		return false
	end
	local removed = 0
	-- 1. ramales: calles cortas con un extremo que no toca ninguna otra (dos pasadas)
	for _ = 1, 2 do
		local nextList = {}
		for i, r in kept do
			local p = r.p
			local len = 0
			for j = 2, #p // 2 do
				len += math.sqrt((p[2 * j - 1] - p[2 * j - 3]) ^ 2 + (p[2 * j] - p[2 * j - 2]) ^ 2)
			end
			if len < stub and endFree(kept, i) then
				removed += 1
			else
				table.insert(nextList, r)
			end
		end
		kept = nextList
	end
	-- 2. islas: grupos de calles conectadas entre sí
	local nb = neighbours(kept)
	local parent = {}
	for i = 1, #kept do
		parent[i] = i
	end
	local function find(a: number): number
		while parent[a] ~= a do
			parent[a] = parent[parent[a]]
			a = parent[a]
		end
		return a
	end
	for i, set in nb do
		for o in set do
			parent[find(o)] = find(i)
		end
	end
	local size = {}
	local best, bestN = 0, -1
	for i = 1, #kept do
		local c = find(i)
		size[c] = (size[c] or 0) + 1
		if size[c] > bestN then
			best, bestN = c, size[c]
		end
	end
	local final = {}
	for i, r in kept do
		if find(i) == best then
			table.insert(final, r)
		else
			removed += 1
		end
	end
	streets.roads = final
	return byKind, removed
end

function RoadGraph.smoothGround(grid: any, streets: any): number
	local nx, nz, cell = grid.nx, grid.nz, grid.cell
	local h = grid.heights
	local CORE, FADE = 160, 260 -- studs: suelo nivelado hasta CORE de una calle, mezcla hasta CORE+FADE
	local RADIUS = 5 -- celdas del suavizado (pasadas de caja)
	local PASSES = 3
	-- distancia aproximada (en celdas) a la calle más cercana
	local dist = table.create(nx * nz, math.huge)
	local queue = {}
	for _, r in streets.roads do
		if r.b or r.k == "mountain" then
			continue
		end
		local p = r.p
		for j = 1, #p // 2 do
			local i = math.round((p[2 * j - 1] - grid.originX) / cell)
			local k = math.round((p[2 * j] - grid.originZ) / cell)
			if i >= 0 and i < nx and k >= 0 and k < nz then
				local idx = k * nx + i + 1
				if dist[idx] ~= 0 then
					dist[idx] = 0
					table.insert(queue, idx)
				end
			end
		end
		-- puntos intermedios de tramos largos
		for j = 2, #p // 2 do
			local ax, az, bx, bz = p[2 * j - 3], p[2 * j - 2], p[2 * j - 1], p[2 * j]
			local steps = math.ceil(math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2) / cell)
			for t = 1, steps - 1 do
				local x, z = ax + (bx - ax) * t / steps, az + (bz - az) * t / steps
				local i = math.round((x - grid.originX) / cell)
				local k = math.round((z - grid.originZ) / cell)
				if i >= 0 and i < nx and k >= 0 and k < nz then
					local idx = k * nx + i + 1
					if dist[idx] ~= 0 then
						dist[idx] = 0
						table.insert(queue, idx)
					end
				end
			end
		end
	end
	local limit = math.ceil((CORE + FADE) / cell)
	local head = 1
	while head <= #queue do
		local idx = queue[head]
		head += 1
		local d = dist[idx]
		if d >= limit then
			continue
		end
		local i, k = (idx - 1) % nx, (idx - 1) // nx
		for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
			local ii, kk = i + o[1], k + o[2]
			if ii >= 0 and ii < nx and kk >= 0 and kk < nz then
				local j2 = kk * nx + ii + 1
				if dist[j2] > d + 1 then
					dist[j2] = d + 1
					table.insert(queue, j2)
				end
			end
		end
	end

	-- suavizado de caja separable, solo con celdas de tierra (el mar no baja la costa)
	local land = table.create(nx * nz)
	for idx = 1, nx * nz do
		land[idx] = h[idx] >= -0.5
	end
	local cur = table.clone(h)
	local tmp = table.create(nx * nz, 0)
	for _ = 1, PASSES do
		for k = 0, nz - 1 do
			for i = 0, nx - 1 do
				local idx = k * nx + i + 1
				if land[idx] and dist[idx] < limit then
					local sum, cnt = 0, 0
					for ii = math.max(0, i - RADIUS), math.min(nx - 1, i + RADIUS) do
						local j2 = k * nx + ii + 1
						if land[j2] then
							sum += cur[j2]
							cnt += 1
						end
					end
					tmp[idx] = sum / cnt
				else
					tmp[idx] = cur[idx]
				end
			end
		end
		for k = 0, nz - 1 do
			for i = 0, nx - 1 do
				local idx = k * nx + i + 1
				if land[idx] and dist[idx] < limit then
					local sum, cnt = 0, 0
					for kk = math.max(0, k - RADIUS), math.min(nz - 1, k + RADIUS) do
						local j2 = kk * nx + i + 1
						if land[j2] then
							sum += tmp[j2]
							cnt += 1
						end
					end
					cur[idx] = sum / cnt
				else
					cur[idx] = tmp[idx]
				end
			end
		end
	end
	local changed = 0
	for idx = 1, nx * nz do
		if land[idx] and dist[idx] < limit then
			local d = dist[idx] * cell
			local m = if d <= CORE then 1 else 1 - math.clamp((d - CORE) / FADE, 0, 1)
			m = m * m * (3 - 2 * m)
			-- la tierra sigue siendo tierra (no baja del nivel de la playa)
			h[idx] = math.max(h[idx] + (cur[idx] - h[idx]) * m, if h[idx] > 0.5 then 0.5 else h[idx])
			changed += 1
		end
	end
	return changed
end

function RoadGraph.grade(streets: any, heightAt: (number, number) -> number): Graded
	local roads = streets.roads
	local nodeIndex: { [number]: number } = {}
	local nx, nz, h, maxW = {}, {}, {}, {}
	local nbr: { { { number } } } = {} -- nodo -> { {otro, largo, puente(0/1)} }

	local function node(x: number, z: number, w: number): number
		local k = key(x, z)
		local id = nodeIndex[k]
		if not id then
			id = #nx + 1
			nodeIndex[k] = id
			nx[id], nz[id] = x, z
			h[id] = math.max(heightAt(x, z), MIN_HEIGHT)
			maxW[id] = 0
			nbr[id] = {}
		end
		maxW[id] = math.max(maxW[id], w)
		return id
	end
	-- arista: { otro nodo, largo, puente (0/1), ancho, calle }
	local function link(a: number, b: number, len: number, bridge: number, w: number, road: number)
		if a == b then
			return
		end
		for _, e in nbr[a] do
			if e[1] == b then
				return
			end
		end
		table.insert(nbr[a], { b, len, bridge, w, road })
		table.insert(nbr[b], { a, len, bridge, w, road })
	end

	local roadNodes: { { number } } = {}
	for i, road in roads do
		local p = road.p
		local ids = {}
		for j = 1, #p // 2 do
			ids[j] = node(p[2 * j - 1], p[2 * j], road.w)
		end
		roadNodes[i] = ids
		if road.b then
			local total = 0
			for j = 2, #ids do
				total += math.sqrt((p[2 * j - 1] - p[2 * j - 3]) ^ 2 + (p[2 * j] - p[2 * j - 2]) ^ 2)
			end
			link(ids[1], ids[#ids], total, 1, road.w, i)
		else
			for j = 2, #ids do
				local len = math.sqrt((nx[ids[j]] - nx[ids[j - 1]]) ^ 2 + (nz[ids[j]] - nz[ids[j - 1]]) ^ 2)
				link(ids[j - 1], ids[j], len, 0, road.w, i)
			end
		end
	end
	local n = #nx

	-- 1. suavizado a lo largo de la red (quita baches del relieve)
	for _ = 1, SMOOTH_PASSES do
		local nh = table.create(n)
		for id = 1, n do
			local sum, cnt = 0, 0
			for _, e in nbr[id] do
				if e[3] == 0 then
					sum += h[e[1]]
					cnt += 1
				end
			end
			nh[id] = if cnt > 0 then 0.5 * h[id] + 0.5 * sum / cnt else h[id]
		end
		h = nh
	end

	-- 2. cruces y curvas cerradas: plazas planas
	local degree = table.create(n, 0)
	local plateR = table.create(n, 0)
	for id = 1, n do
		local roadNbr = {}
		for _, e in nbr[id] do
			if e[3] == 0 then
				table.insert(roadNbr, e[1])
			end
		end
		degree[id] = #nbr[id]
		local plate = #nbr[id] >= 3
		if not plate and #roadNbr == 2 then
			local a, b = roadNbr[1], roadNbr[2]
			local ux, uz = nx[id] - nx[a], nz[id] - nz[a]
			local vx, vz = nx[b] - nx[id], nz[b] - nz[id]
			local lu, lv = math.sqrt(ux * ux + uz * uz), math.sqrt(vx * vx + vz * vz)
			if lu > 0 and lv > 0 then
				local c = math.clamp((ux * vx + uz * vz) / (lu * lv), -1, 1)
				plate = math.acos(c) > TURN_PLATE
			end
		end
		if plate then
			-- radio del cruce: lo mismo que RoadMesh corta cada brazo (que ni calzadas ni aceras
			-- de dos brazos se pisen); todo ese círculo queda plano
			local list = {}
			for _, e in nbr[id] do
				if e[3] == 0 then
					local ux, uz = nx[e[1]] - nx[id], nz[e[1]] - nz[id]
					local l = math.sqrt(ux * ux + uz * uz)
					if l > 0 then
						table.insert(list, { ux / l, uz / l, e[4] / 2 })
					end
				end
			end
			local maxHw = maxW[id] / 2
			local R = maxHw + 3
			for _, a in list do
				local d = maxHw + 3
				for _, b in list do
					if a ~= b then
						local cos = math.clamp(a[1] * b[1] + a[2] * b[2], -1, 1)
						local sin = math.sqrt(1 - cos * cos)
						if sin > 0.05 then
							d = math.max(d, (b[3] + JUNCTION_WALK) / sin + a[3] * math.abs(cos) / sin + 1)
						end
					end
				end
				R = math.max(R, math.min(d, maxHw * 4 + JUNCTION_WALK + 10))
			end
			plateR[id] = R
		end
	end

	-- nodos dentro del radio de una plaza: misma altura que ella (unión de grupos)
	local parent = table.create(n)
	for id = 1, n do
		parent[id] = id
	end
	local function find(a: number): number
		while parent[a] ~= a do
			parent[a] = parent[parent[a]]
			a = parent[a]
		end
		return a
	end
	local remain = table.create(n, 0) -- tramo plano que queda al salir del nodo
	for id = 1, n do
		local R = plateR[id]
		if R <= 0 then
			continue
		end
		remain[id] = math.max(remain[id], R)
		local dist = { [id] = 0 }
		local stack = { id }
		while #stack > 0 do
			local u = table.remove(stack) :: number
			for _, e in nbr[u] do
				local v = e[1]
				local d = dist[u] + e[2]
				if e[3] == 0 and d < R and (dist[v] == nil or d < dist[v]) then
					dist[v] = d
					remain[v] = math.max(remain[v], R - d)
					local ra, rb = find(id), find(v)
					if ra ~= rb then
						parent[rb] = ra
					end
					table.insert(stack, v)
				end
			end
		end
	end

	-- cruces cuyos círculos se solapan: un solo cruce plano
	local plateList = {}
	for id = 1, n do
		if plateR[id] > 0 then
			table.insert(plateList, id)
		end
	end
	for i = 1, #plateList do
		local a = plateList[i]
		for j = i + 1, #plateList do
			local b = plateList[j]
			if (nx[a] - nx[b]) ^ 2 + (nz[a] - nz[b]) ^ 2 < math.max(plateR[a], plateR[b]) ^ 2 then
				local ra, rb = find(a), find(b)
				if ra ~= rb then
					parent[rb] = ra
				end
			end
		end
	end

	-- altura de cada grupo = media de sus nodos
	local gsum, gcnt = {}, {}
	for id = 1, n do
		local g = find(id)
		gsum[g] = (gsum[g] or 0) + h[id]
		gcnt[g] = (gcnt[g] or 0) + 1
	end
	local gh: { [number]: number } = {}
	for g, s in gsum do
		gh[g] = s / gcnt[g]
	end

	-- 3. pendiente máxima: cada arista acerca sus extremos hasta cumplirla
	local edges = {}
	for a = 1, n do
		for _, e in nbr[a] do
			local b = e[1]
			if a < b then
				local ga, gb = find(a), find(b)
				if ga ~= gb then
					local flat = math.min(remain[a] + remain[b], e[2])
					table.insert(edges, { ga, gb, MAX_GRADE * (e[2] - flat) + 0.02 })
				end
			end
		end
	end
	-- calles que se pisan sin cruzarse (paralelas muy juntas, ramales): su asfalto debe quedar a
	-- ras, o habría un muro entre las dos. Solo los puentes pueden pasar por encima de otra calle.
	local nodeRoads: { [number]: { [number]: boolean } } = {}
	for i, ids in roadNodes do
		for _, id in ids do
			nodeRoads[id] = nodeRoads[id] or {}
			nodeRoads[id][i] = true
		end
	end
	local HASH = 128
	local segHash: { [number]: { { number } } } = {}
	for i, road in roads do
		if road.b then
			continue
		end
		local ids = roadNodes[i]
		for j = 2, #ids do
			local a, b = ids[j - 1], ids[j]
			local pad = road.w
			for cx = (math.min(nx[a], nx[b]) - pad) // HASH, (math.max(nx[a], nx[b]) + pad) // HASH do
				for cz = (math.min(nz[a], nz[b]) - pad) // HASH, (math.max(nz[a], nz[b]) + pad) // HASH do
					local k = cx * 100000 + cz
					segHash[k] = segHash[k] or {}
					table.insert(segHash[k], { a, b, road.w, i })
				end
			end
		end
	end
	-- nodos a menos de `limit` de u por la red (si ya están unidos cerca, no es un choque)
	local function near(u: number, limit: number): { [number]: boolean }
		local dist = { [u] = 0 }
		local stack = { u }
		while #stack > 0 do
			local v = table.remove(stack) :: number
			for _, e in nbr[v] do
				local d = dist[v] + e[2]
				if d <= limit and (dist[e[1]] == nil or d < dist[e[1]]) then
					dist[e[1]] = d
					table.insert(stack, e[1])
				end
			end
		end
		local set = {}
		for id in dist do
			set[id] = true
		end
		return set
	end
	local soft = 0
	for u = 1, n do
		local hk = (nx[u] // HASH) * 100000 + nz[u] // HASH
		local best: { number }? = nil
		local bestD = math.huge
		for _, sg in segHash[hk] or {} do
			if nodeRoads[u][sg[4]] then
				continue
			end
			local a, b = sg[1], sg[2]
			local dx, dz = nx[b] - nx[a], nz[b] - nz[a]
			local len2 = dx * dx + dz * dz
			local t = if len2 > 0
				then math.clamp(((nx[u] - nx[a]) * dx + (nz[u] - nz[a]) * dz) / len2, 0, 1)
				else 0
			local d = math.sqrt((nx[u] - nx[a] - dx * t) ^ 2 + (nz[u] - nz[a] - dz * t) ^ 2)
			if d < (maxW[u] + sg[3]) / 2 and d < bestD then
				bestD = d
				local other = if t < 0.5 then a else b
				best = { other, math.sqrt((nx[u] - nx[other]) ^ 2 + (nz[u] - nz[other]) ^ 2) }
			end
		end
		if best and near(u, 2 * maxW[u] + 40)[best[1]] then
			best = nil
		end
		if best then
			local ga, gb = find(u), find(best[1])
			if ga ~= gb then
				soft += 1
				table.insert(edges, { ga, gb, 0.3 + 0.03 * best[2] })
			end
		end
	end

	local worst = 0
	for _ = 1, GRADE_PASSES do
		worst = 0
		for _, e in edges do
			local a, b, allowed = e[1], e[2], e[3]
			local d = gh[b] - gh[a]
			local excess = math.abs(d) - allowed
			if excess > 0 then
				worst = math.max(worst, excess)
				-- el grupo más grande se mueve menos
				local wa, wb = gcnt[a], gcnt[b]
				local s = if d > 0 then 1 else -1
				gh[a] += s * excess * wb / (wa + wb)
				gh[b] -= s * excess * wa / (wa + wb)
			end
		end
		if worst < 0.05 then
			break
		end
	end
	for id = 1, n do
		h[id] = gh[find(id)]
	end

	-- 4. tramos con su perfil
	local segs: { [number]: { Seg } } = {}
	local bridges: { [number]: { number } } = {}
	local stepMax, nSeg = 0, 0
	for i, road in roads do
		local ids = roadNodes[i]
		if road.b then
			bridges[i] = { h[ids[1]], h[ids[#ids]] }
			continue
		end
		local list = {}
		local p = road.p
		for j = 2, #ids do
			local a, b = ids[j - 1], ids[j]
			if a == b then
				continue
			end
			local ax, az, bx, bz = p[2 * j - 3], p[2 * j - 2], p[2 * j - 1], p[2 * j]
			local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
			local fa, fb = remain[a], remain[b]
			if find(a) == find(b) then
				fa, fb = len / 2, len / 2
			elseif fa + fb > len then
				local k = len / (fa + fb)
				fa, fb = fa * k, fb * k
			end
			local run = len - fa - fb
			if run > 0.1 then
				stepMax = math.max(stepMax, math.abs(h[b] - h[a]) / run)
			end
			nSeg += 1
			table.insert(list, {
				road = i,
				ax = ax,
				az = az,
				bx = bx,
				bz = bz,
				ha = h[a],
				hb = h[b],
				fa = fa,
				fb = fb,
				len = len,
				na = a,
				nb = b,
			})
		end
		segs[i] = list
	end

	local plates: { Plate } = {}
	local plateAt: { [number]: Plate } = {}
	for id = 1, n do
		if plateR[id] > 0 then
			local pl = {
				x = nx[id],
				z = nz[id],
				h = h[id],
				r = maxW[id] * 0.575,
				node = id,
				width = maxW[id],
			}
			table.insert(plates, pl)
			plateAt[id] = pl
		end
	end

	local groups = 0
	local biggest = 0
	for _, c in gcnt do
		if c > 1 then
			groups += 1
			biggest = math.max(biggest, c)
		end
	end
	return {
		segs = segs,
		net = { x = nx, z = nz, h = h, nbr = nbr, maxW = maxW, plateR = plateR },
		bridges = bridges,
		plates = plates,
		plateAt = plateAt,
		degree = degree,
		nodeOf = function(x: number, z: number): number?
			return nodeIndex[key(x, z)]
		end,
		stats = {
			nodes = n,
			segs = nSeg,
			plates = #plates,
			groups = groups,
			biggestGroup = biggest,
			maxGrade = stepMax,
			unresolved = worst,
			touching = soft,
		},
	}
end

-- Aplana el relieve (la rejilla de alturas) bajo las calles: debajo de la calzada y las aceras
-- queda justo por debajo del asfalto y, en un margen alrededor, se funde con el terreno original.
-- No toca el mar ni los puertos (muelles y puentes quedan sobre el agua).
-- Bajo el asfalto el terreno queda 1.5 studs por debajo; fuera de la calzada (aceras y alrededor)
-- queda a la altura de la acera (edgeLevel), para que la acera no parezca un muro sobre el césped.
-- Lo que sobresale por encima del asfalto lo quita después el despeje de MapService.
function RoadGraph.flatten(
	grid: any,
	graded: Graded,
	widthOf: (number) -> number,
	sidewalk: number,
	edgeLevel: (number) -> number
)
	local SHOULDER = 40
	local nxg, cell = grid.nx, grid.cell
	local orig = table.clone(grid.heights)
	local weight: { [number]: number } = {}
	local target: { [number]: number } = {}
	local function stamp(i: number, k: number, w: number, y: number)
		local idx = k * nxg + i + 1
		if orig[idx] < -0.5 then
			return -- mar y puertos: los muelles quedan sobre el agua
		end
		if w > (weight[idx] or 0) then
			weight[idx] = w
			target[idx] = y
		elseif w == 1 and weight[idx] == 1 then
			target[idx] = math.min(target[idx], y)
		end
	end
	local function area(
		x0: number,
		z0: number,
		x1: number,
		z1: number,
		fn: (number, number, number, number) -> ()
	)
		local i0 = math.max(0, math.floor((x0 - grid.originX) / cell))
		local i1 = math.min(nxg - 1, math.ceil((x1 - grid.originX) / cell))
		local k0 = math.max(0, math.floor((z0 - grid.originZ) / cell))
		local k1 = math.min(grid.nz - 1, math.ceil((z1 - grid.originZ) / cell))
		for k = k0, k1 do
			for i = i0, i1 do
				fn(i, k, grid.originX + i * cell, grid.originZ + k * cell)
			end
		end
	end
	local function weightFor(d: number, core: number): number
		if d <= core then
			return 1
		end
		local t = (d - core) / SHOULDER
		if t >= 1 then
			return 0
		end
		return 1 - t * t * (3 - 2 * t)
	end

	for road, list in graded.segs do
		local w = widthOf(road)
		local core = w / 2 + sidewalk + cell * 0.75
		local reach = core + SHOULDER
		for _, s in list do
			local dx, dz = s.bx - s.ax, s.bz - s.az
			local len2 = dx * dx + dz * dz
			area(
				math.min(s.ax, s.bx) - reach,
				math.min(s.az, s.bz) - reach,
				math.max(s.ax, s.bx) + reach,
				math.max(s.az, s.bz) + reach,
				function(i, k, x, z)
					local t = if len2 > 0
						then math.clamp(((x - s.ax) * dx + (z - s.az) * dz) / len2, 0, 1)
						else 0
					local d = math.sqrt((x - s.ax - dx * t) ^ 2 + (z - s.az - dz * t) ^ 2)
					local wgt = weightFor(d, core)
					if wgt > 0 then
						local y = RoadGraph.heightAlong(s, t * s.len)
						stamp(i, k, wgt, if d <= w / 2 - 1 then y - 1.5 else y + edgeLevel(road))
					end
				end
			)
		end
	end
	for _, pl in graded.plates do
		local core = pl.r + sidewalk + cell * 0.75
		local reach = core + SHOULDER
		area(pl.x - reach, pl.z - reach, pl.x + reach, pl.z + reach, function(i, k, x, z)
			local d = math.sqrt((x - pl.x) ^ 2 + (z - pl.z) ^ 2)
			local wgt = weightFor(d, core)
			if wgt > 0 then
				stamp(i, k, wgt, if d <= pl.r - 1 then pl.h - 1.5 else pl.h + edgeLevel(0))
			end
		end)
	end
	local changed = 0
	for idx, wgt in weight do
		local y = orig[idx] + (target[idx] - orig[idx]) * wgt
		if math.abs(y - orig[idx]) > 0.01 then
			changed += 1
		end
		grid.heights[idx] = y
	end
	return changed
end

return RoadGraph
