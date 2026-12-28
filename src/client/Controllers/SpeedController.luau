--!strict
-- Velocímetro simple (km/h) cuando vas en cualquier coche, y oculta los relojes del A-Chassis.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local SpeedController = {}

local Core = require(game:GetService("ReplicatedStorage").Shared.Physics.Core)
local HIDE = { "gauge", "speedo", "tach", "boost", "rpm", "gear", "psi" }

local function shouldHide(gui: GuiObject): boolean
	local name = gui.Name:lower()
	for _, word in HIDE do
		if name:find(word, 1, true) then
			return true
		end
	end
	return gui:IsA("TextButton") and gui.Text == "Controls"
end

local function hide(gui: Instance)
	if gui:IsA("GuiObject") and shouldHide(gui) then
		gui.Visible = false
		gui:GetPropertyChangedSignal("Visible"):Connect(function()
			if gui.Visible then
				gui.Visible = false
			end
		end)
	end
end

function SpeedController.start()
	local playerGui = player:WaitForChild("PlayerGui")
	playerGui.DescendantAdded:Connect(hide)
	for _, d in playerGui:GetDescendants() do
		hide(d)
	end
	-- para ajustar: lista en /console (Client) las interfaces que aparecen
	playerGui.ChildAdded:Connect(function(child)
		if child:IsA("ScreenGui") and child.Name ~= "Hud" and child.Name ~= "Speed" then
			local names = {}
			for _, c in child:GetChildren() do
				table.insert(names, c.Name)
			end
			print(("[Speed] Interfaz '%s': %s"):format(child.Name, table.concat(names, ", ")))
		end
	end)

	local gui = Instance.new("ScreenGui")
	gui.Name = "Speed"
	gui.ResetOnSpawn = false
	gui.Parent = playerGui
	local label = Instance.new("TextLabel")
	-- encima del minimapa (abajo a la izquierda; en el celular, encima del joystick)
	local UIS = game:GetService("UserInputService")
	local touch = UIS.TouchEnabled and not UIS.KeyboardEnabled
	label.AnchorPoint = Vector2.new(0, 1)
	label.Position = UDim2.new(0, 16, 1, if touch then -128 else -180)
	label.Size = UDim2.fromOffset(84, 22)
	label.BackgroundTransparency = 0.35
	label.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 14
	label.Visible = false
	label.Parent = gui
	if touch then
		-- en el celular, encima del minimapa (columna del joystick)
		label.Size = UDim2.fromOffset(78, 22)
		label.TextSize = 13
		require(script.Parent.TouchHud).nextToMiniMap(label, "encima")
	end
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = label

	RunService.RenderStepped:Connect(function()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		if seat and seat:IsA("VehicleSeat") then
			local kmh = Core.kmh(seat.AssemblyLinearVelocity.Magnitude)
			label.Text = ("%d km/h"):format(math.floor(kmh + 0.5))
			label.Visible = true
		else
			label.Visible = false
		end
	end)
end

return SpeedController
