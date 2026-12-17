--!strict
-- Coches: cada jugador aparece con su coche al lado. El coche es una caja física sin fricción
-- que se mueve con restricciones (LinearVelocity + AlignOrientation); el cliente del conductor
-- las controla (ver client/Controllers/VehicleController). Sin ruedas físicas: más estable
-- en el relieve y fácil de ajustar.

local InsertService = game:GetService("InsertService")
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared

local Engines = require(script.Parent.VehicleEngines)
local Cars = require(Shared.Config.Cars)
local Net = require(Shared.Net)
local CarSkins = require(script.Parent.CarSkins)

local SKIN_CHASSIS_H = 2 -- alto de la caja invisible que choca en los coches con carrocería de la tienda

local VehicleService = {}
local Rig = require(script.Parent.CabinRig)
local Impact = require(script.Parent.VehicleImpact)

local folder: Folder
local owned: { [Player]: { Model } } = {}
local chosen: { [Player]: string } = {} -- último coche elegido en el menú
local libraryTemplate: Model? = nil

-- Carga el coche de la tienda una vez. Lista sus scripts en la consola (/console) para revisarlos.
local function loadLibraryCar()
	if Cars.LIBRARY_CAR_ID == 0 then
		return
	end
	local ok, result = pcall(InsertService.LoadAsset, InsertService, Cars.LIBRARY_CAR_ID)
	if not ok then
		warn("[VehicleService] No se pudo cargar el coche de la tienda: " .. tostring(result))
		return
	end
	local container = result :: Model
	local car = container:FindFirstChildWhichIsA("Model")
	if not car then
		warn("[VehicleService] El paquete de la tienda no trae un Model de coche")
		return
	end
	local scripts = {}
	for _, d in car:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			table.insert(scripts, d.ClassName .. " " .. d:GetFullName())
		end
	end
	print(("[VehicleService] Coche de la tienda '%s' con %d scripts:"):format(car.Name, #scripts))
	for _, line in scripts do
		print("  " .. line)
	end
	car.Parent = nil
	libraryTemplate = car
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
end

local function visual(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Construye el coche con el frente hacia -Z (LookVector), centrado en `cf`.
function VehicleService.makeCar(modelId: string, cf: CFrame, owner: Player?, engineId: string?): Model
	local spec = Cars.MODELS[modelId] or Cars.MODELS[Cars.STARTER]
	local skin = CarSkins.get(modelId)
	local size = spec.size
	if skin then
		size = Vector3.new(skin.size.X * 0.92, spec.size.Y, skin.size.Z * 0.92)
	end
	local model = Instance.new("Model")
	model.Name = if spec.brand then spec.brand .. " " .. spec.name else spec.name
	model:SetAttribute("CarModel", modelId)
	if owner then
		model:SetAttribute("OwnerUserId", owner.UserId)
	end

	-- chasis: la única pieza que choca. Sin fricción para que deslice sobre el terreno.
	local bodyHeight = if skin then SKIN_CHASSIS_H else size.Y * 0.45
	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = Vector3.new(size.X, bodyHeight, size.Z)
	chassis.CFrame = cf
	chassis.Color = spec.color
	chassis.Material = Enum.Material.SmoothPlastic
	chassis.TopSurface = Enum.SurfaceType.Smooth
	chassis.BottomSurface = Enum.SurfaceType.Smooth
	chassis.Parent = model
	model.PrimaryPart = chassis

	if skin then
		-- carrocería de la tienda: la caja no se ve y todo lo visible va soldado a ella
		chassis.Transparency = 1
		local body = skin.model:Clone()
		body.Name = "Body"
		body:PivotTo(cf * CFrame.new(0, -bodyHeight / 2 + skin.bottom, 0))
		local wheels = body:FindFirstChild("Wheels")
		local mounts: { [Instance]: BasePart } = {}
		if wheels then
			for _, name in { "FL", "FR", "RL", "RR" } do
				local wheel = wheels:FindFirstChild(name)
				if wheel and wheel:IsA("BasePart") then
					local motor = Instance.new("Motor6D")
					motor.Name = "Wheel" .. name
					motor.Part0 = chassis
					motor.Part1 = wheel
					motor.C0 = CFrame.new(cf:PointToObjectSpace(wheel.Position))
					motor.C1 = wheel.CFrame:ToObjectSpace(cf * motor.C0)
					motor:SetAttribute("Radius", skin.wheelRadius)
					motor.Parent = chassis
					motor:AddTag("LaCityWheel")
					mounts[wheel] = wheel
					for _, part in wheel:GetDescendants() do
						if part:IsA("BasePart") and not part:FindFirstAncestor("Fixed") then
							mounts[part] = wheel
						end
					end
				end
			end
		end
		local steering = body:FindFirstChild("Steering_1")
		if body:GetAttribute("Workshop") and steering and steering:IsA("BasePart") then
			local link = Instance.new("Motor6D")
			link.Name = "Steering"
			link.Part0 = chassis
			link.Part1 = steering
			link.C0 = CFrame.new(cf:PointToObjectSpace(steering.Position))
			link.C1 = steering.CFrame:ToObjectSpace(cf * link.C0)
			link.Parent = chassis
			for _, part in body:GetChildren() do
				if part:IsA("BasePart") and part.Name:match("^Steering_") then
					mounts[part] = steering
				end
			end
		end
		for _, d in body:GetDescendants() do
			if d:IsA("BasePart") and mounts[d] ~= d then
				weld(mounts[d] or chassis, d)
			end
		end
		body.Parent = model
	else
		VehicleService.boxBody(model, chassis, cf, size, bodyHeight, spec.color)
	end

	-- asiento del conductor (el control táctil de Roblox ya maneja VehicleSeat)
	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriveSeat"
	seat.Size = Vector3.new(2, 0.4, 2)
	if skin then
		seat.CFrame = cf * CFrame.new(0, -bodyHeight / 2 + skin.bottom, 0) * skin.seat
	else
		seat.CFrame = cf * CFrame.new(-size.X * 0.2, bodyHeight / 2 + 0.2, size.Z * 0.08)
	end
	seat.Transparency = 1
	seat.CanCollide = false
	seat.Massless = true
	seat.MaxSpeed = 0
	seat.Torque = 0
	seat.HeadsUpDisplay = false
	seat.Parent = model
	weld(chassis, seat)
	local eye = Instance.new("Attachment")
	eye.Name = "DriverEye"
	local roof = if skin
		then skin.size.Y - skin.bottom - skin.seat.Position.Y
		else spec.size.Y - bodyHeight - 0.2
	-- coches con medidas reales (taller AC): ojos a la altura de una persona sentada, por encima
	-- del salpicadero; el tope de 2.15 los dejaba por debajo y no se veía la calle
	local measured = skin and skin.model:GetAttribute("Measured")
	eye.Position = Vector3.new(
		0,
		math.clamp(roof - (if measured then 0.45 else 0.48), 1.05, if measured then 3.9 else 2.15),
		-0.18
	)
	eye.Parent = seat
	if skin then
		local own = skin.model:GetAttribute("Workshop")
		Rig.fit(seat, roof)
		local center = Vector3.new(0, eye.Position.Y - 0.86, -1.48)
		if own then
			local steering = chassis:FindFirstChild("Steering") :: Motor6D
			center = seat.CFrame:PointToObjectSpace((cf * steering.C0).Position)
			Rig.passengers(
				model,
				chassis,
				seat,
				roof,
				-2 * skin.seat.X,
				skin.model:GetAttribute("FourSeats") == true
			)
			-- Adelantar la vista al respaldo y mantenerla por encima del volante.
			local ceiling = math.max(1.05, roof - 0.68)
			local height = math.min(ceiling, math.max(center.Y + 0.92, roof - 1.05))
			eye.Position = Vector3.new(0, height, math.clamp(center.Z * 0.25, -0.68, -0.22))
		end
		seat:SetAttribute("GripCenter", center)
		Rig.hands(seat, center)
	end
	VehicleService.finish(model, chassis, seat, cf, engineId)
	Impact.attach(model, chassis, seat, spec.top)
	model.Parent = folder
	return model
end

-- carrocería de cajas del coche arcade original (sin modelo de la tienda)
function VehicleService.boxBody(
	model: Model,
	chassis: Part,
	cf: CFrame,
	size: Vector3,
	bodyHeight: number,
	color: Color3
)
	-- cabina y cristales
	local cabinH = size.Y - bodyHeight
	local cabin = visual(
		model,
		"Cabin",
		Vector3.new(size.X * 0.86, cabinH, size.Z * 0.5),
		cf * CFrame.new(0, (bodyHeight + cabinH) / 2, size.Z * 0.05),
		Color3.fromRGB(30, 36, 48),
		Enum.Material.Glass
	)
	cabin.Transparency = 0.15
	weld(chassis, cabin)
	local roof = visual(
		model,
		"Roof",
		Vector3.new(size.X * 0.88, 0.3, size.Z * 0.46),
		cf * CFrame.new(0, bodyHeight / 2 + cabinH, size.Z * 0.05),
		color
	)
	weld(chassis, roof)

	-- ruedas (solo visuales)
	local wheelD = math.min(3.2, bodyHeight * 1.6)
	for _, offset in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
		local wheel = visual(
			model,
			"Wheel",
			Vector3.new(1.2, wheelD, wheelD),
			cf * CFrame.new(offset[1] * (size.X / 2 - 0.4), -bodyHeight / 2 + 0.2, offset[2] * size.Z * 0.32),
			Color3.fromRGB(25, 25, 28)
		)
		wheel.Shape = Enum.PartType.Cylinder
		weld(chassis, wheel)
	end
	-- faros
	for _, side in { -1, 1 } do
		local light = visual(
			model,
			"Headlight",
			Vector3.new(1.4, 0.6, 0.2),
			cf * CFrame.new(side * size.X * 0.32, 0, -size.Z / 2),
			Color3.fromRGB(255, 245, 200),
			Enum.Material.Neon
		)
		weld(chassis, light)
	end
end

-- Manejar (prompt), restricciones de movimiento y dueño de la física
function VehicleService.finish(model: Model, chassis: Part, seat: VehicleSeat, cf: CFrame, engineId: string?)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Manejar"
	prompt.ObjectText = model.Name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = chassis
	prompt.Triggered:Connect(function(player)
		if seat.Occupant then
			return
		end
		local ownerId = model:GetAttribute("OwnerUserId")
		if ownerId and ownerId ~= player.UserId then
			return -- por ahora cada uno maneja solo su coche
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			seat:Sit(humanoid)
		end
	end)

	Engines.attach(engineId or "arcade-v1", model, chassis, cf)
	-- quien se sienta toma el control físico del coche
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occupant = seat.Occupant
		-- con alguien al volante, el aviso "Manejar" se esconde
		prompt.Enabled = occupant == nil
		local player = occupant and Players:GetPlayerFromCharacter(occupant.Parent)
		if
			occupant
			and model:GetAttribute("LabVehicle")
			and (
				not player
				or player.UserId ~= model:GetAttribute("OwnerUserId")
				or not player:GetAttribute("InPhysicsLab")
				or player:GetAttribute("SkyDev") ~= true
			)
		then
			occupant.Sit = false
			return
		end
		if model:GetAttribute("PhysicsEngine") ~= "arcade-v1" then
			Engines.setParked(chassis, player == nil)
		end
		if chassis:CanSetNetworkOwnership() then
			chassis:SetNetworkOwner(player)
		end
		if not player then
			Engines.stop(chassis)
		end
	end)
end

-- Busca el suelo debajo de un punto, ignorando personajes y coches.
local function groundBelow(position: Vector3, ignore: { Instance }): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + Vector3.new(0, 60, 0), Vector3.new(0, -400, 0), params)
	return hit and hit.Position
end

-- "Traductor" para el coche A-Chassis: su carrocería y suspensión se quedan, pero se maneja con
-- el mismo joystick clásico que el coche arcade (VehicleController empuja el asiento). La interfaz
-- del A-Chassis (relojes, radar y botones) la quita el cliente.
local function adaptLibraryCar(car: Model, flat: Vector3)
	local seat = car:FindFirstChild("DriveSeat", true)
	if not (seat and seat:IsA("VehicleSeat")) then
		warn("[VehicleService] El coche de la tienda no tiene DriveSeat")
		return
	end
	car:SetAttribute("ArcadeCar", true)
	car:SetAttribute("CarModel", "marea")
	car:SetAttribute("SeatDriven", true)
	seat.HeadsUpDisplay = false

	local attach = Instance.new("Attachment")
	attach.Name = "Drive"
	attach.Parent = seat

	local move = Instance.new("LinearVelocity")
	move.Name = "Move"
	move.Attachment0 = attach
	move.RelativeTo = Enum.ActuatorRelativeTo.World
	move.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	move.PrimaryTangentAxis = Vector3.xAxis
	move.SecondaryTangentAxis = Vector3.zAxis
	move.PlaneVelocity = Vector2.zero
	move.MaxForce = 4e5
	move.Parent = seat

	local align = Instance.new("AlignOrientation")
	align.Name = "Upright"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attach
	align.CFrame = CFrame.lookAt(Vector3.zero, flat)
	align.Responsiveness = 25
	align.MaxTorque = 4e6
	align.Parent = seat

	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occupant = seat.Occupant
		local player = occupant and Players:GetPlayerFromCharacter(occupant.Parent)
		if seat:CanSetNetworkOwnership() then
			seat:SetNetworkOwner(player)
		end
		if not player then
			move.PlaneVelocity = Vector2.zero
			local look = seat.CFrame.LookVector
			align.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(look.X, 0, look.Z))
		end
	end)
