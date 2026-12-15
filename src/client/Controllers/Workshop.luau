--!strict
-- Calibración local de cabinas en Studio. Los cambios se pierden al regenerar.
local player = game:GetService("Players").LocalPlayer
local input = game:GetService("UserInputService")
local Workshop = {}

local function current(): Attachment?
	local character = player.Character
	local human = character and character:FindFirstChildOfClass("Humanoid")
	local seat = human and human.SeatPart
	local eye = seat and seat:FindFirstChild("DriverEye")
	if eye and eye:IsA("Attachment") then
		return eye
	end
	return nil
end

function Workshop.start()
	local screen = Instance.new("ScreenGui")
	screen.Name = "Taller01"
	screen.ResetOnSpawn = false
	screen.Enabled = false
	screen.DisplayOrder = 50
	screen.Parent = player:WaitForChild("PlayerGui")
	local panel = Instance.new("Frame")
	panel.Position = UDim2.fromOffset(16, 58)
	panel.Size = UDim2.fromOffset(306, 186)
	panel.BackgroundColor3 = Color3.fromRGB(11, 33, 34)
	panel.BackgroundTransparency = 0.08
	panel.BorderSizePixel = 0
	panel.Parent = screen
	local readout = Instance.new("TextLabel")
	readout.Size = UDim2.fromOffset(288, 118)
	readout.Position = UDim2.fromOffset(12, 2)
	readout.TextXAlignment = Enum.TextXAlignment.Left
	readout.TextColor3 = Color3.fromRGB(245, 233, 209)
	readout.Font = Enum.Font.Code
	readout.TextSize = 14
	readout.BackgroundTransparency = 1
	readout.Text = ""
	readout.Parent = panel
	for i, label in { "Izq.", "Der.", "Bajar", "Subir", "Atrás", "Frente" } do
		local button = Instance.new("TextButton")
		button.Text = label
		button.Font = Enum.Font.GothamMedium
		button.TextSize = 12
		button.Position = UDim2.fromOffset(9 + (i - 1) * 48, 124)
		button.Size = UDim2.fromOffset(46, 44)
		button.BackgroundColor3 = Color3.fromRGB(42, 85, 80)
		button.TextColor3 = Color3.new(1, 1, 1)
		button.BorderSizePixel = 0
		button.Parent = panel
		local step = ({
			-Vector3.xAxis,
			Vector3.xAxis,
			-Vector3.yAxis,
			Vector3.yAxis,
			Vector3.zAxis,
			-Vector3.zAxis,
		})[i] * 0.05
		button.Activated:Connect(function()
			local eye = current()
			if eye then
				eye.Position += step
			end
		end)
	end
	input.InputBegan:Connect(function(key, processed)
		if not processed and key.KeyCode == Enum.KeyCode.F7 then
			screen.Enabled = not screen.Enabled
		end
	end)
	task.spawn(function()
		while screen.Parent do
			task.wait(0.15)
			if not screen.Enabled then
				continue
			end
			local eye = current()
			local seat = eye and eye.Parent
			local car = seat and seat.Parent
			if not (eye and seat and seat:IsA("VehicleSeat") and car) then
				readout.Text = "TALLER 01    /    F7 cerrar\nSube a un vehículo del menú."
				continue
			end
			local p = eye.Position
			local character = player.Character
			local head = character and character:FindFirstChild("Head")
			local offset = if head and head:IsA("BasePart")
				then (eye.WorldPosition - head.Position).Magnitude
				else 0
			readout.Text = string.format(
				"TALLER 01   /   %s   /   F7\n%s   ·   %d studs/s\nIntegridad %d   ·   frente %d  atrás %d\nIzq. %d   ·   der. %d\nOjo XYZ   %.2f  %.2f  %.2f\nDistancia al centro de cabeza %.2f",
				car:GetAttribute("CarModel") or "?",
				if car:FindFirstChild("Body") then "Carrocería" else "Sin modelo",
				seat.AssemblyLinearVelocity.Magnitude,
				car:GetAttribute("Integrity") or 100,
				car:GetAttribute("DamageFront") or 0,
				car:GetAttribute("DamageRear") or 0,
				car:GetAttribute("DamageLeft") or 0,
				car:GetAttribute("DamageRight") or 0,
				p.X,
				p.Y,
				p.Z,
				offset
			)
		end
	end)
end
return Workshop
