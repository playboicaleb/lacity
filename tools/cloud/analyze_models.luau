-- Diagnostico (codigo de la rama): errores visuales de las calles. Compara cada pieza de la
-- superficie (RoadMesh) con lo que hay de verdad en el juego: huecos, piezas torcidas, aceras
-- que faltan, calles sin salida, zócalos levantados y pasos de peatones encimados.
local _ = { __IDS__ }
local t0 = os.clock()
do -- ¿hacia dónde sube una WedgePart? (cara alta en +Z o en -Z)
	local w = Instance.new("WedgePart")
	w.Anchored = true
	w.Size = Vector3.new(4, 10, 10)
	w.CFrame = CFrame.new(0, 500, 0)
	w.Parent = workspace
	for _, zz in { -4, 4 } do
		local hit = workspace:Raycast(Vector3.new(0, 520, zz), Vector3.new(0, -40, 0))
		print("WEDGE z=", zz, "top y=", hit and hit.Position.Y - 500)
	end
	w:Destroy()
end
local MapService = require(game.ServerScriptService.Server.Services.MapService)
MapService.build()
print("BUILD", os.clock() - t0)
task.wait(3)
local mesh = MapService.lastMesh
local st = {}
for k, v in mesh.stats do
	table.insert(st, k .. "=" .. tostring(v))
end
print("MESH", table.concat(st, " "))
local SURF = { Road = true, Sidewalk = true, Bridge = true, Verge = true, Foundation = true, Plaza = true }
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
local function ground(x: number, y: number, z: number): (number?, string)
	local ex = {}
	for _ = 1, 8 do
		rp.FilterDescendantsInstances = ex
		local h = workspace:Raycast(Vector3.new(x, y + 12, z), Vector3.new(0, -40, 0), rp)
		if not h then
			return nil, "nada"
		end
		if h.Instance:IsA("Terrain") then
			return h.Position.Y, "Terrain"
		end
		if SURF[h.Instance.Name] then
			return h.Position.Y, h.Instance.Name
		end
		table.insert(ex, h.Instance)
	end
	return nil, "nada"
