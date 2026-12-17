--!strict
-- En pendiente el coche sin conductor debe quedarse junto al probador.
local driving = PhysicalProperties.new(0.6, 0, 0, 100, 100)
local parked = PhysicalProperties.new(0.6, 0.9, 0, 100, 100)
local function setParked(chassis: Part, stationary: boolean)
	chassis.CustomPhysicalProperties = if stationary then parked else driving
end

-- Los actuadores arcade se sustituyen solo en parado.
local function arcade(model: Model, chassis: Part, cf: CFrame)
	model:SetAttribute("ArcadeCar", true)
	-- restricciones de movimiento
	local attach = Instance.new("Attachment")
	attach.Name = "Drive"
	attach.Parent = chassis

	local move = Instance.new("LinearVelocity")
	move.Name = "Move"
	move.Attachment0 = attach
	move.RelativeTo = Enum.ActuatorRelativeTo.World
	move.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	move.PrimaryTangentAxis = Vector3.xAxis
	move.SecondaryTangentAxis = Vector3.zAxis
	move.PlaneVelocity = Vector2.zero
	move.MaxForce = 4e5
	move.Parent = chassis

	local align = Instance.new("AlignOrientation")
	align.Name = "Upright"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attach
	align.CFrame = cf.Rotation
	align.Responsiveness = 25
	align.MaxTorque = 4e6
	align.Parent = chassis
end

local function stop(chassis: Part)
	local move = chassis:FindFirstChild("Move")
	local align = chassis:FindFirstChild("Upright")
	if move and move:IsA("LinearVelocity") and align and align:IsA("AlignOrientation") then
		move.PlaneVelocity = Vector2.zero
		local look = chassis.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.01 then
			align.CFrame = CFrame.lookAt(Vector3.zero, flat)
		end
	end
end

local function nextId(id: string): string
	if id == "arcade-v1" then
		return "raycer"
	end
	if id == "raycer" then
		return "open-tire"
	end
	return "arcade-v1"
end

-- Los dos motores por rueda se instalan en el cliente al ocupar el asiento.
local function raycer(model: Model, _chassis: Part, _cf: CFrame)
	model:SetAttribute("ArcadeCar", true)
end
local engines = { ["open-tire"] = raycer, ["raycer"] = raycer, ["arcade-v1"] = arcade }
local function attach(id: string, model: Model, chassis: Part, cf: CFrame)
	local install = engines[id] or arcade
	model:SetAttribute("PhysicsEngine", if engines[id] then id else "arcade-v1")
	install(model, chassis, cf)
	setParked(chassis, install ~= arcade)
end
local function cycle(model: Model, player: Player): string?
	local chassis = model.PrimaryPart
	if
		not chassis
		or not chassis:IsA("Part")
		or model:GetAttribute("OwnerUserId") ~= player.UserId
		or model:GetAttribute("LabVehicle")
		or model:GetAttribute("SeatDriven")
		or chassis.AssemblyLinearVelocity.Magnitude > 1
		or chassis.AssemblyAngularVelocity.Magnitude > 0.3
	then
		return nil
	end
	for _, part in model:GetDescendants() do
		if (part:IsA("Seat") or part:IsA("VehicleSeat")) and part.Occupant then
			return nil
		end
	end
	local id = nextId(model:GetAttribute("PhysicsEngine") :: string)
	for _, name in { "Move", "Upright", "Drive" } do
		local old = chassis:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	attach(id, model, chassis, chassis.CFrame)
	return id
end
return table.freeze({ setParked = setParked, attach = attach, stop = stop, nextId = nextId, cycle = cycle })
