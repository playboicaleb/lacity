--!strict
-- Cada adaptador instala sus actuadores y devuelve cómo detenerlos al liberar el asiento.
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

	return function()
		move.PlaneVelocity = Vector2.zero
		local look = chassis.CFrame.LookVector
		align.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(look.X, 0, look.Z))
	end
end

local function raycer(model: Model, _chassis: Part, _cf: CFrame)
	-- Etiqueta histórica que usan radio, cámara, volante y taller.
	model:SetAttribute("ArcadeCar", true)
	return function() end
end
local engines = { ["open-tire"] = raycer, ["raycer"] = raycer, ["arcade-v1"] = arcade }
local function attach(id: string, model: Model, chassis: Part, cf: CFrame)
	local install = engines[id] or arcade
	model:SetAttribute("PhysicsEngine", if engines[id] then id else "arcade-v1")
	return install(model, chassis, cf)
end
return table.freeze({ attach = attach })