end
local count, ex = {}, {}
-- qué pieza de la malla tapa un punto (para saber de dónde sale cada acera encima del asfalto)
local qcell = {}
for i, q in mesh.quads do
	if q.kind ~= "road" then
		local k = (q.p[1][1] // 40) * 100000 + q.p[1][3] // 40
		qcell[k] = qcell[k] or {}
		table.insert(qcell[k], i)
	end
end
local function inside(q, x, z): boolean
	local pos, neg = false, false
	for i = 1, #q.p do
		local a, b = q.p[i], q.p[i % #q.p + 1]
		local c = (b[1] - a[1]) * (z - a[3]) - (b[3] - a[3]) * (x - a[1])
		if c > 0 then
			pos = true
		elseif c < 0 then
			neg = true
		end
	end
	return not (pos and neg)
end
local function owner(x: number, z: number): string
	local gx, gz = x // 40, z // 40
	for ox = -1, 1 do
		for oz = -1, 1 do
			for _, i in qcell[(gx + ox) * 100000 + gz + oz] or {} do
				local q = mesh.quads[i]
				if inside(q, x, z) then
					return q.src or q.kind
				end
			end
		end
	end
	return "?"
end
local function bad(kind: string, x: number, z: number, info: string)
	count[kind] = (count[kind] or 0) + 1
	ex[kind] = ex[kind] or {}
	if #ex[kind] < 8 then
		table.insert(ex[kind], ("%d,%d %s"):format(x, z, info))
	end
end
-- comprueba un punto de la superficie: debería haber `want` a la altura y
local function check(kind: string, x: number, y: number, z: number, want: string)
	count[kind .. "_n"] = (count[kind .. "_n"] or 0) + 1
	local gy, what = ground(x, y, z)
	if what == "Sidewalk" and want == "Road" then
		local o = owner(x, z)
		count["ACERA_ENCIMA_" .. o] = (count["ACERA_ENCIMA_" .. o] or 0) + 1
	end
	if kind == "CRUCE" and what == "Terrain" and (count.diag or 0) < 2 then
		count.diag = (count.diag or 0) + 1
		for _, t in mesh.tris do
			local q = { p = t.p }
			local cx = (t.p[1][1] + t.p[2][1] + t.p[3][1]) / 3
			if math.abs(cx - x) < 200 and inside(q, x, z) then
				local v = {}
				for _, pt in t.p do
					table.insert(v, ("(%.2f,%.2f,%.2f)"):format(pt[1], pt[2], pt[3]))
				end
				print("DIAGTRI", ("%.2f,%.2f,%.2f"):format(x, y, z), table.concat(v, " "))
			end
		end
		local hits = {}
		for _, part in workspace:GetPartBoundsInRadius(Vector3.new(x, y, z), 40) do
			if part.Name == "Road" and part:IsA("WedgePart") then
				local c = part.CFrame
				table.insert(
					hits,
					("W pos=%.2f,%.2f,%.2f X=%.3f,%.3f,%.3f Y=%.3f,%.3f,%.3f Z=%.3f,%.3f,%.3f S=%.2f,%.2f,%.2f"):format(
						c.X,
						c.Y,
						c.Z,
						c.XVector.X,
						c.XVector.Y,
						c.XVector.Z,
						c.YVector.X,
						c.YVector.Y,
						c.YVector.Z,
						c.ZVector.X,
						c.ZVector.Y,
						c.ZVector.Z,
						part.Size.X,
						part.Size.Y,
						part.Size.Z
					)
				)
			end
		end
		print("DIAGW", table.concat(hits, "\n"))
	end
	if what ~= want and not (want == "Sidewalk" and what == "Road") then
		bad(kind .. "_HUECO", x, z, what .. (if gy then (" dy=%.1f"):format(gy - y) else ""))
	elseif gy and math.abs(gy - y) > 0.5 and what == want then
		bad(kind .. "_TORCIDO", x, z, ("dy=%.1f"):format(gy - y))
	end
end
local function sample(kind: string, p: { { number } }, up: number, want: string)
	local n = #p
	local cx, cy, cz = 0, 0, 0
	for _, v in p do
		cx, cy, cz = cx + v[1] / n, cy + v[2] / n, cz + v[3] / n
	end
	check(kind, cx, cy + up, cz, want)
	for _, v in p do -- cerca de cada esquina (85 % del camino): ahí salen los huecos
		check(kind, cx + (v[1] - cx) * 0.85, cy + (v[2] - cy) * 0.85 + up, cz + (v[3] - cz) * 0.85, want)
	end
end
local stride = math.max(1, #mesh.quads // 6000)
for i = 1, #mesh.quads, stride do
	local q = mesh.quads[i]
	if q.kind == "road" then
		sample("CALZADA", q.p, 0.6, "Road")
	else
		sample("ACERA", q.p, 1.4, "Sidewalk")
	end
	if i % (stride * 200) == 1 then
		task.wait()
	end
end
for i = 1, #mesh.tris, math.max(1, #mesh.tris // 3000) do
	local t = mesh.tris[i]
	sample(
		if t.kind == "walk" then "ESQUINA" else "CRUCE",
		t.p,
		if t.kind == "walk" then 1.4 else 0.6,
		if t.kind == "walk" then "Sidewalk" else "Road"
	)
	if i % 200 == 1 then
		task.wait()
	end
end
-- zócalos y explanadas: escalón entre su borde y el suelo de fuera
local nf, nfBad = 0, 0
for _, d in workspace:GetDescendants() do
	if d:IsA("Part") and (d.Name == "Foundation" or d.Name == "Plaza") then
		nf += 1
		if nf % 4 == 0 then
			local top = d.Position.Y + d.Size.Y / 2
			for _, o in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
				local out = (d.CFrame * CFrame.new(o[1] * (d.Size.X / 2 + 3), 0, o[2] * (d.Size.Z / 2 + 3))).Position
				local gy, what = ground(out.X, top, out.Z)
				if gy and top - gy > 2.5 then
					bad("ZOCALO_ALTO", out.X, out.Z, ("%s %s +%.1f"):format(d.Name, what, top - gy))
					break
				end
			end
		end
	end
end
-- pasos de peatones encimados: franjas blancas anchas a menos de 6 studs de otra
local stripes = {}
for _, d in workspace:GetDescendants() do
	if d:IsA("BasePart") and d.Name == "Paint" and d.Size.Z <= 1.01 and d.Size.X > 10 then
		table.insert(stripes, d.Position)
	end
end
local cellsP = {}
for _, p in stripes do
	local k = (p.X // 12) * 100000 + p.Z // 12
	cellsP[k] = cellsP[k] or {}
	table.insert(cellsP[k], p)
end
local overl = 0
for _, list in cellsP do
	if #list > 2 then
		overl += 1
	end
end
print("FRANJAS", #stripes, "CELDAS_CON_MAS_DE_2", overl)
local keys = {}
for k in count do
	table.insert(keys, k)
end
table.sort(keys)
for _, k in keys do
	print(k, count[k])
	for _, e in ex[k] or {} do
		print("   ", e)
	end
end
