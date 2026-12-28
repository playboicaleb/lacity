--!strict
-- MEMORIA (Caleb, 2026-12-27): marcas invisibles de lo que irá en el mapa y aún no está listo.
-- Lee MapData/<Zona>/Memoria (lo genera tools/edificios/generar.py --plan) cuando el mapa
-- está construido y crea en workspace.Memoria una pieza invisible por cosa, apoyada en el terreno:
--   edificio: caja del tamaño del edificio (con su solárium), atributos Id, Arquetipo, Semilla,
--             Pisos, Entrable y Comprables (plantas con piso comprable, separadas por comas).
--   palmera / arbusto: punto con su altura o tamaño.
-- Sin colisión ni rayos: no estorba al jugar. Workspace.MemoriaVisible = true las enseña.

local CollectionService = game:GetService("CollectionService")
local InsertService = game:GetService("InsertService")
local HttpService = game:GetService("HttpService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config.Memoria)
local LibraryService = require(script.Parent.LibraryService)

local MemoriaService = {}

local folder: Folder? = nil

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { workspace.Terrain }
rayParams.IgnoreWater = true

local function groundY(x: number, z: number): number
	local hit = workspace:Raycast(Vector3.new(x, 1500, z), Vector3.new(0, -3000, 0), rayParams)
	return if hit then hit.Position.Y else 0
end

-- ¿cae encima de una calle? (las palmeras y arbustos no se ponen en el asfalto)
local anyParams = RaycastParams.new()
anyParams.IgnoreWater = true
local function onRoad(x: number, z: number): boolean
	local hit = workspace:Raycast(Vector3.new(x, 1500, z), Vector3.new(0, -3000, 0), anyParams)
	return hit ~= nil and hit.Instance.Name == "Road"
end

local function mark(kind: string, cf: CFrame, size: Vector3): Part
	local p = Instance.new("Part")
	p.Name = kind
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Config.COLORES[kind] or Color3.new(1, 1, 1)
	p.Transparency = 1
	p.Size = size
	p.CFrame = cf
	p:SetAttribute("Tipo", kind)
	CollectionService:AddTag(p, "Memoria")
	return p
end

local function applyVisible()
	if not folder then
		return
	end
	local visible = workspace:GetAttribute("MemoriaVisible") == true
	for _, p in (folder :: Folder):GetChildren() do
		if p:IsA("BasePart") then
			p.Transparency = if visible then Config.TRANSPARENCIA_VISIBLE else 1
		end
	end
end

-- Pone un edificio ya listo en su marca: el centro de su caja coincide con el de la marca.
local function fillBuilding(p: BasePart, assetId: number, into: Folder): Model?
	local ok, asset = pcall(InsertService.LoadAsset, InsertService, assetId)
	if not ok then
		warn(("[Memoria] %s: no carga %d (%s)"):format(p.Name, assetId, tostring(asset)))
		return nil
	end
	local model = asset:FindFirstChildWhichIsA("Model") or asset
	for _, d in model:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	local box, size = model:GetBoundingBox()
	local offset = box:ToObjectSpace(model:GetPivot())
	model.Name = p.Name
	-- misma planta que la marca y apoyado en su base (el modelo es algo más alto: barandas, azotea)
	-- el importador de glTF de Roblox deja el modelo girado 180° (medido con la piscina, que va al mar)
	model:PivotTo(
		p.CFrame * CFrame.new(0, (size.Y - p.Size.Y) / 2, 0) * CFrame.Angles(0, math.pi, 0) * offset
	)
	model:SetAttribute("Memoria", p.Name)
	-- zócalo de hormigón hasta el punto más bajo de la huella: nunca se ve el edificio flotando
	local drop = (p:GetAttribute("Desnivel") :: number?) or 0
	if drop > 0.2 then
		local z = Instance.new("Part")
		z.Name = "Zocalo"
		z.Anchored = true
		z.Material = Enum.Material.Concrete
		z.Color = Color3.fromRGB(196, 190, 178)
		z.Size = Vector3.new(p.Size.X, drop + 4, p.Size.Z)
		z.CFrame = p.CFrame * CFrame.new(0, -p.Size.Y / 2 - (drop + 4) / 2 + 0.05, 0)
		z.Parent = model
	end
	model.Parent = into
	p:SetAttribute("Relleno", true)
	return model
end

-- Garaje de varias plantas junto a cada torre (Caleb, 2026-12-27: "los estacionamientos de los
-- edificios"). Piezas de verdad, con colisión: se entra con el coche por la boca de la calle de
-- servicio y se sube por dos rampas en zigzag (A sube hacia v1 en las plantas pares, B hacia v0
-- en las impares), hasta la azotea. g.uv = {u0, v0, u1, v1} en el marco u/v de la reforma.
-- 2026-12-28 (Caleb: "ni caben los carros"): a la escala de los coches (4,8 studs/m). Rampas de 20
-- (Urus: 9,6 de ancho), rellanos de 22 y plantas de 16 (14,5 libres; el Urus mide 7,9 de alto).
local RAMP_W, LANDING, MOUTH = 20, 22, 28
local LAMAS = {
	Color3.fromRGB(206, 202, 192),
	Color3.fromRGB(150, 112, 80),
	Color3.fromRGB(60, 62, 66),
	Color3.fromRGB(96, 128, 82),
	Color3.fromRGB(226, 222, 214),
}
local CONCRETE = Color3.fromRGB(206, 202, 192)
local CONCRETE_IN = Color3.fromRGB(120, 120, 122)

local function buildGarage(id: string, g: any, marco: any, into: Folder): number
	local right = Vector3.new(marco.u[1], 0, marco.u[2]).Unit
	local function world(u: number, v: number): Vector3
		return Vector3.new(
			marco.o[1] + u * marco.u[1] + v * marco.v[1],
			0,
			marco.o[2] + u * marco.u[2] + v * marco.v[2]
		)
	end
	local u0, v0, u1, v1 = g.uv[1], g.uv[2], g.uv[3], g.uv[4]
	local c = world((u0 + u1) / 2, (v0 + v1) / 2)
	local base = groundY(c.X, c.Z)
	local model = Instance.new("Model")
	model.Name = "Garaje_" .. id
	local n = 0
	local function box(
		name: string,
		a0: number,
		b0: number,
		a1: number,
		b1: number,
		y0: number,
		y1: number,
		color: Color3,
		collide: boolean?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Material = Enum.Material.Concrete
		p.Color = color
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Size = Vector3.new(math.abs(a1 - a0), y1 - y0, math.abs(b1 - b0))
		local m = world((a0 + a1) / 2, (b0 + b1) / 2)
		p.CFrame = CFrame.fromMatrix(Vector3.new(m.X, base + (y0 + y1) / 2, m.Z), right, Vector3.yAxis)
		if collide == false then
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
		end
		p.Parent = model
		n += 1
		return p
	end
	local H, L = g.alto, g.niveles
	-- podio con torre encima (g.cubierto): las rampas llegan a la última planta de garaje y la
	-- azotea queda entera para la torre; el garaje público sí deja aparcar en la azotea
	local lastFloor = if g.cubierto then L - 1 else L
	local lamaColor = LAMAS[(#id % #LAMAS) + 1]
	local aU0, aU1 = u1 - 2 * RAMP_W, u1 - RAMP_W -- rampa A
	local bU0, bU1 = u1 - RAMP_W, u1 -- rampa B
	local r0, r1 = v0 + LANDING, v1 - LANDING
	-- forjados: planta baja entera; arriba, hueco sobre la rampa que llega a esa planta
	box("Suelo", u0, v0, u1, v1, -1.5, 0.3, CONCRETE_IN)
	for k = 1, L do
		local y = k * H
		local color = if k == L then CONCRETE else CONCRETE_IN
		box("Forjado", u0, v0, aU0, v1, y - 1.2, y, color)
		box("Rellano", aU0, v0, u1, r0, y - 1.2, y, color)
		box("Rellano", aU0, r1, u1, v1, y - 1.2, y, color)
		-- la rampa A llega a las plantas impares y la B a las pares: ahí queda el hueco
		if k > lastFloor then
			box("Forjado", aU0, r0, u1, r1, y - 1.2, y, color)
		elseif k % 2 == 0 then
			box("Forjado", aU0, r0, aU1, r1, y - 1.2, y, color)
		else
			box("Forjado", bU0, r0, bU1, r1, y - 1.2, y, color)
		end
	end
	-- rampas: piezas inclinadas de rellano a rellano
	for k = 0, lastFloor - 1 do
		local a, b = if k % 2 == 0 then aU0 else bU0, if k % 2 == 0 then aU1 else bU1
		local lowV, highV = if k % 2 == 0 then r0 else r1, if k % 2 == 0 then r1 else r0
		local lo = world((a + b) / 2, lowV) + Vector3.new(0, base + k * H - 0.4, 0)
		local hi = world((a + b) / 2, highV) + Vector3.new(0, base + (k + 1) * H - 0.4, 0)
		local p = Instance.new("Part")
		p.Name = "Rampa"
		p.Anchored = true
		p.Material = Enum.Material.Concrete
		p.Color = CONCRETE_IN
		p.Size = Vector3.new(b - a, 0.8, (hi - lo).Magnitude + 1)
		p.CFrame = CFrame.lookAt((lo + hi) / 2, hi)
		p.Parent = model
		n += 1
	end
	-- quitamiedos a los lados de las rampas en cada planta (se entra solo por los rellanos)
	for k = 0, lastFloor do
		for _, uu in { aU0, aU1 } do
			box("Bordillo", uu - 0.5, r0, uu + 0.5, r1, k * H, k * H + 3, CONCRETE)
		end
	end
	-- la boca va en la planta que queda a la altura de la calle (en cuesta, como los garajes reales
	-- en ladera): así el acceso es casi llano aunque la calle vaya más alta que el solar
	local street = world(u0 + 18, g.acceso[2])
	local streetY = groundY(street.X, street.Z)
	local mouthK = math.clamp(math.floor((streetY - base) / H + 0.5), 0, L - 1)
	-- antepechos en cada planta y en la azotea, con una boca de 20 studs hacia la calle
	local mouthU = u0 + 6 + MOUTH / 2
	for k = 0, L do
		local y = k * H
		local top = if k == L then 3.6 else 3.2
		local wall = if k == 0 then 0.6 else top
		for _, side in { { u0, v0, u0 + 1, v1 }, { u1 - 1, v0, u1, v1 } } do
			box("Antepecho", side[1], side[2], side[3], side[4], y, y + wall, CONCRETE)
		end
		for _, vv in { v0, v1 } do
			local isMouth = k == mouthK and ((g.boca > 0 and vv == v1) or (g.boca < 0 and vv == v0))
			local va, vb = if vv == v0 then v0 else v1 - 1, if vv == v0 then v0 + 1 else v1
			if isMouth then
				box("Antepecho", u0, va, mouthU - MOUTH / 2, vb, y, y + 3.2, CONCRETE)
				box("Antepecho", mouthU + MOUTH / 2, va, u1, vb, y, y + 3.2, CONCRETE)
			else
				box("Antepecho", u0, va, u1, vb, y, y + wall, CONCRETE)
			end
		end
	end
	-- pilares y lamas verticales de fachada (como los garajes de Miami Beach)
	for _, uu in { u0 + 1, u0 + 6 + MOUTH + 10, aU0 - 3 } do
		for vv = v0 + 1, v1 - 2, 32 do
			box("Pilar", uu, vv, uu + 2, vv + 2, 0, L * H - 1.2, CONCRETE)
		end
	end
	for k = 0, L - 1 do
		local y0, y1 = k * H + 3.2, (k + 1) * H - 1.2
		for uu = u0 + 4, u1 - 4, 8 do
			if not (k == mouthK and math.abs(uu - mouthU) < MOUTH / 2 + 2) then
				for _, vv in { v0 - 0.8, v1 } do
					box("Lama", uu, vv, uu + 1.2, vv + 0.8, y0, y1, lamaColor, false)
				end
			end
		end
		for vv = v0 + 4, v1 - 4, 8 do
			for _, uu in { u0 - 0.8, u1 } do
				box("Lama", uu, vv, uu + 0.8, vv + 1.2, y0, y1, lamaColor, false)
			end
		end
		-- luces del techo
		for uu = u0 + 10, aU0 - 6, 20 do
			local l = box(
				"Luz",
				uu,
				(v0 + v1) / 2 - 0.5,
				uu + 6,
				(v0 + v1) / 2 + 0.5,
				(k + 1) * H - 1.5,
				(k + 1) * H - 1.2,
				Color3.fromRGB(255, 244, 220),
				false
			)
			l.Material = Enum.Material.Neon
		end
	end
	-- cartel azul de "P" sobre la boca y acceso de asfalto hasta la calle de servicio
	local mouthV = if g.boca > 0 then v1 + 1.2 else v0 - 1.2
	local sign = box(
		"CartelP",
		mouthU - 5,
		mouthV - 0.3,
		mouthU + 5,
		mouthV + 0.3,
		(mouthK + 1) * H - 1,
		(mouthK + 1) * H + 7,
		Color3.fromRGB(20, 80, 200),
		false
	)
	sign.Material = Enum.Material.Neon
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.PixelsPerStud = 20
		gui.LightInfluence = 0
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = "P"
		t.TextScaled = true
		t.Font = Enum.Font.GothamBold
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Parent = gui
		gui.Parent = sign
	end
	local a0, a1 = g.acceso[1], g.acceso[2]
	-- a0 = borde del garaje, a1 = borde de la calle: pieza inclinada entre las dos alturas
	local pg = world(mouthU, a0) + Vector3.new(0, base + mouthK * H - 0.5, 0)
	local pc = world(mouthU, a1)
	pc += Vector3.new(0, streetY - 0.3, 0)
	local drive = Instance.new("Part")
	drive.Name = "Acceso"
	drive.Anchored = true
	drive.Material = Enum.Material.Asphalt
	drive.Color = Color3.fromRGB(58, 58, 60)
	drive.Size = Vector3.new(MOUTH, 1.6, (pc - pg).Magnitude + 2)
	drive.CFrame = CFrame.lookAt((pg + pc) / 2, pc)
	drive.Parent = model
	n += 1
	model:SetAttribute("Garaje", id)
	model:SetAttribute("PlantaBoca", mouthK)
	model.Parent = into
	return n
end

local function build(data: any)
	local f = Instance.new("Folder")
	f.Name = "Memoria"
	local marco = data.marco
	local right = Vector3.new(marco.u[1], 0, marco.u[2]).Unit
	local count = 0
	for _, e in data.edificios do
		if not e.p then
			continue -- garaje público: solo piezas (abajo)
		end
		local x, z = e.p[1], e.p[2]
		-- se apoya en el punto más alto de la huella (el edificio llevará zócalo hasta el más bajo)
		local rot = CFrame.fromMatrix(Vector3.zero, right, Vector3.yAxis) * CFrame.Angles(0, e.giro, 0)
		local lo, hi = math.huge, -math.huge
		for _, k in { { 0, 0 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } } do
			local q = rot * Vector3.new(e.o[1] + k[1] * e.tam[1] * 0.45, 0, -e.o[2] + k[2] * e.tam[3] * 0.45)
			local gy = groundY(x + q.X, z + q.Z)
			lo, hi = math.min(lo, gy), math.max(hi, gy)
		end
		-- 1 de cada 4 torres va encima de su podio con garaje (Caleb, 2026-12-28)
		local y = hi + (e.sobre or 0)
		-- ejes del modelo: x a lo largo de la costa, +Z hacia el mar (Blender: -y), giro propio
		local base = CFrame.fromMatrix(Vector3.new(x, y, z), right, Vector3.yAxis)
			* CFrame.Angles(0, e.giro, 0)
		local size = Vector3.new(e.tam[1], e.tam[2], e.tam[3])
		local p = mark("edificio", base * CFrame.new(e.o[1], size.Y / 2, -e.o[2]), size)
		p.Name = e.id
		p:SetAttribute("Id", e.id)
		p:SetAttribute("Arquetipo", e.arquetipo)
		p:SetAttribute("Semilla", e.semilla)
		p:SetAttribute("Pisos", e.pisos)
		p:SetAttribute("Entrable", e.entrable)
		local plantas = {}
		for _, n in e.comprables do
			table.insert(plantas, tostring(n))
		end
		p:SetAttribute("Comprables", table.concat(plantas, ","))
		p:SetAttribute("Origen", base)
		p:SetAttribute("Desnivel", if e.sobre then 0 else math.floor((hi - lo) * 10) / 10)
		p:SetAttribute("Parking", e.parking or "")
		p.Parent = f
		count += 1
	end
	local skipped = 0
	local props = Instance.new("Folder")
	props.Name = "Jardines"
	props.Parent = workspace
	local propRng = Random.new(28)
	local nProps = 0
	for _, m in data.marcas do
		local x, z = m.p[1], m.p[2]
		if onRoad(x, z) then
			skipped += 1
			continue
		end
		local y = groundY(x, z)
		local p: Part
		if m.t == "palmera" or m.t == "arbol" then
			p = mark(m.t, CFrame.new(x, y + m.h / 2, z) * CFrame.Angles(0, m.r, 0), Vector3.new(2, m.h, 2))
			p:SetAttribute("Alto", m.h)
			-- árboles y palmeras de las parcelas (jardín de las torres, entradas): se ponen ya
			if m.lote then
				local prop = LibraryService.prop(if m.t == "arbol" then "tree" else "palm", m.h, propRng)
				if prop then
					prop:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, m.r, 0))
					prop.Parent = props
					nProps += 1
				end
			end
		else
			p = mark(m.t, CFrame.new(x, y + m.s / 4, z), Vector3.new(m.s, m.s / 2, m.s))
			p:SetAttribute("Tam", m.s)
		end
		p.Parent = f
		count += 1
	end
	f.Parent = workspace
	folder = f
	applyVisible()
	local listos = Instance.new("Folder")
	listos.Name = "Edificios"
	listos.Parent = workspace
	local nGarajes, nPiezas = 0, 0
	for _, e in data.edificios do
		if e.garaje then
			e.garaje.cubierto = e.sobre ~= nil
			nPiezas += buildGarage(e.id, e.garaje, data.marco, listos)
			nGarajes += 1
		end
	end
	print(
		("[Memoria] %d garajes (%d piezas), %d árboles y palmeras en las parcelas"):format(
			nGarajes,
			nPiezas,
			nProps
		)
	)
	for id, assetId in Config.EDIFICIOS do
		local p = f:FindFirstChild(id)
		if p and p:IsA("BasePart") then
			fillBuilding(p, assetId, listos)
		end
	end
	print(
		("[Memoria] %d marcas (%d edificios pendientes, %d fuera por caer en la calle)"):format(
			count,
			#data.edificios,
			skipped
		)
	)
end

function MemoriaService.start()
	if workspace:GetAttribute("MemoriaVisible") == nil then
		workspace:SetAttribute("MemoriaVisible", Config.VISIBLE)
	end
	workspace:GetAttributeChangedSignal("MemoriaVisible"):Connect(applyVisible)
	task.spawn(function()
		while not workspace:GetAttribute("MapBuilt") do
			task.wait(1)
		end
		local mapData = ServerScriptService.Server:FindFirstChild("MapData")
		if not mapData then
			return
		end
		for _, zone in mapData:GetChildren() do
			local module = zone:FindFirstChild("Memoria")
			if module and module:IsA("ModuleScript") then
				build(HttpService:JSONDecode(require(module) :: any))
			end
		end
	end)
end

-- Marcas de un tipo, para rellenarlas cuando el modelo esté listo.
function MemoriaService.marcas(kind: string): { BasePart }
	local out = {}
	for _, p in CollectionService:GetTagged("Memoria") do
		if p:IsA("BasePart") and p:GetAttribute("Tipo") == kind then
			table.insert(out, p)
		end
	end
	return out
end

return MemoriaService
