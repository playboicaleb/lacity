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

-- Aparcamiento en batería a los lados de la calle de servicio (Caleb, 2026-12-27): cada plaza
-- es una losa de asfalto apoyada en el terreno con su raya blanca. rect = {u0, v0, u1, v1}.
local function buildParking(data: any, into: Folder)
	local marco = data.marco
	local right = Vector3.new(marco.u[1], 0, marco.u[2]).Unit
	local inland = Vector3.new(marco.v[1], 0, marco.v[2]).Unit
	local function world(u: number, v: number): Vector3
		return Vector3.new(
			marco.o[1] + u * marco.u[1] + v * marco.v[1],
			0,
			marco.o[2] + u * marco.u[2] + v * marco.v[2]
		)
	end
	local parking = Instance.new("Folder")
	parking.Name = "Aparcamiento"
	for _, r in data.plazas or {} do
		local c = world((r[1] + r[3]) / 2, (r[2] + r[4]) / 2)
		local y = groundY(c.X, c.Z)
		local w, d = r[3] - r[1], r[4] - r[2]
		local cf = CFrame.fromMatrix(Vector3.new(c.X, y + 0.1, c.Z), right, Vector3.yAxis, -inland)
		local slab = Instance.new("Part")
		slab.Name = "Plaza"
		slab.Anchored = true
		slab.Material = Enum.Material.Asphalt
		slab.Color = Color3.fromRGB(58, 58, 60)
		slab.Size = Vector3.new(w, 0.6, d)
		slab.CFrame = cf * CFrame.new(0, -0.2, 0)
		slab.TopSurface = Enum.SurfaceType.Smooth
		slab:SetAttribute("Aparcamiento", true)
		slab.Parent = parking
		local line = Instance.new("Part")
		line.Name = "Raya"
		line.Anchored = true
		line.CanCollide = false
		line.CanQuery = false
		line.Material = Enum.Material.SmoothPlastic
		line.Color = Color3.fromRGB(235, 235, 230)
		line.Size = Vector3.new(0.4, 0.05, d - 1)
		line.CFrame = cf * CFrame.new(-w / 2 + 0.2, 0.13, 0)
		line.Parent = parking
	end
	parking.Parent = into
	return #(data.plazas or {})
end

local function build(data: any)
	local f = Instance.new("Folder")
	f.Name = "Memoria"
	local marco = data.marco
	local right = Vector3.new(marco.u[1], 0, marco.u[2]).Unit
	local count = 0
	for _, e in data.edificios do
		local x, z = e.p[1], e.p[2]
		-- se apoya en el punto más alto de la huella (el edificio llevará zócalo hasta el más bajo)
		local rot = CFrame.fromMatrix(Vector3.zero, right, Vector3.yAxis) * CFrame.Angles(0, e.giro, 0)
		local lo, hi = math.huge, -math.huge
		for _, k in { { 0, 0 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } } do
			local q = rot * Vector3.new(e.o[1] + k[1] * e.tam[1] * 0.45, 0, -e.o[2] + k[2] * e.tam[3] * 0.45)
			local gy = groundY(x + q.X, z + q.Z)
			lo, hi = math.min(lo, gy), math.max(hi, gy)
		end
		local y = hi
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
		p:SetAttribute("Desnivel", math.floor((hi - lo) * 10) / 10)
		p.Parent = f
		count += 1
	end
	local skipped = 0
	for _, m in data.marcas do
		local x, z = m.p[1], m.p[2]
		if onRoad(x, z) then
			skipped += 1
			continue
		end
		local y = groundY(x, z)
		local p: Part
		if m.t == "palmera" then
			p = mark(
				"palmera",
				CFrame.new(x, y + m.h / 2, z) * CFrame.Angles(0, m.r, 0),
				Vector3.new(2, m.h, 2)
			)
			p:SetAttribute("Alto", m.h)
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
	local nPlazas = buildParking(data, listos)
	print(("[Memoria] %d plazas de aparcamiento"):format(nPlazas))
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
