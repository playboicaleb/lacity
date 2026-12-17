--!strict
-- En pendiente el coche sin conductor debe quedarse junto al probador.
local driving = PhysicalProperties.new(0.6, 0, 0, 100, 100)
local parked = PhysicalProperties.new(0.6, 0.9, 0, 100, 100)
local function setParked(chassis: Part, stationary: boolean)
	chassis.CustomPhysicalProperties = if stationary then parked else driving
	for _, name in { "FL", "FR", "RL", "RR" } do
		local pad = chassis:FindFirstChild("Parking" .. name)
		if pad and pad:IsA("BasePart") then
			pad.CustomPhysicalProperties = parked
			pad.CanCollide = stationary
		end
	end
end

local function nextId(id: string): string
	return if id == "raycer" then "open-tire" else "raycer"
end

local function attach(id: string, model: Model, chassis: Part)
	-- Etiqueta histórica de cámara, radio y taller, independiente del motor.
	model:SetAttribute("ArcadeCar", true)
	model:SetAttribute("PhysicsEngine", if id == "open-tire" then id else "raycer")
	setParked(chassis, true)
end

local function cycle(model: Model, player: Player): string?
	local chassis = model.PrimaryPart
	if
		not chassis
		or not chassis:IsA("Part")
		or model:GetAttribute("OwnerUserId") ~= player.UserId
		or model:GetAttribute("LabVehicle")
		or model:GetAttribute("Flooded")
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
	model:SetAttribute("PhysicsEngine", id)
	return id
end
return table.freeze({ setParked = setParked, attach = attach, nextId = nextId, cycle = cycle })
