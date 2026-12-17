-- Solo R15 en pista. Los rigs AJU ya traen sockets. En los clásicos
-- adaptamos límites y exclusiones de RagdollService (ver LabLimits).
local limits = require(script.Parent.LabLimits)
local Core = require(game:GetService("ReplicatedStorage").Shared.Physics.Core)
local function new(character)
	local h = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local active
	local untilTime = 0
	local function recover()
		if not active then
			return
		end
		local state = active
		active = nil
		for joint in state.joints do
			if joint.Parent then
				joint.Enabled = true
			end
		end
		for _, item in state.created do
			item:Destroy()
		end
		for part, value in state.parts do
			if part.Parent then
				part.CanCollide = value
			end
		end
		h.RequiresNeck = state.neck
		h.AutoRotate = state.rotate
		h.PlatformStand = state.platform
		character:SetAttribute("LabFallen", nil)
		if h.Health > 0 and character.Parent then
			h:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end

	local function fall(duration)
		if
			active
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
			created = {},
			neck = h.RequiresNeck,
			rotate = h.AutoRotate,
			platform = h.PlatformStand,
		}
		active = state
		local function add(class, parent)
			local instance = Instance.new(class)
			table.insert(state.created, instance)
			instance.Parent = parent
			return instance
		end
		h.RequiresNeck = false
		h.PlatformStand = true
		h.AutoRotate = false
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
				state.parts[limb] = limb.CanCollide
				limb.CanCollide = true
			end
			state.joints[joint] = true
			joint.Enabled = false
		end
		character:SetAttribute("LabFallen", true)
		untilTime = os.clock() + duration + 0.8
		task.delay(duration, function()
			if active == state then
				recover()
			end
		end)
		return true
	end

	local function impact(other, previous)
		if active or h.SeatPart or not other:IsDescendantOf(workspace) or other.Anchored then
			return
		end
		local delta = root.Position - other.Position
		if delta.Magnitude < 0.01 then
			return
		end
		local closing = (other.AssemblyLinearVelocity - root.AssemblyLinearVelocity):Dot(delta.Unit)
		if previous then
			closing = math.max(closing, previous:Dot(delta.Unit))
		end
		local change = Core.contactDelta(root.AssemblyMass, other.AssemblyMass, closing)
		-- El solver resuelve el impulso de contacto. Solo estimamos su gravedad.
		if change > 11 then
			fall(math.clamp(change / 20, 0.85, 2))
		end
	end
	return { fall = fall, recover = recover, impact = impact }
end
return { new = new }
