--!strict
-- HUD mínimo: dinero, botón de trabajo de taxi y aviso de destino.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Shared = game:GetService("ReplicatedStorage").Shared

local Economy = require(Shared.Config.Economy)
local Net = require(Shared.Net)

local player = Players.LocalPlayer

local HudController = {}

local function label(parent: Instance, name: string, position: UDim2, size: UDim2): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Position = position
	l.Size = size
	l.BackgroundTransparency = 0.35
	l.BackgroundColor3 = Color3.fromRGB(20, 20, 30)
	l.TextColor3 = Color3.fromRGB(255, 214, 140)
	l.Font = Enum.Font.GothamBold
	l.TextScaled = true
	l.Parent = parent
	return l
end

function HudController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local money = label(gui, "Money", UDim2.new(1, -230, 0, 20), UDim2.fromOffset(210, 40))
	local status = label(gui, "Status", UDim2.new(0.5, -200, 0, 20), UDim2.fromOffset(400, 36))
	status.Visible = false

	local taxi = Instance.new("TextButton")
	taxi.Name = "TaxiButton"
	taxi.Position = UDim2.new(1, -230, 0, 70)
	taxi.Size = UDim2.fromOffset(210, 40)
	taxi.Text = "Trabajar de taxi"
	taxi.Font = Enum.Font.GothamBold
	taxi.TextScaled = true
	taxi.Parent = gui

	local carButton = Instance.new("TextButton")
	carButton.Name = "CarButton"
	carButton.Position = UDim2.new(1, -230, 0, 120)
	carButton.Size = UDim2.fromOffset(210, 40)
	carButton.Text = "Pedir coche"
	carButton.Font = Enum.Font.GothamBold
	carButton.TextScaled = true
	carButton.Parent = gui
	carButton.Activated:Connect(function()
		Net.get("CarSpawn"):FireServer()
	end)

	local function refreshMoney()
		local value = player:GetAttribute("Money")
		money.Text = if typeof(value) == "number"
			then ("%d %s"):format(value, Economy.CurrencyName)
			else "Cargando..."
	end
	player:GetAttributeChangedSignal("Money"):Connect(refreshMoney)
	refreshMoney()

	taxi.Activated:Connect(function()
		Net.get("JobStart"):FireServer("Taxi")
	end)

	local target: Vector3? = nil
	local reward = 0
	Net.get("JobUpdate").OnClientEvent:Connect(function(state)
		target = if state.active then state.target else nil
		reward = state.reward or 0
		status.Visible = target ~= nil
		taxi.Visible = target == nil
	end)

	Net.get("Notify").OnClientEvent:Connect(function(message: string)
		status.Text = message
		status.Visible = true
		task.delay(3, function()
			if not target then
				status.Visible = false
			end
		end)
	end)

	-- Muestra la distancia y avisa al servidor al llegar (el servidor vuelve a comprobarlo).
	local lastArrive = 0
	RunService.Heartbeat:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not target or not root then
			return
		end
		local offset = root.Position - target
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
		status.Text = ("Destino a %d m · %d %s"):format(math.floor(distance), reward, Economy.CurrencyName)
		if distance < 20 and os.clock() - lastArrive > 1 then
			lastArrive = os.clock()
			Net.get("JobArrive"):FireServer()
		end
	end)
end

return HudController
