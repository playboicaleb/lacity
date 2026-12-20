local physics = game:GetService("ReplicatedStorage").Shared.Physics
local W = require(physics.WaterLab)
local Swim = require(physics.Swimmer)
local jumping = Enum.HumanoidStateType.Jumping
local swimming = Enum.HumanoidStateType.Swimming

-- `surface` permite usar el mismo contacto en la playa de la ciudad (nivel 0, SeaSurface).
-- Sin él, se comporta como en Water Lab.
local function new(emit, surface)
	local level = if surface then surface.level else W.level
	local height = if surface then surface.height else W.height
	local flow = if surface then surface.flow else Swim.flow
	local locked, oldJump
	local previousSpeed = 0
	local prevHead, prevY, cooldown, stroke = nil, nil, 0, 0
	local function clear()
		if locked and locked.Parent then
			locked:SetStateEnabled(jumping, oldJump)
		end
		locked = nil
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
		local y = p.Y - level
		local afloat = hum:GetState() == swimming
		local grounded = hum.FloorMaterial ~= Enum.Material.Air and not afloat
		local waterline = if config.Engine == 4 then 1.5 else 0
		if math.abs(y) > 90 or not Swim.contact(y - waterline, afloat, grounded, locked ~= nil) then
			clear()
			previousSpeed = math.max(0, -root.AssemblyLinearVelocity.Y)
			return false
		end
		if not locked then
			locked = hum
			oldJump = hum:GetStateEnabled(jumping)
			hum:SetStateEnabled(jumping, false)
		end
		hum.Jump = false
		local t = workspace:GetServerTimeNow()
		local h, dx, dz = flow(config, p.X, p.Z, t)
		local v = root.AssemblyLinearVelocity
		local depth = level + height(config, head.Position.X, head.Position.Z, t) - head.Position.Y
		local entry = not prevY and math.max(previousSpeed, -v.Y) > 4
		local hit = depth >= -0.55 and (prevHead or -1) < -0.55
		local crest = h > 0.45
			and depth > -1.15
			and depth < 0.3
			and prevHead
			and depth > prevHead
			and cooldown <= 0
		cooldown -= dt
		stroke -= dt
		local surfacePoint = Vector3.new(p.X, level + h, p.Z)
		if entry then
			emit(
				surfacePoint,
				root.AssemblyMass,
				Vector3.new(v.X, -math.max(previousSpeed, -v.Y), v.Z),
				"entry"
			)
		end
		previousSpeed = 0
		if cooldown <= 0 and (hit or crest) then
			local speed =
				math.clamp((depth - (prevHead or depth)) / math.max(0.01, dt) + v.Magnitude * 0.35, 6, 35)
			emit(
				head.Position + head.CFrame.LookVector * 0.35,
				root.AssemblyMass,
				Vector3.new(dx, speed, dz),
				"face"
			)
			-- Impulso horizontal acotado de la cresta, sin lanzar al nadador.
			local push = Vector3.new(dx, 0, dz)
			if h > 0.3 and push.Magnitude > 0.1 then
				v += push.Unit * math.min(4, speed * 0.22, push.Magnitude)
			end
			cooldown = 1.15
		elseif not entry and stroke <= 0 and math.abs(y - h) < 1.85 and (v.Magnitude > 2 or h > 0.35) then
			emit(surfacePoint, root.AssemblyMass, v, "stroke")
			stroke = 0.19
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
