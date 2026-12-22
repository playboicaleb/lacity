--!strict
-- Superficie continua de las calles (sin APIs de Roblox, se prueba fuera del juego).
--
-- En vez de poner un bloque por tramo (que deja huecos en las curvas y en los cruces), la red se
-- recorre en "cintas": cada calle entre dos cruces es una sola cinta cuyos bordes se unen en
-- inglete en cada curva, y cada cruce es un polígono que encaja exactamente con los extremos de
-- todas las cintas que llegan. Dos piezas vecinas comparten sus vértices: no puede haber huecos
-- ni escalones entre ellas.

local RoadMesh = {}

export type P3 = { number } -- { x, y, z }

export type Section = {
	lanes: number,
	lane: number,
	walk: number,
	median: number,
	parking: number,
	radius: number,
}
export type Seg = {
	section: Section?,
	a: P3,
	b: P3,
	hwA: number, -- medio ancho de la calzada en cada extremo
	hwB: number,
	nA: { number }, -- vector lateral (x, z) en cada extremo, ya escalado para el inglete
	nB: { number },
	road: number,
	s0: number, -- distancia desde el principio de la cinta
	s1: number,
	chainLen: number,
	walk: boolean,
	walkWidth: number,
	boulevard: boolean,
}

export type Arm = {
	section: Section?,
	p: P3,
	u: { number },
	hw: number,
	road: number,
	node: number,
	cross: boolean,
	walk: boolean,
	walkWidth: number,
	boulevard: boolean,
}

export type Mesh = {
	quads: { { kind: string, p: { P3 }, road: number?, start: number?, finish: number?, length: number? } }, -- L0, R0, R1, L1
	tris: { { kind: string, p: { P3 }, road: number?, node: number? } }, -- road (remate) o node (cruce)
	segs: { Seg },
	arms: { Arm },
	junctions: { { p: P3, r: number, node: number? } },
	stats: { [string]: number },
}

export type Boulevard = { x: number, z: number, width: number, walk: number }

