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

return table.freeze({ setParked = setParked, attach = attach, nextId = nextId })
