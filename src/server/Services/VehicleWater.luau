--!strict
local RunService = game:GetService("RunService")

local terrain = RaycastParams.new()
terrain.FilterType = Enum.RaycastFilterType.Include
terrain.FilterDescendantsInstances = { workspace.Terrain }
terrain.IgnoreWater = false

local function submerged(chassis: Part): boolean
	-- Los neumáticos pueden tocar la orilla. El agua debe alcanzar la caja del chasis.
	local position = chassis.Position
	local surfaceProbe = Vector3.new(position.X, math.max(position.Y + 12, 4), position.Z)
	local target = position - Vector3.yAxis * (chassis.Size.Y * 0.24)
	local hit = workspace:Raycast(surfaceProbe, target - surfaceProbe, terrain)
	return hit ~= nil and hit.Material == Enum.Material.Water
end

local function watch(model: Model, chassis: Part, onFlood: () -> ())
	local elapsed = 0
	local drag: VectorForce? = nil
	local connection = RunService.PreSimulation:Connect(function(dt)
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
		drag.Force = chassis.AssemblyMass
			* (
				-horizontal * waterDrag
				- Vector3.yAxis * (workspace.Gravity * 0.7 + velocity.Y * verticalDrag)
			)
	end)
	chassis.Destroying:Connect(function()
		connection:Disconnect()
	end)
end

return table.freeze({ watch = watch, submerged = submerged })
