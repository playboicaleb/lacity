local storage = game:GetService("ReplicatedStorage")
local player = game:GetService("Players").LocalPlayer
local Core = require(storage.Shared.Physics.Core)

local function mount(remote)
	local gui = Instance.new("ScreenGui")
	gui.Name = "PhysicsLab"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 12
	local function button(label, x, y, width)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(width, 44)
		b.Position = UDim2.fromOffset(6 + x, 4 + y)
		b.BackgroundColor3 = Color3.fromRGB(25, 32, 40)
		b.BackgroundTransparency = 0.12
		b.TextColor3 = Color3.new(1, 1, 1)
		b.TextSize = 14
		b.Text = label
		b.Parent = gui
		return b
	end
	local main = button("Physics Lab", 0, 0, 192)
	local street = button("Motor", 100, 0, 134)
	street.Activated:Connect(function()
		remote:FireServer("MotorCiudad")
	end)
	local buttons = {}
	local open = false
	local previous, peak = nil, 0
	local message
	local function refresh()
		local inside = player:GetAttribute("InPhysicsLab")
		gui.Enabled = player:GetAttribute("SkyDev") == true
		for _, b in buttons do
			b.Visible = inside == true and open
		end
		local engine = player:GetAttribute("LabEngine")
		buttons.Motor.Text = if engine == "open-tire"
			then "Open · rueda"
			elseif engine == "raycer" then "Motor · Raycer"
			else "Motor · Arcade"
		buttons.Personaje.Text = if player:GetAttribute("LabMotion") then "R15 · nuevo" else "R15 · actual"
		street.Visible = not inside and not message
		street.Text = "Motor · " .. (player:GetAttribute("StreetEngine") or "…")
		main.Size = UDim2.fromOffset(if inside or message then 234 else 96, 44)
		if not inside then
			main.Text = message or "Physics Lab"
		end
	end
	for i, action in { "Motor", "Personaje", "Otro", "Potencia", "Caída", "Impacto", "Reiniciar", "Ciudad" } do
		local b = button(action, (i - 1) % 2 * 118, 46 * math.ceil(i / 2), 116)
		buttons[action] = b
		b.Activated:Connect(function()
			remote:FireServer(action)
		end)
	end
	main.Activated:Connect(function()
		if player:GetAttribute("InPhysicsLab") then
			open = not open
			refresh()
		else
			open = true
			remote:FireServer("Entrar")
		end
	end)
	remote.OnClientEvent:Connect(function(text)
		message = text
		refresh()
		task.delay(1.6, function()
			message = nil
			refresh()
		end)
	end)
	local function sample()
		if not player:GetAttribute("InPhysicsLab") then
			return
		end
		local character = player.Character
		local h = character and character:FindFirstChildOfClass("Humanoid")
		local seat = h and h.SeatPart
		if seat ~= previous then
			previous = seat
			peak = 0
			if seat then
				open = false
				refresh()
			end
		end
		local speed = if seat then Core.kmh(seat.AssemblyLinearVelocity.Magnitude) else 0
		peak = math.max(peak, speed)
		main.Text = message
			or ("☰ %s · %s\n%.0f km/h · máx %.0f"):format(
				player:GetAttribute("LabEngine") or "",
				player:GetAttribute("LabCar") or "",
				speed,
				peak
			)
		task.delay(0.2, sample)
	end
	for _, key in { "SkyDev", "LabMotion", "LabEngine", "StreetEngine" } do
		player:GetAttributeChangedSignal(key):Connect(refresh)
	end
	player:GetAttributeChangedSignal("InPhysicsLab"):Connect(function()
		refresh()
		sample()
	end)
	refresh()
	sample()
	gui.Parent = player:WaitForChild("PlayerGui")
end

local function start()
	task.spawn(function()
		while not player:GetAttribute("SkyDev") do
			player:GetAttributeChangedSignal("SkyDev"):Wait()
		end
		local remote = storage:WaitForChild("PhysicsLab", 30)
		if remote then
			require(script.Parent.LabMotion).bind(player)
			mount(remote)
		end
	end)
end
return { start = start }
