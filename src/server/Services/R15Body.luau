-- R15 en ciudad y pista. Los rigs AJU ya traen sockets. En los clásicos
-- adaptamos límites y exclusiones de RagdollService (ver LabLimits).
local limits = require(script.Parent.LabLimits)
local Core = require(game:GetService("ReplicatedStorage").Shared.Physics.Core)
local GetUp = require(game:GetService("ReplicatedStorage").Shared.Physics.GetUp)
local GetUpTag = "LaCityGetUp"
local Players = game:GetService("Players")
local function new(character, dummy)
	local h = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local created, constraints, limbs, joints = {}, {}, {}, {}
	local function add(class, parent)
		local instance = Instance.new(class)
		table.insert(created, instance)
		if instance:IsA("Constraint") or instance:IsA("NoCollisionConstraint") then
			instance.Enabled = false
			table.insert(constraints, instance)
		end
		instance.Parent = parent
		return instance
	end

	for _, pair in limits.NoCollisionConstraints do
		local a, b = character:FindFirstChild(pair[1]), character:FindFirstChild(pair[2])
		if a and b then
			local c = add("NoCollisionConstraint", root)
			c.Part0 = a
			c.Part1 = b
		end
	end
	for _, joint in character:GetDescendants() do
		local tune = limits.Sockets[joint.Name]
		if
			not tune
			or not (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint"))
			or not joint.Enabled
		then
			continue
		end
		local limb
		if joint:IsA("Motor6D") then
			if not joint.Part0 or not joint.Part1 then
				continue
			end
			limb = joint.Part1
			local a = add("Attachment", joint.Part0)
			local b = add("Attachment", limb)
			a.CFrame = joint.C0
			b.CFrame = joint.C1
			local socket = add("BallSocketConstraint", limb)
			socket.Attachment0 = a
			socket.Attachment1 = b
			for key, value in tune do
				socket[key] = value
			end
			socket.LimitsEnabled = true
			socket.TwistLimitsEnabled = true
		else
			if not joint.Attachment1 then
				continue
			end
			limb = joint.Attachment1.Parent
		end
		if limb and limb:IsA("BasePart") then
			limbs[limb] = true
		end
		joints[joint] = true
	end

	local active
	local rising
	local untilTime = 0
	local function finish(state)
		if rising ~= state then
			return
		end
		rising = nil
		for joint, value in state.kinematic or {} do
			if joint.Parent then
				pcall(function()
					joint.IsKinematic = value
				end)
			end
		end
		if dummy and root.Parent then
			root.Anchored = state.anchored
		end
		h.RequiresNeck = state.neck
		h.AutoRotate = state.rotate
		h.PlatformStand = state.platform
		character:RemoveTag(GetUpTag)
		character:SetAttribute("R15GetUp", nil)
		character:SetAttribute("R15GetUpAt", nil)
		character:SetAttribute("R15GetUpCF", nil)
		character:SetAttribute("R15Fallen", nil)
		if h.Health > 0 and character.Parent then
			h:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end

	-- De pie en el sitio donde quedó el cuerpo, mirando hacia donde quedó la cabeza
	-- (boca abajo) o hacia los pies (boca arriba), para que la animación parta de la caída.
	local function standing()
		local torso = character:FindFirstChild("UpperTorso")
		local lower = character:FindFirstChild("LowerTorso")
		if not torso or not lower or not root.Parent or h.Health <= 0 or not character.Parent then
			return nil
		end
		local frame = torso.CFrame
		if frame.UpVector.Y > 0.6 then
			return nil
		end
		local down = frame.LookVector.Y < 0
		local look = frame.UpVector * Vector3.new(1, 0, 1)
		if look.Magnitude < 0.2 then
			look = frame.LookVector * Vector3.new(1, 0, 1) * (if down then -1 else 1)
		end
		if look.Magnitude < 0.05 then
			return nil
		end
		look = look.Unit * (if down then 1 else -1)
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { character }
		params.RespectCanCollide = true
		local ground = workspace:Raycast(lower.Position + Vector3.yAxis * 2, -Vector3.yAxis * 8, params)
		if not ground or ground.Normal.Y < 0.6 or ground.Material == Enum.Material.Water then
			return nil
		end
		local at =
			Vector3.new(lower.Position.X, ground.Position.Y + h.HipHeight + root.Size.Y / 2, lower.Position.Z)
		return CFrame.lookAt(at, at + look), if down then "down" else "up"
	end

	local function grounded()
		local lower = character:FindFirstChild("LowerTorso")
		if not lower then
			return true
		end
		local params = RaycastParams.new()
		params.FilterDescendantsInstances = { character }
		params.RespectCanCollide = true
		return workspace:Raycast(lower.Position, -Vector3.yAxis * 3, params) ~= nil
	end

	local function recover(instant)
		if rising and instant then
			finish(rising)
		end
		if not active then
			return
		end
		local state = active
		active = nil
		local target, face
		if not instant then
			target, face = standing()
		end
		if target then
			-- Marcar antes de mover: los clientes empiezan tumbados y no ven un fotograma de pie.
			character:SetAttribute("R15GetUp", face)
			character:SetAttribute("R15GetUpAt", workspace:GetServerTimeNow())
			character:SetAttribute("R15GetUpCF", target)
			character:AddTag(GetUpTag)
			-- Nunca anclar a un jugador: el ancla pasa su física al servidor y, al soltarla,
			-- el cliente se queda unos segundos sin poder moverse (flotando). Su propio
			-- cliente sujeta la raíz y mueve las articulaciones (GetUpController).
			state.anchored = root.Anchored
			if dummy then
				root.Anchored = true
			end
			-- Rig con AnimationConstraint (Avatar Joint Upgrade): articulaciones cinemáticas
			-- para que el cuerpo siga la pose exacta sin combarse por el peso.
			state.kinematic = {}
			for _, joint in character:GetDescendants() do
				if joint:IsA("AnimationConstraint") and table.find(GetUp.JOINTS, joint.Name) then
					pcall(function()
						state.kinematic[joint] = joint.IsKinematic
						joint.IsKinematic = true
					end)
				end
			end
		end
		for joint in state.joints do
			if joint.Parent then
				joint.Enabled = true
			end
		end
		for _, item in constraints do
			item.Enabled = false
		end
		for part, value in state.parts do
			if part.Parent then
				part.CanCollide = value
			end
		end
		rising = state
		if target then
			root.CFrame = target
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			task.delay(GetUp.DURATION, finish, state)
		else
			state.anchored = root.Anchored
			finish(state)
		end
		local player = Players:GetPlayerFromCharacter(character)
		if player and root.Parent and root:CanSetNetworkOwnership() then
			root:SetNetworkOwner(player)
		end
	end

	local function fall(duration)
		if
			active
			or rising
			or os.clock() < untilTime
			or not character.Parent
			or h.Health <= 0
			or h.SeatPart
			or h.Sit
		then
			return false
		end
		local state = {
			joints = {},
			parts = {},

			neck = h.RequiresNeck,
			rotate = h.AutoRotate,
			platform = h.PlatformStand,
		}
		active = state
		h.RequiresNeck = false
		h.PlatformStand = true
		h.AutoRotate = false
		for _, c in constraints do
			c.Enabled = true
		end
		for part in limbs do
			if part.Parent then
				state.parts[part] = part.CanCollide
				part.CanCollide = true
			end
		end
		for joint in joints do
			if joint.Parent and joint.Enabled then
				state.joints[joint] = true
				joint.Enabled = false
			end
		end
		character:SetAttribute("R15Fallen", true)
		untilTime = os.clock() + duration + 0.8
		local deadline = os.clock() + duration + 4
		local function settle()
			if active ~= state or not root.Parent then
				return
			end
			-- Esperar a que el cuerpo esté quieto y en el suelo: si el ragdoll acaba en el aire,
			-- el jugador queda de pie sin haber caído.
			local moving = root.AssemblyLinearVelocity.Magnitude > 8
				or root.AssemblyAngularVelocity.Magnitude > 5
			if (moving or not grounded()) and os.clock() < deadline then
				task.delay(0.12, settle)
				return
			end
			recover()
		end
		task.delay(duration, settle)
		return true
	end

	local function impact(other, previous)
		if active or rising or h.SeatPart or not other:IsDescendantOf(workspace) or other.Anchored then
			return
		end
		-- La velocidad vertical corresponde al aterrizaje, no a un golpe lateral.
		local delta = (root.Position - other.Position) * Vector3.new(1, 0, 1)
		if
			other.Name == "LabBox"
			and other.CFrame:PointToObjectSpace(root.Position).Y > other.Size.Y / 2 + 1
		then
			return false
		end
		if delta.Magnitude < 0.01 then
			return
		end
		local closing = (other.AssemblyLinearVelocity - root.AssemblyLinearVelocity):Dot(delta.Unit)
		if previous then
			closing = math.max(closing, previous:Dot(delta.Unit))
		end
		local change = Core.contactDelta(root.AssemblyMass, other.AssemblyMass, closing)
		if change <= 16 or not fall(math.clamp(change / 20, 0.85, 2)) then
			return false
		end
		local car = other.Parent
		if car and car:GetAttribute("ArcadeCar") then
			local away = delta.Unit
			local velocity = root.AssemblyLinearVelocity
			-- Conservar los roces suaves. Los golpes rápidos proyectan el cuerpo por encima del capó.
			local strong = math.clamp((change - 20) / 40, 0, 1)
			local forward =
				math.max(0, math.min(change * (0.24 + 0.32 * strong), 52, 96 - velocity:Dot(away)))
			local rise = math.max(0, math.clamp(change * (0.35 + 0.35 * strong), 10, 60) - velocity.Y)
			local launch = away * forward + Vector3.yAxis * rise
			local assemblies = { [root.AssemblyRootPart or root] = true }
			for limb in limbs do
				assemblies[limb.AssemblyRootPart or limb] = true
			end
			local applied = 0
			for assembly in assemblies do
				if not assembly.Anchored then
					assembly:ApplyImpulse(launch * assembly.AssemblyMass)
					applied += 1
				end
			end
			return true, launch, applied
		end
		return true
	end
	local function destroy()
		recover(true)
		for _, item in created do
			item:Destroy()
		end
	end
	return { fall = fall, recover = recover, impact = impact, destroy = destroy }
end
local Landing = require(game:GetService("ReplicatedStorage").Shared.Physics.Landing)
local function landingMonitor(character, h, root)
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local peak, previousDown = root.Position.Y, 0
	return function(enabled)
		local y = root.Position.Y
		local down = -root.AssemblyLinearVelocity.Y
		if
			not enabled
			or h.SeatPart
			or h.Sit
			or h.Health <= 0
			or h:GetState() == Enum.HumanoidStateType.Swimming
			or h:GetState() == Enum.HumanoidStateType.Climbing
			or character:GetAttribute("R15Fallen")
			or down <= 0 and previousDown < 75
		then
			peak = y
			previousDown = 0
			return
		end
		peak = math.max(peak, y)
		local height = h.HipHeight + root.Size.Y / 2
		local ground = workspace:Raycast(root.Position, -Vector3.yAxis * (height + 1.5), params)
		if ground and ground.Normal.Y > 0.45 then
			local gap = ground.Distance - height
			if Landing.hard(peak - y + gap, math.max(down, previousDown), gap) then
				peak = y
				previousDown = 0
				return true
			end
			if gap <= 0.35 then
				peak = y
			end
		end
		previousDown = down
		return false
	end
end
return { new = new, landingMonitor = landingMonitor }
