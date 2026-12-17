local storage = game:GetService("ReplicatedStorage")
local player = game:GetService("Players").LocalPlayer
local Core = require(storage.Shared.Physics.Core)

local function mount(remote)
	local gui = Instance.new("ScreenGui")
	gui.Name = "PhysicsLab"
	gui.ResetOnSpawn = false
	local function row(i, label)
		local button = Instance.new("TextButton")
		button.Size = UDim2.fromOffset(148, 44)
		button.Position = UDim2.new(0, 8, 0, 6 + 46 * i)
		button.BackgroundColor3 = Color3.fromRGB(25, 32, 40)
		button.TextColor3 = Color3.new(1, 1, 1)
		button.TextSize = 15
		button.Text = label
		button.Parent = gui
		return button
	end
	local entry = row(0, "Physics Lab")
	local buttons = {}
	local stats = row(0, "arcade-v1")
	stats.AutoButtonColor = false
	for i, action in { "Otro", "Potencia", "Reiniciar", "Ciudad" } do
		local button = row(i, action)
		button.Activated:Connect(function()
			remote:FireServer(action)
		end)
		table.insert(buttons, button)
	end
	entry.Activated:Connect(function()
		remote:FireServer("Entrar")
	end)
	local function refresh()
		gui.Enabled = player:GetAttribute("SkyDev") == true
		local inside = player:GetAttribute("InPhysicsLab") == true
		entry.Visible = not inside
		stats.Visible = inside
		for _, button in buttons do
			button.Visible = inside
		end
	end
	for _, key in { "SkyDev", "InPhysicsLab" } do
		player:GetAttributeChangedSignal(key):Connect(refresh)
	end
	refresh()
	gui.Parent = player:WaitForChild("PlayerGui")
	remote.OnClientEvent:Connect(function(message)
		local target = if entry.Visible then entry else buttons[4]
		local label = if target == entry then "Physics Lab" else "Ciudad"
		target.Text = message
		task.delay(1.5, function()
			target.Text = label
		end)
	end)
	local peak = 0
	local previous
	local function sample()
		if not stats.Visible then
			return
		end
		local character = player.Character
		local human = character and character:FindFirstChildOfClass("Humanoid")
		local seat = human and human.SeatPart
		if seat ~= previous then
			previous = seat
			peak = 0
		end
		local speed = if seat then Core.kmh(seat.AssemblyLinearVelocity.Magnitude) else 0
		peak = math.max(peak, speed)
		stats.Text = ("%s\n%.0f km/h · máx %.0f"):format(
			player:GetAttribute("LabCar") or "arcade-v1",
			speed,
			peak
		)
		task.delay(0.2, sample)
	end
	stats:GetPropertyChangedSignal("Visible"):Connect(function()
		if stats.Visible then
			sample()
		end
	end)
	sample()
end
local function start()
	local remote = storage:FindFirstChild("PhysicsLab")
	if remote then
		mount(remote)
	else
		local connection
		connection = storage.ChildAdded:Connect(function(child)
			if child.Name == "PhysicsLab" then
				connection:Disconnect()
				mount(child)
			end
		end)
	end
end
return { start = start }
