--!strict
-- Construye la ciudad a partir de los datos generados por tools/osm_to_roblox.py.
-- Si ya existe Workspace.City (porque la guardaste en el lugar), no hace nada.
--
-- Para guardar el mapa en el lugar: Play en Studio, copia Workspace.City,
-- para el juego, pega en Workspace y guarda. Así no se construye en cada servidor.

local HttpService = game:GetService("HttpService")

local MapData = script.Parent.Parent:FindFirstChild("MapData")

local CELL_SIZE = 512 -- cada celda es un Model, para que el streaming cargue por zonas
local MAX_PART = 2048 -- tamaño máximo de una Part en Roblox
local ROAD_HEIGHT = 0.6
local GROUND_TOP = 0

local COLORS = {
	ground = Color3.fromRGB(196, 186, 160),
	road = Color3.fromRGB(52, 52, 56),
	motorway = Color3.fromRGB(70, 70, 76),
	building = {
		Color3.fromRGB(232, 222, 205),
		Color3.fromRGB(214, 196, 170),
		Color3.fromRGB(240, 236, 228),
		Color3.fromRGB(190, 170, 150),
		Color3.fromRGB(205, 215, 220),
	},
}

type Data = {
	attribution: string,
	size: { number },
	roads: { { k: string, w: number, p: { number } } },
	buildings: { { number } },
}

local MapService = {}

local function cellFor(city: Model, x: number, z: number): Model
	local name = ("Cell_%d_%d"):format(x // CELL_SIZE, z // CELL_SIZE)
	local cell = city:FindFirstChild(name) :: Model?
	if not cell then
		local newCell = Instance.new("Model")
		newCell.Name = name
		newCell.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		newCell.Parent = city
		cell = newCell
	end
	return cell :: Model
end

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	return part
end

local function buildGround(city: Model, data: Data)
	local sizeX, sizeZ = data.size[1] + 400, data.size[2] + 400
	local ground = Instance.new("Model")
	ground.Name = "Ground"
	ground.Parent = city
	local x0, z0 = -sizeX / 2, -sizeZ / 2
	local x = x0
	while x < x0 + sizeX do
		local w = math.min(MAX_PART, x0 + sizeX - x)
		local z = z0
		while z < z0 + sizeZ do
			local d = math.min(MAX_PART, z0 + sizeZ - z)
			makePart({
				Name = "Ground",
				Size = Vector3.new(w, 4, d),
				CFrame = CFrame.new(x + w / 2, GROUND_TOP - 2, z + d / 2),
				Color = COLORS.ground,
				Material = Enum.Material.Concrete,
				Parent = ground,
			})
			z += d
		end
		x += w
	end
end

local function buildRoads(city: Model, data: Data)
	for _, road in data.roads do
		local p = road.p
		local color = if road.k == "motorway" or road.k == "trunk" then COLORS.motorway else COLORS.road
		local y = GROUND_TOP + ROAD_HEIGHT / 2
		for i = 1, #p - 3, 2 do
			local a = Vector3.new(p[i], y, p[i + 1])
			local b = Vector3.new(p[i + 2], y, p[i + 3])
			local length = (b - a).Magnitude
			if length > 0.1 then
				local mid = (a + b) / 2
				makePart({
					Name = "Road",
					Size = Vector3.new(road.w, ROAD_HEIGHT, length),
					CFrame = CFrame.lookAt(mid, b),
					Color = color,
					Material = Enum.Material.Asphalt,
					Parent = cellFor(city, mid.X, mid.Z),
				})
			end
			-- relleno en cada vértice para que no queden huecos en las curvas
			makePart({
				Name = "RoadJoint",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(ROAD_HEIGHT, road.w, road.w),
				CFrame = CFrame.new(b) * CFrame.Angles(0, 0, math.rad(90)),
				Color = color,
				Material = Enum.Material.Asphalt,
				Parent = cellFor(city, b.X, b.Z),
			})
		end
	end
end

local function buildBuildings(city: Model, data: Data)
	local rng = Random.new(1234)
	for _, b in data.buildings do
		local cx, cz, sx, sz, rot, h = b[1], b[2], b[3], b[4], b[5], b[6]
		makePart({
			Name = "Building",
			Size = Vector3.new(sx, h, sz),
			-- el script de Python mide el ángulo de X hacia Z; en Roblox el giro en Y va al revés
			CFrame = CFrame.new(cx, GROUND_TOP + h / 2, cz) * CFrame.Angles(0, math.rad(-rot), 0),
			Color = COLORS.building[rng:NextInteger(1, #COLORS.building)],
			Material = Enum.Material.SmoothPlastic,
			Parent = cellFor(city, cx, cz),
		})
	end
end

function MapService.start()
	if workspace:FindFirstChild("City") then
		return
	end
	local modules = if MapData then MapData:GetChildren() else {}
	if #modules == 0 then
		warn("[MapService] No hay datos de mapa. Ejecuta tools/osm_to_roblox.py.")
		return
	end

	local city = Instance.new("Model")
	city.Name = "City"
	for _, module in modules do
		if module:IsA("ModuleScript") then
			local data = HttpService:JSONDecode(require(module) :: any) :: Data
			buildGround(city, data)
			buildRoads(city, data)
			buildBuildings(city, data)
			city:SetAttribute("Attribution", data.attribution)
			print(
				("[MapService] %s: %d calles, %d edificios"):format(module.Name, #data.roads, #data.buildings)
			)
		end
	end
	city.Parent = workspace
end

return MapService
