--!strict
local Rig = {}

-- Cambiar la unión de este asiento, nunca las escalas globales del avatar.
local HAIR = 0.3 -- hueco fijo para pelo o gorra sobre la cabeza R15 estándar
function Rig.fit(seat: Seat | VehicleSeat, roof: number)
	local function fit()
		local h = seat.Occupant
		local weld = seat:FindFirstChild("SeatWeld")
		local char = h and h.Parent
		if
			not char
			or not h
			or not weld
			or not weld:IsA("Weld")
			or weld.Part0 ~= seat
			or weld.Part1 ~= h.RootPart
		then
			return
		end
		local head = char:FindFirstChild("Head")
		if not head or not head:IsA("BasePart") or weld:GetAttribute("Fitted") then
			return
		end
		local function top(part: BasePart): number
			local rel = seat.CFrame:ToObjectSpace(part.CFrame)
			return rel.Y
				+ 0.5
					* (math.abs(rel.RightVector.Y) * part.Size.X + math.abs(rel.UpVector.Y) * part.Size.Y + math.abs(
						rel.LookVector.Y
					) * part.Size.Z)
		end
		-- Avatar único R15 estándar (AGENTS.md, regla 11): la cabeza mide lo mismo en todos; el
		-- pelo y los sombreros de cada uno no cuentan, se reserva un hueco fijo para ellos.
		local crown = top(head) + HAIR
		local correction = math.clamp(crown + 0.16 - roof, 0, 1.35)
		weld:SetAttribute("Fitted", true)
		weld.C0 = CFrame.new(0, -correction, 0) * weld.C0
		seat:SetAttribute("SeatDrop", correction)
	end
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		if seat.Occupant then
			task.delay(0.32, fit)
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
		for i, side in { "Left", "Right" } do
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
