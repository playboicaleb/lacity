-- Prueba: asfalto realista (estilos por tipo de calle, desgaste, variantes compartidas)
local _inv = { __IDS__ }
local MS = game:GetService("MaterialService")
local SSS = game.ServerScriptService.Server.Services
for _, d in MS:GetDescendants() do
	if d:IsA("MaterialVariant") and d.BaseMaterial == Enum.Material.Asphalt then
		print("VARIANTE", d.Name, d.StudsPerTile, d.MaterialPattern)
	end
end
require(SSS.LibraryService).load()
for _, d in MS:GetDescendants() do
	if d:IsA("MaterialVariant") and d.BaseMaterial == Enum.Material.Asphalt and not d.Name:find("LaCity") then
		print("PACK", d.Name, d.StudsPerTile, d.MaterialPattern)
	end
end
local t0 = os.clock()
require(SSS.MapService).build()
print(("BUILD %.1f s"):format(os.clock() - t0))
task.wait()
local MapService = require(SSS.MapService)
local count, byLook, total = {}, {}, 0
for _, d in workspace:GetDescendants() do
	if d:IsA("BasePart") then
		total += 1
		if d.Name == "Road" or d.Name == "Wear" then
			count[d.Name] = (count[d.Name] or 0) + 1
			local k = d.Name .. " " .. d.MaterialVariant .. " " .. tostring(d.Color)
			byLook[k] = (byLook[k] or 0) + 1
		end
	end
end
print("PIEZAS total", total, "Road", count.Road, "Wear", count.Wear)
for k, n in byLook do
	print("LOOK", n, k)
end
-- alturas medias por tipo de OSM (para calibrar COAST_Y)
local st = MapService.asphaltStats
if st then
	local Streets = nil
	local hist = {}
	for r, n in st.yN do
		local y = st.ySum[r] / n
		local b = math.floor(y / 10) * 10
		hist[b] = (hist[b] or 0) + 1
	end
	local keys = {}
	for b in hist do
		table.insert(keys, b)
	end
	table.sort(keys)
	for _, b in keys do
		print("ALTURA", b, hist[b])
	end
	local s = {}
	for _, v in st.styles do
		s[v] = (s[v] or 0) + 1
	end
	for k, v in s do
		print("ESTILO", k, v)
	end
	_ = Streets
end
-- un coche sigue apoyado: rayo sobre la calzada en 200 puntos (CanQuery de Road intacto)
local hits, n = 0, 0
local mesh = MapService.lastMesh
if mesh then
	for i = 1, #mesh.segs, math.max(1, #mesh.segs // 200) do
		local sg = mesh.segs[i]
		local x, z = (sg.a[1] + sg.b[1]) / 2, (sg.a[3] + sg.b[3]) / 2
		local y = (sg.a[2] + sg.b[2]) / 2
		local r = workspace:Raycast(Vector3.new(x, y + 10, z), Vector3.new(0, -20, 0))
		n += 1
		if r and r.Instance.Name == "Road" then
			hits += 1
		end
	end
end
print("RAYOS sobre Road", hits, "de", n)
-- Map Inspector: prueba de la superficie transitable, sin pintura ni desgaste.
local params = RaycastParams.new()
params.RespectCanCollide = true
local function surface(x, y, z)
	local hit = workspace:Raycast(Vector3.new(x, y + 6, z), Vector3.new(0, -12, 0), params)
	return hit and hit.Instance.Name, hit and hit.Position.Y
end
if mesh then
	local missing, steps, samples, walks, cuts, crossings, holes = 0, 0, 0, 0, 0, 0, 0
	for _, s in mesh.segs do
		local last
		local count = math.max(1, math.ceil((s.s1 - s.s0) / 3))
		for i = 0, count - 1 do
			local t = (i + 0.5) / count
			local x, y, z = 0, 0, 0
			x = s.a[1] + (s.b[1] - s.a[1]) * t
			y = s.a[2] + (s.b[2] - s.a[2]) * t
			z = s.a[3] + (s.b[3] - s.a[3]) * t
			local name, top = surface(x, y, z)
			samples += 1
			if name ~= "Road" and name ~= "Bridge" then
				missing += 1
			end
			if last and top and math.abs(last - top) > 1.5 then
				steps += 1
			end
			last = top
		end
	end
	for _, q in mesh.quads do
		if q.kind ~= "walk" then
			continue
		end
		local p = Vector3.zero
		for _, v in q.p do
			p += Vector3.new(v[1], v[2], v[3]) / 4
		end
		walks += 1
		if surface(p.X, p.Y, p.Z) ~= "Sidewalk" then
			cuts += 1
		end
	end
	for _, tr in mesh.tris do
		if not tr.node then
			continue
		end
		local p = Vector3.zero
		for _, v in tr.p do
			p += Vector3.new(v[1], v[2], v[3]) / 3
		end
		local name = surface(p.X, p.Y, p.Z)
		crossings += 1
		if name ~= "Road" and name ~= "Bridge" then
			holes += 1
		end
	end
	print(
		"GEOM eje/fallos/saltos",
		samples,
		missing,
		steps,
		"cruces/fallos",
		crossings,
		holes,
		"aceras/fallos",
		walks,
		cuts,
		"esquinas omitidas",
		mesh.stats.esquinasFuera
	)
end
local buried, samples = 0, 0
local ground = RaycastParams.new()
ground.FilterType = Enum.RaycastFilterType.Include
ground.FilterDescendantsInstances = { workspace.Terrain }
for _, v in workspace.City:GetDescendants() do
	if v.Name ~= "Bridge" or not v:IsA("BasePart") then
		continue
	end
	local half = v.Size.Z / 2 - v.Size.X / 4
	for i = -4, 4 do
		local p = v.CFrame:PointToWorldSpace(Vector3.new(0, 1, half * i / 4))
		local hit = workspace:Raycast(p + Vector3.yAxis * 100, -Vector3.yAxis * 102, ground)
		samples += 1
		if hit and hit.Position.Y > p.Y + 0.1 then
			buried += 1
			if buried <= 5 then
				print("TAPADO", p, hit.Position.Y)
			end
		end
	end
end
print("GEOM tableros/muestras tapadas", samples, buried)
print("FIN")
