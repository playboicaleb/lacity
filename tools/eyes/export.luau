-- Se inyectan solo parámetros numéricos validados por capture.py.
local cfg = __CONFIG__
local services = game.ServerScriptService.Server.Services
require(services.LibraryService).load()
local map = require(services.MapService)
map.build()
if cfg.preview then
	assert(map.prepareStreets())
	map.previewStreets(true)
end
task.wait()
local http = game:GetService("HttpService")
local codec = game:GetService("EncodingService")
local function emit(key, value)
	local raw = buffer.fromstring(http:JSONEncode(value))
	local packed = codec:CompressBuffer(raw, Enum.CompressionAlgorithm.Zstd, 3)
	local data = buffer.tostring(codec:Base64Encode(packed))
	local size = 800
	for i = 1, #data, size do
		print(
			string.format(
				"EYE:%s:%d:%d:%s",
				key,
				(i - 1) // size,
				math.ceil(#data / size),
				data:sub(i, i + size - 1)
			)
		)
	end
end
local function inside(x, z)
	return math.abs(x - cfg.x) <= cfg.size / 2 and math.abs(z - cfg.z) <= cfg.size / 2
end
local function round(x)
	return math.round(x * 10) / 10
end
local function point(p)
	return { round(p.X), round(p.Y), round(p.Z) }
end
local terrain = RaycastParams.new()
terrain.FilterType = Enum.RaycastFilterType.Include
terrain.FilterDescendantsInstances = { workspace.Terrain }
terrain.IgnoreWater = false
if cfg.parts then
	local parts = {}
	for _, v in workspace:GetDescendants() do
		if not v:IsA("BasePart") or v:IsA("Terrain") then
			continue
		end
		local c, s = v.CFrame, v.Size
		local p = c.Position
		local extent = (c.XVector:Abs() * s.X + c.YVector:Abs() * s.Y + c.ZVector:Abs() * s.Z) * 0.5
		if
			math.abs(p.X - cfg.x) > cfg.size / 2 + extent.X
			or math.abs(p.Z - cfg.z) > cfg.size / 2 + extent.Z
		then
			continue
		end
		local cf = { c:GetComponents() }
		for i, n in cf do
			-- Las rotaciones requieren más precisión para que encajen las cuñas.
			cf[i] = if i <= 3 then round(n) else math.round(n * 100000) / 100000
		end
		table.insert(parts, {
			v.Name,
			v.ClassName,
			if v:IsA("Part") then v.Shape.Name else v.ClassName,
			cf,
			{ s.X, s.Y, s.Z },
			v.Color:ToHex(),
			v.Material.Name,
			v.MaterialVariant,
			v.Transparency,
		})
	end
	local junctions, issues = {}, {}
	local mesh = assert(map.lastMesh)
	for _, j in mesh.junctions do
		if j.node and inside(j.p[1], j.p[3]) then
			table.insert(junctions, j.p)
		end
	end
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local function inspect(p, walk)
		if not inside(p.X, p.Z) then
			return
		end
		local start = p + Vector3.yAxis * 8
		local dir = -Vector3.yAxis * 16
		local hit = workspace:Raycast(start, dir, params)
		if hit and hit.Instance.Name == "Median" and not walk then
			params.FilterDescendantsInstances = { hit.Instance }
			hit = workspace:Raycast(start, dir, params)
			params.FilterDescendantsInstances = {}
		end
		local kind
		if walk then
			if not hit or hit.Instance.Name ~= "Sidewalk" then
				kind = "sin_acera"
			elseif hit.Position.Y > p.Y + 0.6 + 0.8 + 0.3 then
				kind = "bordillo_alto"
			end
		elseif not hit or (hit.Instance.Name ~= "Road" and hit.Instance.Name ~= "Bridge") then
			kind = if hit
					and hit.Instance == workspace.Terrain
					and hit.Position.Y > p.Y + 0.6
				then "terreno"
				else "sin_calzada"
		end
		if kind then
			if cfg.preview then
				if hit then
					print("T1_CHECK hit", p, hit.Position, hit.Instance.Position, hit.Instance.Size)
					for _, q in mesh.quads do
						if q.kind == "walk" then
							local a, b, c, d = unpack(q.p)
							local ax = (a[1] + b[1] + c[1] + d[1]) / 4
							local az = (a[3] + b[3] + c[3] + d[3]) / 4
							if math.abs(ax - p.X) < 42 and math.abs(az - p.Z) < 42 then
								print(
									"T1_CHECK quad",
									q.road,
									q.start,
									q.finish,
									q.length,
									http:JSONEncode(q.p)
								)
							end
						end
					end
				end
				print(
					"T1_CHECK",
					kind,
					point(p)[1],
					point(p)[3],
					if hit then hit.Instance:GetFullName() else "vacio"
				)
			end
			table.insert(issues, { kind, point(p) })
		end
	end
	for _, q in mesh.quads do
		if q.kind == "walk" then
			local p = Vector3.zero
			for _, v in q.p do
				p += Vector3.new(unpack(v)) / 4
			end
			inspect(p, true)
		end
	end
	for _, t in mesh.tris do
		local p = Vector3.zero
		for _, v in t.p do
			p += Vector3.new(unpack(v)) / 3
		end
		inspect(p, false)
	end
	for _, s in mesh.segs do
		local a, b = Vector3.new(unpack(s.a)), Vector3.new(unpack(s.b))
		local n = math.max(1, math.ceil((b - a).Magnitude / 6))
		for i = 1, n do
			local pointOnAxis = a:Lerp(b, (i - 0.5) / n)
			inspect(pointOnAxis, false)
			if cfg.preview and s.boulevard then
				local right = CFrame.lookAt(a, b).RightVector
				for _, offset in { -35, -23, -11, 11, 23, 35 } do
					inspect(pointOnAxis + right * offset, false)
				end
			end
		end
	end
	for _, v in workspace.City:GetDescendants() do
		if v.Name == "Bridge" and v:IsA("BasePart") then
			local half = v.Size.Z / 2 - v.Size.X / 4
			for i = -5, 5 do
				local p = v.CFrame:PointToWorldSpace(Vector3.new(0, 1, half * i / 5))
				if inside(p.X, p.Z) then
					local h = workspace:Raycast(p + Vector3.yAxis * 100, -Vector3.yAxis * 102, terrain)
					if h and h.Position.Y > p.Y + 0.1 then
						table.insert(issues, { "puente_tapado", point(p) })
					end
				end
			end
		end
	end
	emit("parts", { parts = parts, junctions = junctions, issues = issues })
end
for j = cfg.first, cfg.last, 32 do
	local rows = {}
	for k = j, math.min(j + 31, cfg.last) do
		local row = {}
		for i = 0, cfg.size / 4 do
			local origin = Vector3.new(cfg.x - cfg.size / 2 + i * 4, 1200, cfg.z - cfg.size / 2 + k * 4)
			local h = workspace:Raycast(origin, -Vector3.yAxis * 2000, terrain)
			-- Bit bajo = agua. Altura en décimas. false indica ausencia de retorno.
			table.insert(
				row,
				if h
					then 2 * math.round(h.Position.Y * 10) + (if h.Material == Enum.Material.Water
						then 1
						else 0)
					else false
			)
		end
		table.insert(rows, row)
		if k % 16 == 0 then
			task.wait()
		end
	end
	emit(tostring(j), rows)
end
