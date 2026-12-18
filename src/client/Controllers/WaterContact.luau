local physics = game:GetService("ReplicatedStorage").Shared.Physics
local W = require(physics.WaterLab)
local Swim = require(physics.Swimmer)
local jumping = Enum.HumanoidStateType.Jumping
local swimming = Enum.HumanoidStateType.Swimming

local function emitter(parent, name)
	local a = Instance.new("Attachment")
	a.Name = name
	a.Parent = parent
	local spray = Instance.new("ParticleEmitter")
	spray.Texture = "rbxasset://textures/particles/smoke_main.dds"
	spray.Rate = 0
	spray.Color = ColorSequence.new(Color3.fromRGB(218, 241, 245))
	spray.Lifetime = NumberRange.new(0.28, 0.58)
	spray.Size = NumberSequence.new(0.36, 0.07)
	spray.Transparency = NumberSequence.new(0.16, 1)
	spray.Acceleration = Vector3.new(0, -48, 0)
	spray.SpreadAngle = Vector2.new(62, 62)
	spray.VelocityInheritance = 0.26
	spray.EmissionDirection = Enum.NormalId.Top
	spray.Parent = a
	return a, spray
end

local function new()
	local locked, oldJump
	local anchor, spray
	local prevHead, prevY, cooldown, stroke = nil, nil, 0, 0
	local function clear()
		if locked and locked.Parent then
			locked:SetStateEnabled(jumping, oldJump)
		end
		locked = nil
		if anchor then
			anchor:Destroy()
			anchor = nil
		end
		prevHead, prevY, cooldown, stroke = nil, nil, 0, 0
	end
	local function update(char, config, dt, axis)
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local head = char and char:FindFirstChild("Head")
		if not root or not head or not hum or hum.Health <= 0 or hum.Sit or hum.SeatPart then
			clear()
			return false
		end
		local p = root.Position
		local y = p.Y - W.level
		local afloat = hum:GetState() == swimming
		local grounded = hum.FloorMaterial ~= Enum.Material.Air and not afloat
		local waterline = if config.Engine == 4 then 1.5 else 0
		if math.abs(y) > 90 or not Swim.contact(y - waterline, afloat, grounded, locked ~= nil) then
			clear()
			return false
		end
		if not locked then
			locked = hum
			oldJump = hum:GetStateEnabled(jumping)
			hum:SetStateEnabled(jumping, false)
			anchor, spray = emitter(root, "WaterContact")
		end
		hum.Jump = false
		local t = workspace:GetServerTimeNow()
		local h, dx, dz = Swim.flow(config, p.X, p.Z, t)
		local v = root.AssemblyLinearVelocity
		local depth = W.level + W.height(config, head.Position.X, head.Position.Z, t) - head.Position.Y
		local entry = not prevY and v.Y < -6
		local hit = depth >= -0.45 and (prevHead or depth) < -0.45
		cooldown -= dt
		stroke -= dt
		if cooldown <= 0 and (entry or hit) then
			local speed = math.clamp(
				if entry then -v.Y else (depth - prevHead) / math.max(0.01, dt) + v.Magnitude * 0.35,
				5,
				35
			)
			local origin = if hit then head.Position else Vector3.new(p.X, W.level + h, p.Z)
			anchor.WorldPosition = origin
			spray.Speed = NumberRange.new(5, 9 + speed * 0.48)
			spray:Emit(math.floor(10 + speed * 1.3))
			cooldown = 0.32
		elseif stroke <= 0 and math.abs(y - h) < 1.6 and (v.Magnitude > 3 or h > 0.45) then
			anchor.WorldPosition = Vector3.new(p.X, W.level + h, p.Z)
			spray.Speed = NumberRange.new(3, 7)
			spray:Emit(4)
			stroke = 0.14
		end
		prevHead, prevY = depth, y
		-- Mantener el movimiento de Roblox y añadir arrastre, deriva y flotación local.
		if not grounded and (afloat or y < h + 0.35) then
			local blend = 1 - math.exp(-dt * 2.8)
			local control = if axis == 1 and y > h - 0.85 then 0 else axis
			local vy = Swim.vertical(y, v.Y, h, dt, control)
			if not afloat and y > -0.5 and y < h then
				vy += workspace.Gravity * math.min(dt, 0.04)
			end
			if y < -3 and axis == 0 then
				vy = math.clamp(v.Y, -14, 8)
			end
			root.AssemblyLinearVelocity = Vector3.new(v.X + (dx - v.X) * blend, vy, v.Z + (dz - v.Z) * blend)
		elseif v.Y > 9 then
			root.AssemblyLinearVelocity = Vector3.new(v.X, 9, v.Z)
		end
		return true
	end
	return { update = update, clear = clear }
end
return { new = new }