end

local function spawnFor(player: Player, character: Model, key: string?)
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not root then
		return
	end
	-- espera a que el personaje esté colocado en su punto de aparición
	while not character:IsDescendantOf(workspace) do
		task.wait(0.1)
	end
	task.wait(1)
	if player.Character ~= character or player:GetAttribute("InPhysicsLab") then
		return
	end
	for _, old in owned[player] or {} do
		old:Destroy()
	end
	owned[player] = {}
	local flat = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	if flat.Magnitude < 0.1 then
		flat = Vector3.new(0, 0, -1)
	end
	flat = flat.Unit
	local right = flat:Cross(Vector3.yAxis)
	local spot = root.Position + right * 12
	local ground = groundBelow(spot, { character, folder }) or (spot - Vector3.new(0, 3, 0))
	local id = key or chosen[player] or Cars.FIRST
	local spec = Cars.MODELS[id]
	if spec.asset then
		CarSkins.wait(id, 8)
	end
	if player.Character ~= character or player:GetAttribute("InPhysicsLab") then
		return
	end
	local h = if CarSkins.get(id) then SKIN_CHASSIS_H else spec.size.Y * 0.45
	local cf = CFrame.lookAt(ground, ground + flat) + Vector3.new(0, h / 2 + 1.5, 0)
	local engine = if player:GetAttribute("SkyDev") == true
		then player:GetAttribute("StreetEngine") or "raycer"
		else Cars.ENGINES.physics
	local streetCar = VehicleService.makeCar(id, cf, player, engine)
	player:SetAttribute("StreetEngine", streetCar:GetAttribute("PhysicsEngine"))
	table.insert(owned[player], streetCar)

	-- el coche de la tienda, al otro lado, para comparar
	if libraryTemplate then
		local car = libraryTemplate:Clone()
		local _, size = car:GetBoundingBox()
		local leftSpot = root.Position - right * 16
		local leftGround = groundBelow(leftSpot, { character, folder }) or (leftSpot - Vector3.new(0, 3, 0))
		car:PivotTo(CFrame.lookAt(leftGround, leftGround + flat) + Vector3.new(0, size.Y / 2 + 1, 0))
		adaptLibraryCar(car, flat)
		car.Parent = folder
		table.insert(owned[player], car)
	end
