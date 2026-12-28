--!strict
-- Datos del mapa completo y del minimapa (Caleb, 2026-12-27). Cuando el mapa está construido deja
-- en ReplicatedStorage (el cliente no tiene todo el mapa por el streaming):
--   MapaFondo     "x0,z0,celda,columnas,filas|fila;fila;..."  rejilla del suelo por tramos
--                 (W agua, S arena, G parque/colina, L ciudad), p. ej. "W12L30G4"
--   MapaEdificios "x,z,ancho,fondo,giro,entrable;..."        huella de cada edificio
-- Las calles y los cruces ya los deja MapService (MiniMap, MiniMapCruces).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local MapaService = {}

local CELL = 32 -- studs por celda del fondo
local MARGIN = 900 -- mar alrededor de la última calle

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { workspace.Terrain }
rayParams.IgnoreWater = false

local function classify(x: number, z: number): string
	local hit = workspace:Raycast(Vector3.new(x, 2000, z), Vector3.new(0, -4000, 0), rayParams)
	if not hit or hit.Material == Enum.Material.Water or hit.Position.Y < 0.2 then
		return "W"
	end
	local m = hit.Material
	if m == Enum.Material.Sand or m == Enum.Material.Mud then
		return "S"
	elseif m == Enum.Material.Rock or hit.Position.Y > 90 then
		-- colinas; las manchas de pradera de la ciudad salen como ciudad (si no, el mapa sale moteado)
		return "G"
	end
	return "L"
end

local function setValue(name: string, value: string)
	local v = ReplicatedStorage:FindFirstChild(name) or Instance.new("StringValue")
	v.Name = name;
	(v :: StringValue).Value = value
	v.Parent = ReplicatedStorage
end

-- Rejilla del suelo. Cede cada fila para no parar el servidor.
function MapaService.buildGround(): string?
	local roads = ReplicatedStorage:FindFirstChild("MiniMap") :: StringValue?
	if not roads then
		return nil
	end
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for x1, z1, x2, z2 in roads.Value:gmatch("(-?[%d.]+),(-?[%d.]+),(-?[%d.]+),(-?[%d.]+)") do
		local a, b, c, d =
			tonumber(x1) :: number, tonumber(z1) :: number, tonumber(x2) :: number, tonumber(z2) :: number
		minX, maxX = math.min(minX, a, c), math.max(maxX, a, c)
		minZ, maxZ = math.min(minZ, b, d), math.max(maxZ, b, d)
	end
	if minX == math.huge then
		return nil
	end
	local x0 = math.floor((minX - MARGIN) / CELL) * CELL
	local z0 = math.floor((minZ - MARGIN) / CELL) * CELL
	local cols = math.ceil((maxX + MARGIN - x0) / CELL)
	local rows = math.ceil((maxZ + MARGIN - z0) / CELL)
	local out = table.create(rows)
	for r = 0, rows - 1 do
		local z = z0 + (r + 0.5) * CELL
		local parts = {}
		local cur, run = "", 0
		for c = 0, cols - 1 do
			local k = classify(x0 + (c + 0.5) * CELL, z)
			if k == cur then
				run += 1
			else
				if run > 0 then
					table.insert(parts, cur .. run)
				end
				cur, run = k, 1
			end
		end
		table.insert(parts, cur .. run)
		out[r + 1] = table.concat(parts)
		if r % 8 == 7 then
			task.wait()
		end
	end
	return ("%d,%d,%d,%d,%d|"):format(x0, z0, CELL, cols, rows) .. table.concat(out, ";")
end

-- Huella de los edificios QUE EXISTEN (Caleb, 2026-12-28: el minimapa marcaba edificios que aún no
-- están): marcas de la Memoria ya rellenas (atributo Relleno; Entrable = oscuro), los garajes de las
-- torres (workspace.Edificios, atributo Garaje) y los edificios especiales.
function MapaService.buildBuildings(): string
	local list = {}
	local function add(cf: CFrame, size: Vector3, entrable: boolean)
		local look = cf.LookVector
		local yaw = math.atan2(-look.X, -look.Z)
		table.insert(
			list,
			("%d,%d,%d,%d,%.3f,%d"):format(cf.X, cf.Z, size.X, size.Z, yaw, if entrable then 1 else 0)
		)
	end
	for _, p in CollectionService:GetTagged("Memoria") do
		if p:IsA("BasePart") and p:GetAttribute("Tipo") == "edificio" and p:GetAttribute("Relleno") then
			add(p.CFrame, p.Size, p:GetAttribute("Entrable") == true)
		end
	end
	local built = workspace:FindFirstChild("Edificios")
	for _, m in (if built then built:GetChildren() else {}) do
		if m:IsA("Model") and m:GetAttribute("Garaje") then
			local cf, size = m:GetBoundingBox()
			add(cf, size, false)
		end
	end
	for _, m in CollectionService:GetTagged("Special") do
		if m:IsA("Model") then
			local cf, size = m:GetBoundingBox()
			add(cf, size, true)
		elseif m:IsA("BasePart") then
			add(m.CFrame, m.Size, true)
		end
	end
	return table.concat(list, ";")
end

function MapaService.refresh()
	local ground = MapaService.buildGround()
	if ground then
		setValue("MapaFondo", ground)
	end
	setValue("MapaEdificios", MapaService.buildBuildings())
end

function MapaService.start()
	task.spawn(function()
		while not workspace:GetAttribute("MapBuilt") do
			task.wait(1)
		end
		task.wait(2) -- el terreno recién escrito tarda un poco en responder a los rayos
		MapaService.refresh()
		-- Caleb (2026-12-28) vio el minimapa todo azul en el juego: el suelo se medía mientras otros
		-- servicios aún escribían terreno (llano bajo los edificios) y los rayos no daban con nada.
		-- Se vuelve a medir más tarde (si no cambia, el valor no se manda otra vez).
		task.spawn(function()
			for _, delay in { 20, 45, 90 } do
				task.wait(delay)
				local ground = MapaService.buildGround()
				if ground then
					setValue("MapaFondo", ground)
				end
			end
		end)
		-- la Memoria crea sus marcas un poco después: los edificios se vuelven a mandar
		local pending = false
		local function later()
			if pending then
				return
			end
			pending = true
			task.delay(3, function()
				pending = false
				setValue("MapaEdificios", MapaService.buildBuildings())
			end)
		end
		CollectionService:GetInstanceAddedSignal("Memoria"):Connect(later)
		-- los edificios y garajes se ponen después de las marcas
		local function watchBuilt(folder: Instance)
			if folder.Name == "Edificios" then
				folder.ChildAdded:Connect(later)
				later()
			end
		end
		workspace.ChildAdded:Connect(watchBuilt)
		local built = workspace:FindFirstChild("Edificios")
		if built then
			watchBuilt(built)
		end
		CollectionService:GetInstanceAddedSignal("Special"):Connect(later)
		-- si el servidor cambia de trazado (botón de pruebas de calles), se rehace el suelo
		local roads = ReplicatedStorage:FindFirstChild("MiniMap")
		if roads then
			roads:GetPropertyChangedSignal("Value"):Connect(function()
				task.wait(2)
				MapaService.refresh()
			end)
		end
	end)
end

return MapaService