function RoadMesh.build(
	graded: any,
	streets: any,
	sidewalk: number,
	noSidewalk: { [string]: boolean },
	pilot: Boulevard?,
	profiles: any?
): Mesh
	local net = graded.net
	local nx, nz, h, nbr, plateR = net.x, net.z, net.h, net.nbr, net.plateR
	local n = #nx
	local roads = streets.roads

	-- aristas de calle (sin puentes) de cada nodo
	local function arms(id: number): { { number } }
		local out = {}
		for _, e in nbr[id] do
			if e[3] == 0 then
				table.insert(out, e)
			end
		end
		return out
	end
	local isJunction = table.create(n, false)
	local isCross = table.create(n, false) -- cruce con polígono (3+ calles o curva cerrada)
	for id = 1, n do
		local k = #arms(id)
		isJunction[id] = k ~= 2 or plateR[id] > 0
		isCross[id] = k >= 3 or (k == 2 and plateR[id] > 0)
	end

	-- 1. cintas: recorridos de nodo de cruce a nodo de cruce
	type Chain = { nodes: { number }, w: { number }, road: { number }, walkWidth: number, boulevard: boolean }
	local chains: { Chain } = {}
	local used: { [number]: boolean } = {}
	local function ekey(a: number, b: number): number
		return if a < b then a * 1000000 + b else b * 1000000 + a
	end
	local function walk(start: number, e: { number })
		local c: Chain = { nodes = { start }, w = {}, road = {}, walkWidth = sidewalk, boulevard = false }
		local prev, cur, edge = start, e[1], e
		while true do
			used[ekey(prev, cur)] = true
			table.insert(c.nodes, cur)
			table.insert(c.w, edge[4])
			table.insert(c.road, edge[5])
			if isJunction[cur] or cur == start then
				break
			end
			local nextE = nil
			for _, f in arms(cur) do
				if f[1] ~= prev and not used[ekey(cur, f[1])] then
					nextE = f
					break
				end
			end
			if not nextE then
				break
			end
			prev, cur, edge = cur, nextE[1], nextE
		end
		table.insert(chains, c)
	end
	for id = 1, n do
		if isJunction[id] then
			for _, e in arms(id) do
				if not used[ekey(id, e[1])] then
					walk(id, e)
				end
			end
		end
	end
	for id = 1, n do -- anillos sin cruces
		for _, e in arms(id) do
			if not used[ekey(id, e[1])] then
				walk(id, e)
			end
		end
	end

	-- El piloto afecta solo a la cinta entre los dos cruces que rodean el punto.
	-- Un mismo identificador OSM puede continuar por varias manzanas.
	if pilot then
		local best: Chain? = nil
		local limit = 12 ^ 2
		for _, chain in chains do
			for i, r in chain.road do
				if roads[r].k ~= "primary" then
					continue
				end
				local a, b = chain.nodes[i], chain.nodes[i + 1]
				local x, z = pilot.x - nx[a], pilot.z - nz[a]
				local dx, dz = nx[b] - nx[a], nz[b] - nz[a]
				local t = math.clamp((x * dx + z * dz) / math.max(dx * dx + dz * dz, 0.001), 0, 1)
				local dist = (x - t * dx) ^ 2 + (z - t * dz) ^ 2
				if dist < limit then
					best, limit = chain, dist
				end
			end
		end
		if best and isCross[best.nodes[1]] and isCross[best.nodes[#best.nodes]] then
			best.walkWidth = pilot.walk
			best.boulevard = true
			for i in best.w do
				best.w[i] = pilot.width
			end
		end
	end

	-- 2. distancia de corte de cada brazo en su cruce (que los brazos no se pisen)
	-- brazo = (nodo de cruce, cinta, extremo)
	type ArmInfo = { chain: Chain, atStart: boolean, u: { number }, hw: number, d: number }
	local armsAt: { [number]: { ArmInfo } } = {}
	for _, c in chains do
		for _, atStart in { true, false } do
			local j = if atStart then 1 else #c.nodes
			local node = c.nodes[j]
			if isCross[node] then
				local other = c.nodes[if atStart then 2 else #c.nodes - 1]
				local ux, uz = nx[other] - nx[node], nz[other] - nz[node]
				local len = math.sqrt(ux * ux + uz * uz)
				if len > 0 then
					armsAt[node] = armsAt[node] or {}
					table.insert(armsAt[node], {
						chain = c,
						atStart = atStart,
						u = { ux / len, uz / len },
						hw = (if atStart then c.w[1] else c.w[#c.w]) / 2,
						d = 0,
					})
				end
			end
		end
	end
	for id, list in armsAt do
		local maxHw = 0
		for _, a in list do
			maxHw = math.max(maxHw, a.hw)
		end
		for _, a in list do
			local d = maxHw + 3
			for _, b in list do
				if a ~= b then
					local cos = math.clamp(a.u[1] * b.u[1] + a.u[2] * b.u[2], -1, 1)
					local sin = math.sqrt(1 - cos * cos)
					-- Dos brazos casi opuestos continúan la calle. Tratar el ángulo
					-- como una horquilla corta el ramal entero en las Y estrechas.
					local continuation = profiles and profiles.inside(nx[id], nz[id]) and cos < -0.85
					if sin > 0.05 and not continuation then
						-- donde el borde de b corta el de a, medido sobre a
						-- también su acera: la acera de una calle no pisa la calzada de otra
						d = math.max(d, (b.hw + b.chain.walkWidth) / sin + a.hw * math.abs(cos) / sin + 1)
					end
				end
			end
			a.d = math.min(d, maxHw * 4 + sidewalk + 10)
		end
	end
	local cutOf: { [Chain]: { number } } = {}
	for _, list in armsAt do
		for _, a in list do
			local cut = cutOf[a.chain] or { 0, 0 }
			cutOf[a.chain] = cut
			cut[if a.atStart then 1 else 2] = a.d
		end
	end

	-- Si dos salidas comparten la boca, comparten también la pendiente
	-- inicial. De lo contrario la acera de una queda elevada sobre la otra.
	local commonGrade: { [Chain]: { [number]: number } } = {}
	if profiles then
		local function grade(a: ArmInfo)
			local nodes = a.chain.nodes
			local length = 0
			for j = 2, #nodes do
				local x, z = nx[nodes[j]] - nx[nodes[j - 1]], nz[nodes[j]] - nz[nodes[j - 1]]
				length += math.sqrt(x * x + z * z)
			end
			local cuts = cutOf[a.chain]
			local rise = (h[nodes[#nodes]] - h[nodes[1]]) * (if a.atStart then 1 else -1)
			return math.clamp(rise / math.max(1, length - cuts[1] - cuts[2]), -0.12, 0.12)
		end
		for id, list in armsAt do
			if not profiles.inside(nx[id], nz[id]) then
				continue
			end
			for i, a in list do
				for j = i + 1, #list do
					local b = list[j]
					if a.u[1] * b.u[1] + a.u[2] * b.u[2] > math.cos(math.rad(5)) then
						local slope = (grade(a) + grade(b)) / 2
						for _, arm in { a, b } do
							commonGrade[arm.chain] = commonGrade[arm.chain] or {}
							commonGrade[arm.chain][if arm.atStart then 1 else 2] = slope
						end
					end
				end
			end
		end
	end
	-- 3. geometría de cada cinta
	local mesh: Mesh = { quads = {}, tris = {}, segs = {}, arms = {}, junctions = {}, stats = {} }
	-- punto a distancia s de una polilínea {x, z}: devuelve x, z, índice del tramo
	local skipped = 0
	for _, c in chains do
		local cut = cutOf[c] or { 0, 0 }
		local pts = {}
		local cum = { 0 }
		for j, id in c.nodes do
			pts[j] = { nx[id], nz[id], h[id] }
			if j > 1 then
				cum[j] = cum[j - 1]
					+ math.sqrt((pts[j][1] - pts[j - 1][1]) ^ 2 + (pts[j][2] - pts[j - 1][2]) ^ 2)
			end
		end
		local total = cum[#cum]
		-- Conservamos las bocas originales para que el piloto encaje con la red exterior.
		local styled = profiles ~= nil
		if profiles then
			for _, pt in pts do
				if not profiles.inside(pt[1], pt[2]) then
					styled = false
					break
				end
			end
			for _, r in c.road do
				if noSidewalk[roads[r].k] then
					styled = false
					break
				end
			end
		end
		local section: Section? = nil
		if styled then
			local profile = profiles.select(
				roads[c.road[1]].k,
				(pts[1][3] + pts[#pts][3]) / 2,
				math.abs(pts[1][3] - pts[#pts][3]) / math.max(total, 1),
				c.boulevard
			)
			section = profile
			c.walkWidth = profile.walk
			for i in c.w do
				c.w[i] = profile.lanes * profile.lane + profile.median + 2 * profile.parking
			end
		end
		local s0, s1 = cut[1], total - cut[2]
		local hStart, hEnd = h[c.nodes[1]], h[c.nodes[#c.nodes]]
		if s1 - s0 < 0.5 then
			-- la cinta cabe entera dentro de sus cruces: los polígonos se tocan sin ella
			skipped += 1
			local mid = (s0 + s1) / 2
			s0, s1 = mid, mid
		end
		-- vértices de la cinta: corte inicial, nodos intermedios, corte final
		local verts = {} -- { x, z, y, hw }
		local function at(s: number, y: number?): { number }
			for j = 2, #pts do
				if s <= cum[j] or j == #pts then
					local seg = cum[j] - cum[j - 1]
					local t = if seg > 0 then math.clamp((s - cum[j - 1]) / seg, 0, 1) else 0
					local x = pts[j - 1][1] + (pts[j][1] - pts[j - 1][1]) * t
					local z = pts[j - 1][2] + (pts[j][2] - pts[j - 1][2]) * t
					local yy = y or (pts[j - 1][3] + (pts[j][3] - pts[j - 1][3]) * t)
					return { x, z, yy, c.w[j - 1] / 2, j - 1 }
				end
			end
			return { pts[1][1], pts[1][2], pts[1][3], c.w[1] / 2, 1 }
		end
		table.insert(verts, at(s0, if cut[1] > 0 then hStart else nil))
		for j = 2, #pts - 1 do
			if cum[j] > s0 + 0.5 and cum[j] < s1 - 0.5 then
				table.insert(verts, { pts[j][1], pts[j][2], pts[j][3], (c.w[j - 1] + c.w[j]) / 4, j })
			end
		end
		if s1 > s0 then
			table.insert(verts, at(s1, if cut[2] > 0 then hEnd else nil))
		end
		-- Un remate más corto que media transición no tiene muestra interior.
		-- Si acaba libre dentro de la otra boca, nivelar también su último vértice.
		local shared = commonGrade[c]
		if styled and shared and #verts >= 2 and s1 - s0 <= profiles.transition / 2 then
			if shared[1] and not isCross[c.nodes[#c.nodes]] then
				for i = 2, #verts do
					local dist = if i == #verts then s1 - s0 else cum[verts[i][5]] - s0
					verts[i][3] = hStart + shared[1] * dist
				end
			elseif shared[2] and not isCross[c.nodes[1]] then
				for i = 1, #verts - 1 do
					local dist = if i == 1 then s1 - s0 else s1 - cum[verts[i][5]]
					verts[i][3] = hEnd + shared[2] * dist
				end
			end
		end
		-- Filtro de 40 studs sobre la rasante, manteniendo las cotas de ambos cruces.
		if styled and #verts >= 2 and s1 - s0 > profiles.transition then
			local d = profiles.transition / 2
			-- Interpolar entre bocas recortadas, no sobre los nodos bajo el cruce.
			local stations = { s0 }
			for j = 2, #pts - 1 do
				if cum[j] > s0 + 0.5 and cum[j] < s1 - 0.5 then
					table.insert(stations, cum[j])
				end
			end
			table.insert(stations, s1)
			local function height(t: number)
				if t <= s0 then
					return verts[1][3]
				end
				if t >= s1 then
					return verts[#verts][3]
				end
				for i = 2, #stations do
					if t <= stations[i] then
						local f = (t - stations[i - 1]) / (stations[i] - stations[i - 1])
						return verts[i - 1][3] * (1 - f) + verts[i][3] * f
					end
				end
				return verts[#verts][3]
			end
			local smooth = { verts[1] }
			local samples = { s0 + d, s1 - d }
			for j = 2, #pts - 1 do
				if cum[j] > s0 + 0.5 and cum[j] < s1 - 0.5 then
					table.insert(samples, cum[j])
				end
			end
			table.sort(samples)
			local prev = s0
			for _, t in samples do
				if t - prev < 0.5 then
					continue
				end
				local v = at(t)
				local original = height(t)
				v[3] = original + math.clamp((height(t - d) - 2 * original + height(t + d)) / 4, -0.25, 0.25)
				if shared and shared[1] and t - s0 <= d + 0.01 then
					v[3] = hStart + shared[1] * (t - s0)
				elseif shared and shared[2] and s1 - t <= d + 0.01 then
					v[3] = hEnd + shared[2] * (s1 - t)
				end
				table.insert(smooth, v)
				prev = t
			end
			table.insert(smooth, verts[#verts])
			verts = smooth
		end
		-- vector lateral con inglete en cada vértice
		local nrm = {}
		for k, v in verts do
			local px, pz, qx, qz
			if k > 1 then
				px, pz = v[1] - verts[k - 1][1], v[2] - verts[k - 1][2]
			end
			if k < #verts then
				qx, qz = verts[k + 1][1] - v[1], verts[k + 1][2] - v[2]
			end
			px, pz = px or qx, pz or qz
			qx, qz = qx or px, qz or pz
			if not px then
				-- cinta de un solo punto: dirección del tramo de la polilínea
				local j = math.clamp(v[5], 1, #pts - 1)
				px, pz = pts[j + 1][1] - pts[j][1], pts[j + 1][2] - pts[j][2]
				qx, qz = px, pz
			end
			local lp = math.max(1e-6, math.sqrt(px * px + pz * pz))
			local lq = math.max(1e-6, math.sqrt(qx * qx + qz * qz))
			local ax, az = -pz / lp, px / lp
			local bx, bz = -qz / lq, qx / lq
			local mx, mz = ax + bx, az + bz
			local lm = math.sqrt(mx * mx + mz * mz)
			if lm < 1e-3 then
				mx, mz = ax, az
			else
				mx, mz = mx / lm, mz / lm
			end
			local scale = 1 / math.max(0.5, mx * ax + mz * az)
			nrm[k] = { mx * scale, mz * scale, px / lp, pz / lp }
		end
		local walkable = true
		for _, r in c.road do
			if noSidewalk[roads[r].k] then
				walkable = false
			end
		end
		-- puntos de corte para los polígonos de los cruces
		for e = 1, 2 do
			local node = if e == 1 then c.nodes[1] else c.nodes[#c.nodes]
			if isCross[node] and #verts > 0 then
				local v = if e == 1 then verts[1] else verts[#verts]
				local m = if e == 1 then nrm[1] else nrm[#verts]
				local sign = if e == 1 then 1 else -1
				table.insert(mesh.arms, {
					p = { v[1], v[3], v[2] },
					u = { m[3] * sign, m[4] * sign }, -- hacia fuera del cruce
					hw = v[4],
					road = c.road[if e == 1 then 1 else #c.road],
					node = node,
					cross = #arms(node) >= 3 and (not profiles or s1 - s0 >= 40),
					walk = walkable,
					walkWidth = c.walkWidth,
					section = section,
					boulevard = c.boulevard,
				})
			end
		end
		local run = 0
		local first = #mesh.segs + 1
		local firstQuad = #mesh.quads + 1
		for k = 2, #verts do
			local a, b = verts[k - 1], verts[k]
			local na, nb = nrm[k - 1], nrm[k]
			local L0 = { a[1] + na[1] * a[4], a[3], a[2] + na[2] * a[4] }
			local R0 = { a[1] - na[1] * a[4], a[3], a[2] - na[2] * a[4] }
			local L1 = { b[1] + nb[1] * b[4], b[3], b[2] + nb[2] * b[4] }
			local R1 = { b[1] - nb[1] * b[4], b[3], b[2] - nb[2] * b[4] }
			table.insert(
				mesh.quads,
				{ kind = "road", road = c.road[math.clamp(b[5], 1, #c.road)], p = { L0, R0, R1, L1 } }
			)
			if walkable then
				for _, side in { 1, -1 } do
					local function off(v: { number }, m: { number }, d: number): P3
						return { v[1] + side * m[1] * d, v[3], v[2] + side * m[2] * d }
					end
					table.insert(mesh.quads, {
						kind = "walk",
						start = run,
						road = c.road[math.clamp(b[5], 1, #c.road)],
						p = {
							off(a, na, a[4] + c.walkWidth),
							off(a, na, a[4]),
							off(b, nb, b[4]),
							off(b, nb, b[4] + c.walkWidth),
						},
					})
				end
			end
			local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
			table.insert(mesh.segs, {
				a = { a[1], a[3], a[2] },
				b = { b[1], b[3], b[2] },
				hwA = a[4],
				hwB = b[4],
				nA = { na[1], na[2] },
				nB = { nb[1], nb[2] },
				road = c.road[math.clamp(b[5], 1, #c.road)],
				s0 = run,
				s1 = run + len,
				chainLen = 0,
				walk = walkable,
				walkWidth = c.walkWidth,
				section = section,
				boulevard = c.boulevard,
			})
			run += len
			if profiles and walkable then
				for i = #mesh.quads - 1, #mesh.quads do
					mesh.quads[i].finish = run
				end
			end
		end
		if profiles then
			for i = firstQuad, #mesh.quads do
				mesh.quads[i].length = run
			end
		end
		for k = first, #mesh.segs do
			mesh.segs[k].chainLen = run
		end
	end

	-- 4. polígono de cada cruce: los brazos ordenados por ángulo; cada brazo aporta su boca
	-- (los dos vértices de su cinta) y entre dos brazos seguidos se cierra la esquina.
	-- Todo en abanico desde el centro, así que no puede quedar ningún hueco dentro.
	local byNode: { [number]: { Arm } } = {}
	for _, arm in mesh.arms do
		byNode[arm.node] = byNode[arm.node] or {}
		table.insert(byNode[arm.node], arm)
	end
	local polys = 0
	for node, list in byNode do
		if #list < 2 then
			continue
		end
		table.sort(list, function(a, b)
			return math.atan2(a.u[2], a.u[1]) < math.atan2(b.u[2], b.u[1])
		end)
		local cx, cz, y = nx[node], nz[node], h[node]
		local center = { cx, y, cz }
		local r = 0
		local mouths = {}
		for k, arm in list do
			-- lado derecho e izquierdo (giro antihorario) de la boca
			local px, pz = -arm.u[2], arm.u[1]
			local p = arm.p
			mouths[k] = {
				{ p[1] - px * arm.hw, y, p[3] - pz * arm.hw },
				{ p[1] + px * arm.hw, y, p[3] + pz * arm.hw },
			}
			r = math.max(r, math.sqrt((p[1] - cx) ^ 2 + (p[3] - cz) ^ 2) + arm.hw)
		end
		for k = 1, #list do
			local a, b = list[k], list[k % #list + 1]
			local m, nextM = mouths[k], mouths[k % #list + 1]
			table.insert(mesh.tris, { kind = "road", node = node, p = { center, m[1], m[2] } })
			-- hueco entre dos brazos seguidos (giro antihorario de a hacia b)
			local gap = math.atan2(b.u[2], b.u[1]) - math.atan2(a.u[2], a.u[1])
			if gap <= 0 then
				gap += 2 * math.pi
			end
			local pa = { -a.u[2], a.u[1] } -- lado izquierdo de a (hacia b)
			local pb = { b.u[2], -b.u[1] } -- lado derecho de b (hacia a)
			local bothWalk = a.walk and b.walk and (not profiles or gap > math.rad(5))
			-- Redondeo tangente: arco circular inscrito entre las dos rectas del bordillo.
			if
				profiles
				and profiles.inside(cx, cz)
				and bothWalk
				and gap > math.rad(45)
				and gap < math.rad(150)
			then
				local A, D = m[2], nextM[1]
				local dx, dz = D[1] - A[1], D[3] - A[3]
				local sin = math.sin(gap)
				local da = (dz * b.u[1] - dx * b.u[2]) / sin
				local db = (dz * a.u[1] - dx * a.u[2]) / sin
				local radius = math.max(
					if a.section then a.section.radius else 12,
					if b.section then b.section.radius else 12
				)
				local offset = radius / math.tan(gap / 2)
				if math.min(da, db) >= offset then
					local ox, oz =
						A[1] - a.u[1] * (da - offset) + pa[1] * radius,
						A[3] - a.u[2] * (da - offset) + pa[2] * radius
					local prev = A
					local outer = { A[1] + pa[1] * a.walkWidth, y, A[3] + pa[2] * a.walkWidth }
					local function join(pt: P3, out: P3)
						table.insert(mesh.tris, { kind = "road", node = node, p = { center, prev, pt } })
						table.insert(mesh.quads, { kind = "corner", p = { prev, outer, out, pt } })
						prev, outer = pt, out
					end
					for i = 0, 5 do
						local theta = math.atan2(pa[2], pa[1]) + (gap - math.pi) * i / 5
						local ux, uz = math.cos(theta), math.sin(theta)
						local w = math.min(radius - 1, a.walkWidth + (b.walkWidth - a.walkWidth) * i / 5)
						join(
							{ ox - ux * radius, y, oz - uz * radius },
							{ ox - ux * (radius - w), y, oz - uz * (radius - w) }
						)
					end
					join(D, { D[1] + pb[1] * b.walkWidth, y, D[3] + pb[2] * b.walkWidth })
					continue
				end
			end
			if gap <= math.rad(185) then
				-- esquina interior: un triángulo de asfalto y un trozo de acera que une las dos aceras
				table.insert(mesh.tris, { kind = "road", node = node, p = { center, m[2], nextM[1] } })
				local B = { m[2][1] + pa[1] * a.walkWidth, y, m[2][3] + pa[2] * a.walkWidth }
				local C = { nextM[1][1] + pb[1] * b.walkWidth, y, nextM[1][3] + pb[2] * b.walkWidth }
				-- en cruces muy cerrados las dos aceras ya se tocan: no se añade una esquina cruzada
				local open = (C[1] - B[1]) * (nextM[1][1] - m[2][1]) + (C[3] - B[3]) * (nextM[1][3] - m[2][3])
					> 0
				if bothWalk and open then
					table.insert(
						mesh.quads,
						{ kind = "corner", src = "esquina", node = node, p = { m[2], B, C, nextM[1] } }
					)
				end
			else
				-- lado de fuera de una curva o de un cruce en Y: el asfalto da la vuelta en arco
				-- (antes un solo triángulo cubría el lado contrario y aquí quedaba un hueco)
				local hw = math.max(a.hw, b.hw)
				local a0 = math.atan2(pa[2], pa[1])
				local span = gap - math.pi
				local steps = math.max(1, math.ceil(span / math.rad(30)))
				local path = { { m[2], pa } }
				for i = 0, steps do
					local ang = a0 + span * i / steps
					local dir = { math.cos(ang), math.sin(ang) }
					table.insert(path, { { cx + dir[1] * hw, y, cz + dir[2] * hw }, dir })
				end
				table.insert(path, { nextM[1], pb })
				for i = 2, #path do
					local p0, p1 = path[i - 1], path[i]
					table.insert(mesh.tris, { kind = "road", node = node, p = { center, p0[1], p1[1] } })
					if bothWalk then
						local delta = (b.walkWidth - a.walkWidth) / (#path - 1)
						local w0 = a.walkWidth + delta * (i - 2)
						local w1 = w0 + delta
						local o0 = { p0[1][1] + p0[2][1] * w0, y, p0[1][3] + p0[2][2] * w0 }
						local o1 = { p1[1][1] + p1[2][1] * w1, y, p1[1][3] + p1[2][2] * w1 }
						table.insert(
							mesh.quads,
							{ kind = "corner", src = "arco", node = node, p = { o0, p0[1], p1[1], o1 } }
						)
					end
				end
			end
		end
		table.insert(mesh.junctions, { p = center, r = r, node = node })
		polys += 1
	end
	-- 5. calles sin salida: la calzada acaba en semicírculo con su acera alrededor
	-- (antes acababa en un corte recto en mitad del césped)
	local deadEnds = 0
	for _, c in chains do
		for e = 1, 2 do
			local node = if e == 1 then c.nodes[1] else c.nodes[#c.nodes]
			local other = if e == 1 then c.nodes[2] else c.nodes[#c.nodes - 1]
			if #nbr[node] ~= 1 or not other then
				continue
			end
			local ux, uz = nx[node] - nx[other], nz[node] - nz[other]
			local len = math.sqrt(ux * ux + uz * uz)
			if len < 1e-3 then
				continue
			end
			ux, uz = ux / len, uz / len
			local hw = (if e == 1 then c.w[1] else c.w[#c.w]) / 2
			-- un ramal tan corto que queda dentro del cruce del otro extremo no lleva remate
			local total = 0
			for j = 2, #c.nodes do
				total += math.sqrt(
					(nx[c.nodes[j]] - nx[c.nodes[j - 1]]) ^ 2 + (nz[c.nodes[j]] - nz[c.nodes[j - 1]]) ^ 2
				)
			end
			local cut = cutOf[c] or { 0, 0 }
			if total - cut[if e == 1 then 2 else 1] < hw + sidewalk + 2 then
				continue
			end
			local y = h[node]
			local center = { nx[node], y, nz[node] }
			local walkable = true
			for _, r in c.road do
				if noSidewalk[roads[r].k] then
					walkable = false
				end
			end
			-- de la izquierda (-90°) a la derecha (+90°) pasando por delante
			local base = math.atan2(uz, ux)
			local prev = nil
			for i = 0, 6 do
				local ang = base + math.pi / 2 - math.pi * i / 6
				local dir = { math.cos(ang), math.sin(ang) }
				local pt = { center[1] + dir[1] * hw, y, center[3] + dir[2] * hw }
				if prev then
					table.insert(mesh.tris, { kind = "road", road = c.road[1], p = { center, prev[1], pt } })
					if walkable then
						local o0 =
							{ prev[1][1] + prev[2][1] * sidewalk, y, prev[1][3] + prev[2][2] * sidewalk }
						local o1 = { pt[1] + dir[1] * sidewalk, y, pt[3] + dir[2] * sidewalk }
						table.insert(
							mesh.quads,
							{ kind = "corner", src = "remate", road = c.road[1], p = { o0, prev[1], pt, o1 } }
						)
					end
				end
				prev = { pt, dir }
			end
			table.insert(mesh.junctions, { p = center, r = hw })
			deadEnds += 1
		end
	end
	-- 6. una esquina de acera que cae dentro del cruce de al lado (cruces muy juntos) se quita
	local near: { [number]: { any } } = {}
	for _, j in mesh.junctions do
		local k = (j.p[1] // 60) * 100000 + j.p[3] // 60
		near[k] = near[k] or {}
		table.insert(near[k], j)
	end
	local kept, dropped = {}, 0
	for _, q in mesh.quads do
		local node = (q :: any).node
		if node then
			local cx2 = (q.p[1][1] + q.p[2][1] + q.p[3][1] + q.p[4][1]) / 4
			local cz2 = (q.p[1][3] + q.p[2][3] + q.p[3][3] + q.p[4][3]) / 4
			local gx, gz = cx2 // 60, cz2 // 60
			local clash = false
			for ox = -1, 1 do
				for oz = -1, 1 do
					for _, j in near[(gx + ox) * 100000 + gz + oz] or {} do
						if j.node ~= node and (j.p[1] - cx2) ^ 2 + (j.p[3] - cz2) ^ 2 < (j.r + 2) ^ 2 then
							clash = true
						end
					end
				end
			end
			if clash then
				dropped += 1
				continue
			end
		end
		table.insert(kept, q)
	end
	mesh.quads = kept
	mesh.stats = {
		esquinasFuera = dropped,
		sinSalida = deadEnds,
		chains = #chains,
		quads = #mesh.quads,
		tris = #mesh.tris,
		cruces = polys,
		cortas = skipped,
	}
	return mesh
end

-- Aplana la rejilla del relieve bajo la superficie: 1.5 studs por debajo del asfalto bajo la
-- calzada, las aceras y un margen; se funde con el relieve en SHOULDER. No toca el mar.
function RoadMesh.flatten(grid: any, mesh: Mesh, sidewalk: number): number
	local SHOULDER = 40
	local nxg, cell = grid.nx, grid.cell
	local orig = table.clone(grid.heights)
	local weight: { [number]: number } = {}
	local target: { [number]: number } = {}
	local function stamp(i: number, k: number, w: number, y: number)
		local idx = k * nxg + i + 1
		if orig[idx] < -0.5 then
			return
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
	for _, s in mesh.segs do
		local core = math.max(s.hwA, s.hwB) + s.walkWidth + cell * 0.75
		local reach = core + SHOULDER
		local ax, ay, az, bx, by, bz = s.a[1], s.a[2], s.a[3], s.b[1], s.b[2], s.b[3]
		local dx, dz = bx - ax, bz - az
		local len2 = dx * dx + dz * dz
		area(
			math.min(ax, bx) - reach,
			math.min(az, bz) - reach,
			math.max(ax, bx) + reach,
			math.max(az, bz) + reach,
			function(i, k, x, z)
				local t = if len2 > 0 then math.clamp(((x - ax) * dx + (z - az) * dz) / len2, 0, 1) else 0
				local d = math.sqrt((x - ax - dx * t) ^ 2 + (z - az - dz * t) ^ 2)
				local wgt = weightFor(d, core)
				if wgt > 0 then
					stamp(i, k, wgt, ay + (by - ay) * t - 1.5)
				end
			end
		)
	end
	for _, j in mesh.junctions do
		local core = j.r + sidewalk + cell * 0.75
		local reach = core + SHOULDER
		area(j.p[1] - reach, j.p[3] - reach, j.p[1] + reach, j.p[3] + reach, function(i, k, x, z)
			local wgt = weightFor(math.sqrt((x - j.p[1]) ^ 2 + (z - j.p[3]) ^ 2), core)
			if wgt > 0 then
				stamp(i, k, wgt, j.p[2] - 1.5)
			end
		end)
	end
	local changed = 0
	for idx, wgt in weight do
		grid.heights[idx] = orig[idx] + (target[idx] - orig[idx]) * wgt
		changed += 1
	end
	return changed
end

return RoadMesh
