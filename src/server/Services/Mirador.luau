-- Coordenadas de la sección 9. +u hacia el interior, +v hacia la secundaria.
local Library = require(script.Parent.LibraryService)
local Mirador = {}
local SHOW_LOTS = false -- pausar también zócalos y rótulos hasta rediseñar la manzana
local frame = CFrame.new(-1987, 0, -2105) * CFrame.Angles(0, math.atan2(694, 720), 0)
local function world(u, v)
	return frame * Vector3.new(u, 0, v)
end

-- Insertar nodos compartidos después de la poda de calles locales.
local function junction(roads, target)
	local best, dist = nil, 45
	for _, road in roads do
		if road.b or road.k == "motorway" or string.find(road.k, "link") then
			continue
		end
		local p = road.p
		for i = 1, #p - 3, 2 do
			local a = Vector3.new(p[i], 0, p[i + 1])
			local b = Vector3.new(p[i + 2], 0, p[i + 3])
			local d = b - a
			if d.Magnitude < 1 then
				continue
			end
			local q = a + d * math.clamp((target - a):Dot(d) / d:Dot(d), 0, 1)
			if (target - q).Magnitude < dist then
				dist = (target - q).Magnitude
				best = { p = p, i = i + 2, q = q, a = a, b = b }
			end
		end
	end
	return best
end
local function split(j)
	if (j.a - j.q).Magnitude < 12 then
		return j.a
	end
	if (j.b - j.q).Magnitude < 12 then
		return j.b
	end
	table.insert(j.p, j.i, j.q.Z)
	table.insert(j.p, j.i, j.q.X)
	return j.q
end
function Mirador.connect(streets)
	local north = junction(streets.roads, world(147, 0))
	local south = junction(streets.roads, world(147, 413))
	if not north or not south or north.p == south.p then
		warn("Mirador: faltan cruces")
		return
	end
	local a, b = split(north), split(south)
	table.insert(streets.roads, { k = "residential", w = 30, p = { a.X, a.Z, b.X, b.Z } })
end

-- Reservar huecos en las aceras sin alterar la secuencia aleatoria del resto de la ciudad.
function Mirador.placeProp(model, cell, pos)
	local q = frame:PointToObjectSpace(pos)
	if
		(math.abs(q.X) < 20 and q.Z > 22 and q.Z < 80)
		or (math.abs(q.X) < 24 and q.Z > 365 and q.Z < 410)
		or (math.abs(q.Z - 96) < 13 and q.X < -248 and q.X > -330)
	then
		model:Destroy()
	else
		model.Parent = cell
	end
end

