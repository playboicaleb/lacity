--!strict
local Rig = {}

-- Cambiar la unión de este asiento, nunca las escalas globales del avatar.
local MAX_DROP = 1.65
function Rig.fit(seat: Seat | VehicleSeat, roof: number)
	local function fit(expected: Humanoid)
		local h = seat.Occupant
		local weld = seat:FindFirstChild("SeatWeld")
		local char = h and h.Parent
		if
			not char
			or not h
			or h ~= expected
			or not weld
			or not weld:IsA("Weld")
			or weld.Part0 ~= seat
			or weld.Part1 ~= h.RootPart
		then
			return
		end
		local head = char:FindFirstChild("Head")
		if not head or not head:IsA("BasePart") then
			return
		end
		local function bound(part: BasePart, sign: number): number
			local rel = seat.CFrame:ToObjectSpace(part.CFrame)
			return rel.Y
				+ sign
					* 0.5
					* (math.abs(rel.RightVector.Y) * part.Size.X + math.abs(rel.UpVector.Y) * part.Size.Y + math.abs(
						rel.LookVector.Y
					) * part.Size.Z)
		end
		local crown = bound(head, 1)
		for _, item in char:GetChildren() do
			if item:IsA("Accessory") then
				local handle = item:FindFirstChild("Handle")
				if handle and handle:IsA("BasePart") then
					if handle:FindFirstChild("HairAttachment") or handle:FindFirstChild("HatAttachment") then
						crown = math.max(crown, bound(handle, 1))
					end
				end
			end
		end
		local previous = weld:GetAttribute("CabinDrop") or 0
		local floor = seat:GetAttribute("CabinFloor")
		local limit = MAX_DROP
		if typeof(floor) == "number" then
			for _, side in { "Left", "Right" } do
				local foot = char:FindFirstChild(side .. "Foot")
				if foot and foot:IsA("BasePart") then
					limit = math.min(limit, previous + bound(foot, -1) - floor)
				end
			end
		end
		local need = previous + crown + 0.18 - roof
		local correction = math.clamp(need, 0, math.max(0, limit))
		seat:SetAttribute("CabinConflict", need > correction + 0.03 or limit < 0)
		weld:SetAttribute("CabinDrop", correction)
		weld.C0 = CFrame.new(0, previous - correction, 0) * weld.C0
		seat:SetAttribute("SeatDrop", correction)
	end
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occupant = seat.Occupant
		seat:SetAttribute("SeatDrop", 0)
		seat:SetAttribute("CabinConflict", false)
		if occupant then
			task.delay(0.32, fit, occupant)
			task.delay(1.2, fit, occupant)
		end
	end)
end

function Rig.passengers(
	model: Model,
	chassis: BasePart,
	driver: VehicleSeat,
	roof: number,
	spacing: number,
	four: boolean
)
	for i = 1, if four then 3 else 1 do
		local s = Instance.new("Seat")
		s.Name = ({ "Passenger", "RearLeft", "RearRight" })[i]
		s.Size = driver.Size
		s.CFrame = driver.CFrame * CFrame.new(if i == 2 then 0 else spacing, 0, if i > 1 then 3.24 else 0)
		s.Transparency = 1
		s.CanCollide = false
		s.CanTouch = false
		s.Massless = true
		s.Parent = model
		local join = Instance.new("WeldConstraint")
		join.Part0 = chassis
		join.Part1 = s
		join.Parent = s
		local prompt = Instance.new("ProximityPrompt")
		prompt.ObjectText = s.Name == "Passenger" and "Copiloto" or "Fila trasera"
		prompt.ActionText = "Subir"
		prompt.KeyboardKeyCode = Enum.KeyCode.G
		prompt.MaxActivationDistance = 7
		prompt.RequiresLineOfSight = false
		prompt.Parent = s
		prompt.Triggered:Connect(function(player)
			local char = player.Character
			local h = char and char:FindFirstChildOfClass("Humanoid")
			if
				h
				and h.RootPart
				and not h.Sit
				and h.Health > 0
				and not s.Occupant
				and (h.RootPart.Position - s.Position).Magnitude <= 8
			then
				s:Sit(h)
			end
		end)
		s:GetPropertyChangedSignal("Occupant"):Connect(function()
			prompt.Enabled = not s.Occupant
		end)
		s:SetAttribute("CabinFloor", driver:GetAttribute("CabinFloor"))
		Rig.fit(s, roof)
	end
end

function Rig.hands(seat: VehicleSeat, center: Vector3)
	local controls: { IKControl } = {}
	local targets: { Attachment } = {}
	for i, side in { "Left", "Right" } do
		local grip = Instance.new("Attachment")
		grip.Name = side .. "Grip"
		grip.Position = center + Vector3.new(if i == 1 then -0.72 else 0.72, 0.16, 0)
		grip.Parent = seat
		targets[i] = grip
	end
	local function clear()
		for _, ik in controls do
			ik:Destroy()
		end
		table.clear(controls)
	end
	seat.Destroying:Connect(clear)
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		clear()
		local h = seat.Occupant
		local char = h and h.Parent
		if not h or not char or h.RigType ~= Enum.HumanoidRigType.R15 then
			return
		end
		local floor = seat:GetAttribute("CabinFloor")
		for i, side in { "Left", "Right" } do
			local leg = char:FindFirstChild(side .. "UpperLeg")
			local foot = char:FindFirstChild(side .. "Foot")
			if typeof(floor) == "number" and leg and foot and foot:IsA("BasePart") then
				local pedal = seat:FindFirstChild(side .. "Pedal")
				if not pedal then
					local target = Instance.new("Attachment")
					target.Name = side .. "Pedal"
					target.Parent = seat
					pedal = target
				end
				if pedal:IsA("Attachment") then
					pedal.Position = Vector3.new(
						if i == 1 then -0.48 else 0.48,
						floor + foot.Size.Y / 2 + 0.16,
						math.clamp(center.Z - 0.45, -2.9, -1.85)
					)
					local ik = Instance.new("IKControl")
					ik.Name = side .. "FootPlacement"
					ik.Type = Enum.IKControlType.Position
					ik.ChainRoot = leg
					ik.EndEffector = foot
					ik.Target = pedal
					ik.SmoothTime = 0.1
					ik.Parent = h
					table.insert(controls, ik)
				end
			end
			local arm = char:FindFirstChild(side .. "UpperArm")
			local hand = char:FindFirstChild(side .. "Hand")
			if arm and hand then
				local ik = Instance.new("IKControl")
				ik.Name = "Driver" .. side
				ik.Type = Enum.IKControlType.Position
				ik.ChainRoot = arm
				ik.EndEffector = hand
				ik.Target = targets[i]
				ik.SmoothTime = 0.08
				ik.Parent = h
				table.insert(controls, ik)
			end
		end
	end)
end
return Rig