end

-- Una solicitud como máximo por jugador, sin ceder el hilo de la física.
local function streamRoad(player: Player)
	local last: Vector3? = nil
	while player.Parent == Players do
		task.wait(0.5)
		local character = player.Character
		local h = character and character:FindFirstChildOfClass("Humanoid")
		local seat = h and h.SeatPart
		if not seat or not seat.Parent or not seat.Parent:GetAttribute("ArcadeCar") then
			last = nil
			continue
		end
		local v = seat.AssemblyLinearVelocity
		local flat = Vector3.new(v.X, 0, v.Z)
		if flat.Magnitude < 45 then
			last = nil
			continue
		end
		local destination = seat.Position + flat.Unit * math.clamp(flat.Magnitude * 2, 160, 420)
		if not last or (destination - last).Magnitude >= 128 then
			local ok = pcall(function()
				player:RequestStreamAroundAsync(destination, 1)
			end)
			if ok then
				last = destination
			end
		end
	end
end

function VehicleService.cycleStreet(player: Player): string?
	if player:GetAttribute("SkyDev") ~= true or player:GetAttribute("InPhysicsLab") then
		return nil
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local human = character and character:FindFirstChildOfClass("Humanoid")
	local car = owned[player] and owned[player][1]
	if
		not human
		or human.Health <= 0
		or human.Sit
		or human.SeatPart
		or not root
		or not root:IsA("BasePart")
		or not car
		or car.Parent ~= folder
		or not car.PrimaryPart
		or (car.PrimaryPart.Position - root.Position).Magnitude > 25
	then
		return "Acércate a tu coche"
	end
	local engine = Engines.cycle(car, player)
	if not engine then
		return "Detén y vacía el coche"
	end
	player:SetAttribute("StreetEngine", engine)
	return nil
end

function VehicleService.start()
	folder = Instance.new("Folder")
	folder.Name = "Vehicles"
	folder.Parent = workspace
	task.spawn(loadLibraryCar)
	CarSkins.load()

	local function track(player: Player)
		if workspace.StreamingEnabled then
			task.spawn(streamRoad, player)
		end
		player.CharacterAdded:Connect(function(character)
			task.spawn(spawnFor, player, character)
		end)
		if player.Character then
			task.spawn(spawnFor, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		track(player)
	end
	local lastRequest: { [Player]: number } = {}
	Net.get("CarSpawn").OnServerEvent:Connect(function(player, key)
		if player:GetAttribute("InPhysicsLab") then
			return
		end
		if typeof(key) ~= "string" or not table.find(Cars.MENU, key) then
			key = chosen[player] or Cars.FIRST
		end
		local now = os.clock()
		if now - (lastRequest[player] or 0) < 3 then
			return
		end
		lastRequest[player] = now
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and humanoid and humanoid.Health > 0 and not humanoid.SeatPart then
			chosen[player] = key
			task.spawn(spawnFor, player, character, key)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		for _, car in owned[player] or {} do
			car:Destroy()
		end
		owned[player] = nil
		chosen[player] = nil
	end)
end

return VehicleService
