--!strict
-- Prepara el dibujo plano del minimapa cuando el mapa ya está construido: calles (una pieza por
-- tramo y un disco por cruce), agua y arena. Queda en ReplicatedStorage.Minimap y cada cliente lo
-- copia en su ViewportFrame (MinimapController). Todo a Y = 0: el minimapa es plano.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MinimapService = {}

local ROAD = Color3.fromRGB(236, 236, 240)
local WATER = Color3.fromRGB(70, 120, 190)
local SAND = Color3.fromRGB(196, 186, 150)
local CELL = 48 -- tamaño de muestra del agua y la arena

local function flat(parent: Instance, cf: CFrame, size: Vector3, color: Color3, shape: Enum.PartType?)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = color
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
end

function MinimapService.build(): Model?
	local old = ReplicatedStorage:FindFirstChild("Minimap")
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "Minimap"
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	local function extend(x: number, z: number)
		minX, maxX = math.min(minX, x), math.max(maxX, x)
		minZ, maxZ = math.min(minZ, z), math.max(maxZ, z)
	end

	-- 1. calles: desde la malla con la que se construyeron (o, si no está, desde las piezas Road)
	local MapService = require(script.Parent.MapService) :: any
	local mesh = MapService.lastMesh
	local roads = 0
	if mesh then
		for _, s in mesh.segs do
			local a, b = Vector3.new(s.a[1], 0, s.a[3]), Vector3.new(s.b[1], 0, s.b[3])
			local len = (b - a).Magnitude
			if len < 0.5 then
				continue
			end
			local w = (s.hwA + s.hwB) * 1.15
			flat(
				model,
				CFrame.lookAt((a + b) / 2 + Vector3.new(0, 2, 0), b + Vector3.new(0, 2, 0)),
				Vector3.new(w, 1, len + w * 0.5),
				ROAD
			)
			extend(a.X, a.Z)
			extend(b.X, b.Z)
			roads += 1
		end
		for _, j in mesh.junctions do
			local d = j.r * 2
			flat(
				model,
				CFrame.new(j.p[1], 2, j.p[3]) * CFrame.Angles(0, 0, math.pi / 2),
				Vector3.new(1, d, d),
				ROAD,
				Enum.PartType.Cylinder
			)
			roads += 1
		end
	else
		local city = workspace:FindFirstChild("City")
		for _, d in if city then city:GetDescendants() else {} do
			if d:IsA("BasePart") and d.Name == "Road" then
				local look = d.CFrame.LookVector
				local yaw = math.atan2(-look.X, -look.Z)
				local cf = CFrame.new(d.Position.X, 2, d.Position.Z) * CFrame.Angles(0, yaw, 0)
				flat(model, cf, Vector3.new(d.Size.X, 1, d.Size.Z), ROAD)
				extend(d.Position.X, d.Position.Z)
				roads += 1
			end
		end
	end
	if roads == 0 then
		warn("[Minimap] no hay calles")
		return nil
	end

	-- 2. agua y arena: rayos hacia abajo en una rejilla; las celdas seguidas de cada fila se unen
	minX, maxX, minZ, maxZ = minX - 1500, maxX + 1500, minZ - 1500, maxZ + 1500
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	params.IgnoreWater = false
	local pieces = 0
	local function kindAt(x: number, z: number): string?
		local hit = workspace:Raycast(Vector3.new(x, 1500, z), Vector3.new(0, -3000, 0), params)
		if not hit or hit.Material == Enum.Material.Water then
			return "water"
		elseif hit.Material == Enum.Material.Sand then
			return "sand"
		end
		return nil
	end
	local rays = 0
	for z = minZ, maxZ, CELL do
		local runKind: string? = nil
		local runStart = minX
		local function close(x: number)
			if runKind then
				local w = x - runStart
				local color = if runKind == "water" then WATER else SAND
				local y = if runKind == "water" then 0 else 1
				flat(model, CFrame.new(runStart + w / 2, y, z), Vector3.new(w, 1, CELL + 1), color)
				pieces += 1
			end
		end
		for x = minX, maxX + CELL, CELL do
			local k = if x <= maxX then kindAt(x, z) else nil
			if k ~= runKind then
				close(x - CELL / 2)
				runKind, runStart = k, x - CELL / 2
			end
			rays += 1
			if rays % 4000 == 0 then
				task.wait()
			end
		end
	end

	model:SetAttribute("Roads", roads)
	model:SetAttribute("Pieces", pieces)
	model.Parent = ReplicatedStorage
	print(("[Minimap] %d calles, %d piezas de agua/arena"):format(roads, pieces))
	return model
end

function MinimapService.start()
	task.spawn(function()
		while not workspace:GetAttribute("MapBuilt") do
			task.wait(1)
		end
		task.wait(1) -- terreno asentado antes de lanzar rayos
		local ok, err = pcall(MinimapService.build)
		if not ok then
			warn("[Minimap] " .. tostring(err))
		end
	end)
end

return MinimapService