function Mirador.build(city, variant, asphalt)
	task.wait()
	local root = Instance.new("Folder")
	root.Name = "Mirador"
	root.Parent = city
	local rng = Random.new(4309)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local function ground(u, v)
		local p = world(u, v)
		local hit = workspace:Raycast(p + Vector3.yAxis * 180, -Vector3.yAxis * 200, params)
		assert(hit, "Mirador fuera del terreno")
		return hit.Position
	end
	local function at(u, v)
		return CFrame.new(ground(u, v)) * frame.Rotation
	end
	local stone = Color3.fromRGB(222, 204, 171)
	local clay = Color3.fromRGB(184, 98, 68)
	local ink = Color3.fromRGB(32, 65, 68)
	local gold = Color3.fromRGB(255, 193, 59)
	local function part(name, cf, w, h, d, color)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CastShadow = false
		p.Material = Enum.Material.Concrete
		p.Color = color
		p.Size = Vector3.new(w, h, d)
		p.CFrame = cf
		p.Parent = root
		return p
	end
	local function sign(cf, title, width, color)
		local panel = part(title, cf, width, 3, 0.35, color)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.CanvasSize = Vector2.new(width * 32, 96)
			gui.MaxDistance = 170
			gui.Parent = panel
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.TextColor3 = if color == gold then ink else Color3.new(1, 1, 1)
			label.Font = Enum.Font.GothamBold
			label.TextScaled = true
			label.Text = title
			label.Parent = gui
		end
	end
	local function prop(kind, u, v, h)
		local model = Library.prop(kind, h, rng)
		if model then
			model:PivotTo(at(u, v))
			model.Parent = root
		end
	end
	-- Losas cortas siguiendo la pendiente, con solape en las juntas.
	local function path(x, z, u, v, width, color)
		local n = math.ceil(Vector2.new(u - x, v - z).Magnitude / 18)
		local a = ground(x, z)
		for i = 1, n do
			local b = ground(x + (u - x) * i / n, z + (v - z) * i / n)
			local cf = CFrame.lookAt((a + b) / 2, b)
			part("Paseo", cf * CFrame.new(0, -0.32, 0), width, 1.4, (a - b).Magnitude + 0.3, color)
			a = b
		end
	end
	path(0, 72, -165, 165, 16, stone)
	path(-165, 165, -250, 96, 14, stone)
	path(-250, 96, -254, 96, 14, stone)
	path(-229, 113, -229, 365, 12, stone)
	path(-165, 165, -54, 260, 12, stone)
	-- Salida NE a la calle local entre los solares residenciales.
	path(-132, 165, 36, 214, 10, stone)
	path(36, 214, 124, 214, 8, stone)
	-- C + paseo B. El tramo compartido sigue el pasillo, sin ocupar plazas.
	path(0, 299, 0, 305, 8, clay)
	path(0, 299, -54, 299, 8, stone)
	path(-54, 299, -54, 260, 9, stone)
	path(-54, 260, -44, 260, 8, stone)
	path(-20, 299, -20, 291, 8, clay)
	path(-229, 295, -54, 299, 9, stone)
	path(-229, 180, -165, 165, 10, stone)
	for _, v in { 133, 193, 253, 313, 353 } do
		prop("palm", -244, v, 37)
		prop("palm", -207, v + 10, 29)
		prop("lamp", -220, v, 19)
	end
	for _, u in { -30, -80, -130 } do
		prop("palm", u, 88 - u * 0.56, 31)
		prop("lamp", u, 56 - u * 0.56, 19)
	end
	-- Plaza escalonada en bandas con un borde de terracota.
	for i = -3, 3 do
		path(-198, 165 + i * 10, -132, 165 + i * 10, 10.1, if math.abs(i) == 3 then clay else stone)
	end
	for _, u in { -191, -139 } do
		for _, v in { 140, 190 } do
			prop("palm", u, v, 34)
			prop("furniture", u, v + 5, 5)
		end
	end
	-- Frente de cada solar hacia -Z local. La etiqueta queda junto a la fachada real.
	local function lot(title, u, v, w, d, h, turn)
		local model = Library.pick(if h < 50 then "shop" else "midrise", "westside", w, d, rng, h)
		if not model then
			warn("Solar vacío", title)
			return
		end
		local cf = at(u, v) * CFrame.Angles(0, turn, 0)
		model:PivotTo(cf)
		local box, size = model:GetBoundingBox()
		if size.Y > 95 then
			model:Destroy()
			warn("Altura excesiva", title)
			return
		end
		model.Name = title
		model.Parent = root
		local depth = math.abs(cf.LookVector:Dot(box.LookVector)) * size.Z
			+ math.abs(cf.LookVector:Dot(box.RightVector)) * size.X
		-- Zócalo de pavimento para cerrar el hueco que deja la pendiente bajo cada modelo.
		local width = math.abs(cf.RightVector:Dot(box.LookVector)) * size.Z
			+ math.abs(cf.RightVector:Dot(box.RightVector)) * size.X
		part("Zócalo", cf * CFrame.new(0, -3, 0), width + 1, 6, depth + 1, stone)
		sign(cf * CFrame.new(0, 9, -depth / 2 - 0.4), title, 19, if h < 50 then clay else ink)
	end
	if SHOW_LOTS then
		lot("CAFÉ", -165, 101, 60, 50, 36, math.pi)
		lot("MERCADO 24 H", -99, 95, 59, 36, 38, 0)
		lot("PANADERÍA", 53, 105, 64, 58, 38, 0)
		lot("APARTAMENTOS", 86, 174, 68, 58, 65, math.pi / 2)
		lot("RESIDENCIAS", 86, 254, 66, 58, 54, math.pi / 2)
		lot("APARTAMENTOS", -10, 258, 66, 58, 60, math.pi / 2)
		lot("BARBERÍA", -154, 252, 66, 58, 36, 0)
		lot("APARTAMENTOS", -155, 337, 74, 62, 55, math.pi)
		lot("TIENDAS", 83, 337, 62, 64, 40, math.pi)
	end
	-- Acceso SE a cielo abierto con dos filas y pasillo central.
	for i = 0, 5 do
		local v = 305 + i * 14
		local a, b = ground(0, v), ground(0, v + 14)
		local cf = CFrame.lookAt((a + b) / 2, b)
		local width = if i < 4 then 78 else 28
		local slab =
			part("Parking", cf * CFrame.new(0, -0.55, 0), width, 1.8, (a - b).Magnitude + 0.15, asphalt)
		slab.Material = Enum.Material.Asphalt
		slab.MaterialVariant = variant
		if i < 3 then
			part("Paso peatonal", cf * CFrame.new(0, 0.38, 0), 3, 0.04, (a - b).Magnitude, clay).CanCollide =
				false
		end
		if i < 4 then
			for _, s in { -1, 1 } do
				part("Marca", cf * CFrame.new(s * 26, 0.39, 6.6), 22, 0.08, 0.4, stone)
			end
		end
	end
	local function marker(u, v, title, color)
		local cf = at(u, v)
		part("Poste", cf * CFrame.new(0, 4, 0), 0.5, 8, 0.5, ink)
		sign(cf * CFrame.new(0, 8, 0), title, 10, color)
	end
	marker(19, 368, "P", ink)
	marker(-34, 76, "TAXI", gold)
	prop("busstop", -47, 79, 12)
	marker(-194, 161, "MAR", ink)
	-- Voladizo sobre el corte, sin pilares en la playa.
	for _, v in { 220, 266, 326 } do
		prop("tree", -207, v, 25)
	end
	local deck = CFrame.new(world(-323, 96) + Vector3.yAxis * (ground(-305, 96).Y + 0.45)) * frame.Rotation
	part("Balcón", deck * CFrame.new(0, -1, 0), 38, 2, 36, clay).Material = Enum.Material.WoodPlanks
	for _, s in { -1, 1 } do
		part("Pasamanos", deck * CFrame.new(0, 3, s * 17.7), 38, 0.35, 0.4, ink)
		for x = -18, 18, 9 do
			part("Poste", deck * CFrame.new(x, 1.5, s * 17.7), 0.4, 3, 0.4, ink)
		end
	end
	for _, y in { 1, 2, 3 } do
		part("Baranda", deck * CFrame.new(-18.8, y, 0), 0.35, 0.3, 36, ink)
	end
end
return Mirador
