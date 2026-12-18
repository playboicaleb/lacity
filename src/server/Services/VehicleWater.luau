--!strict
local RunService = game:GetService("RunService")

local terrain = workspace.Terrain
local voxelSize = 4
local cellSize = Vector3.one * voxelSize
local channels = { "LiquidOccupancy" }

local function submerged(chassis: Part): boolean
	-- Consultar el agua a la altura del chasis, incluso si ya está bajo la superficie.
	local point = chassis.Position - Vector3.yAxis * (chassis.Size.Y * 0.24)
	local cell = Vector3.new(
		math.floor(point.X / voxelSize),
		math.floor(point.Y / voxelSize),
		math.floor(point.Z / voxelSize)
	) * voxelSize
	local contents = terrain:ReadVoxelChannels(Region3.new(cell, cell + cellSize), voxelSize, channels)
	return point.Y - cell.Y < contents.LiquidOccupancy[1][1][1] * voxelSize
end

local function watch(model: Model, chassis: Part, onFlood: () -> ())
	local elapsed = 0
	local floodTime = 0
	local drag: VectorForce? = nil
	local function update(dt: number)
		if not chassis:IsDescendantOf(workspace) or chassis.Anchored then
			return
		end
		if not drag then
			elapsed += dt
			if elapsed < 0.10 then
				return
			end
			elapsed = 0
			if not submerged(chassis) then
				return
			end
			model:SetAttribute("Flooded", true)
			if chassis:CanSetNetworkOwnership() then
				chassis:SetNetworkOwner(nil)
			end
			-- Más denso que el agua. El coche pierde velocidad y se hunde con el motor apagado.
			chassis.CustomPhysicalProperties = PhysicalProperties.new(2.5, 0.8, 0, 100, 100)
			local anchor = Instance.new("Attachment")
			anchor.Name = "WaterDrag"
			anchor.Parent = chassis
			drag = Instance.new("VectorForce")
			drag.RelativeTo = Enum.ActuatorRelativeTo.World
			drag.ApplyAtCenterOfMass = true
			drag.Attachment0 = anchor
			drag.Parent = anchor
			onFlood()
		end
		local velocity = chassis.AssemblyLinearVelocity
		local horizontal = Vector3.new(velocity.X, 0, velocity.Z)
		-- Amortiguación dependiente del paso; no invierte la velocidad con un fotograma lento.
		local step = math.max(dt, 1 / 240)
		local waterDrag = (1 - math.exp(-4 * step)) / step
		local verticalDrag = (1 - math.exp(-12 * step)) / step
		local sink = 0.7
		if model:GetAttribute("LabVehicle") then
			floodTime += dt
			sink = -0.48 + 1.18 * math.min(floodTime / 4, 1)
		end
		drag.Force = chassis.AssemblyMass
			* (
				-horizontal * waterDrag
				- Vector3.yAxis * (workspace.Gravity * sink + velocity.Y * verticalDrag)
			)
	end
	local connection = RunService.PreSimulation:Connect(update)
	chassis.Destroying:Connect(function()
		connection:Disconnect()
	end)
	return update
end

return table.freeze({ watch = watch, submerged = submerged })
