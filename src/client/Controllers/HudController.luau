--!strict
-- HUD de calle (distribución de los juegos de mundo abierto, con piezas propias):
-- arriba a la derecha banco y efectivo, estrellas de búsqueda y los botones de admin;
-- abajo a la izquierda el minimapa cuando vas en coche; los avisos abajo en el centro.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage.Shared

local Net = require(Shared.Net)

local player = Players.LocalPlayer

local HudController = {}

local WHITE = Color3.fromRGB(245, 245, 245)
local CASH = Color3.fromRGB(114, 204, 114)
local DIM = Color3.fromRGB(150, 150, 150)
local FONT = Enum.Font.GothamBlack

local function money(n: number): string
	local s = tostring(math.floor(math.abs(n)))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return (if n < 0 then "-$" else "$") .. out
end

-- texto con contorno negro (se lee sobre cualquier fondo, como en los juegos de calle)
local function text(parent: Instance, name: string, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.TextSize = size
	l.TextColor3 = color
	l.TextStrokeTransparency = 0.3
	l.TextXAlignment = Enum.TextXAlignment.Right
	l.Size = UDim2.new(1, 0, 0, size + 4)
	l.Parent = parent
	return l
end

local function button(parent: Instance, name: string, caption: string): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = UDim2.new(1, 0, 0, 30)
	b.BackgroundColor3 = Color3.new(0, 0, 0)
	b.BackgroundTransparency = 0.45
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = WHITE
	b.TextXAlignment = Enum.TextXAlignment.Right
	b.Text = caption:upper() .. "  "
	local bar = Instance.new("Frame") -- franja de color a la izquierda
	bar.Size = UDim2.new(0, 3, 1, 0)
	bar.BackgroundColor3 = CASH
	bar.BorderSizePixel = 0
	bar.Parent = b
	b.Parent = parent
	return b
end

local function buildMiniMap(gui: ScreenGui): (CanvasGroup, Frame, Frame)
	local box = Instance.new("CanvasGroup") -- recorta también lo que gira
	box.Name = "MiniMap"
	box.AnchorPoint = Vector2.new(0, 1)
	box.Position = UDim2.new(0, 16, 1, -16)
	box.Size = UDim2.fromOffset(230, 150)
	box.BackgroundColor3 = Color3.fromRGB(38, 52, 44)
	box.BorderSizePixel = 0
	box.Visible = false
	box.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = box
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Thickness = 3
	stroke.Transparency = 0.3
	stroke.Parent = box
	-- pivot: punto del jugador (centro del minimapa); gira con la cámara
	local pivot = Instance.new("Frame")
	pivot.Name = "Pivot"
	pivot.BackgroundTransparency = 1
	pivot.AnchorPoint = Vector2.new(0.5, 0.5)
	pivot.Position = UDim2.new(0.5, 0, 0.6, 0)
	pivot.Size = UDim2.fromOffset(0, 0)
	pivot.Parent = box
	local world = Instance.new("Frame")
	world.Name = "World"
	world.BackgroundTransparency = 1
	world.Size = UDim2.fromOffset(0, 0)
	world.Parent = pivot
	local arrow = Instance.new("TextLabel") -- el jugador siempre mira hacia arriba
	arrow.BackgroundTransparency = 1
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Position = UDim2.new(0.5, 0, 0.6, 0)
	arrow.Size = UDim2.fromOffset(18, 18)
	arrow.Font = Enum.Font.GothamBlack
	arrow.Text = "▲"
	arrow.TextSize = 16
	arrow.TextColor3 = WHITE
	arrow.TextStrokeTransparency = 0
	arrow.ZIndex = 5
	arrow.Parent = box
	return box, pivot, world
end

local SCALE = 0.22 -- píxeles del minimapa por stud

local function drawRoads(world: Frame)
	local data = ReplicatedStorage:WaitForChild("MiniMap", 120)
	if not data or not data:IsA("StringValue") then
		return
	end
	for line in data.Value:gmatch("[^;]+") do
		local x1, z1, x2, z2, w = line:match("(-?[%d.]+),(-?[%d.]+),(-?[%d.]+),(-?[%d.]+),([%d.]+)")
		if x1 then
			local ax, az, bx, bz =
				tonumber(x1) :: number, tonumber(z1) :: number, tonumber(x2) :: number, tonumber(z2) :: number
			local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
			local road = Instance.new("Frame")
			road.BorderSizePixel = 0
			road.BackgroundColor3 = Color3.fromRGB(196, 196, 190)
			road.AnchorPoint = Vector2.new(0.5, 0.5)
			road.Position = UDim2.fromOffset((ax + bx) / 2 * SCALE, (az + bz) / 2 * SCALE)
			road.Size = UDim2.fromOffset(len * SCALE + 2, math.max(3, (tonumber(w) :: number) * SCALE))
			road.Rotation = math.deg(math.atan2(bz - az, bx - ax))
			road.Parent = world
		end
	end
end

function HudController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- columna de la derecha: banco, efectivo, estrellas y botones de admin
	local column = Instance.new("Frame")
	column.Name = "Column"
	column.BackgroundTransparency = 1
	column.AnchorPoint = Vector2.new(1, 0)
	column.Position = UDim2.new(1, -16, 0, 8)
	column.Size = UDim2.fromOffset(200, 300)
	column.Parent = gui
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Right
	list.Parent = column

	local stars = text(column, "Stars", 22, DIM)
	stars.LayoutOrder = 1
	local bank = text(column, "Bank", 20, WHITE)
	bank.LayoutOrder = 2
	local cash = text(column, "Cash", 26, CASH)
	cash.LayoutOrder = 3
	local gap = Instance.new("Frame")
	gap.BackgroundTransparency = 1
	gap.Size = UDim2.fromOffset(1, 6)
	gap.LayoutOrder = 4
	gap.Parent = column

	local carButton = button(column, "CarButton", "Generar coche")
	carButton.LayoutOrder = 5
	carButton.Activated:Connect(function()
		Net.get("CarSpawn"):FireServer()
	end)
	local taxi = button(column, "TaxiButton", "Trabajo: taxi")
	taxi.LayoutOrder = 6
	taxi.Activated:Connect(function()
		Net.get("JobStart"):FireServer("Taxi")
	end)

	local function refresh()
		local m = player:GetAttribute("Money")
		local b = player:GetAttribute("Bank")
		cash.Text = if typeof(m) == "number" then money(m) else "..."
		bank.Text = "BANCO  " .. money(if typeof(b) == "number" then b else 0)
		local w = player:GetAttribute("Wanted")
		local n = if typeof(w) == "number" then math.clamp(math.floor(w), 0, 5) else 0
		stars.Text = string.rep("★", n) .. string.rep("☆", 5 - n)
		stars.TextColor3 = if n > 0 then WHITE else DIM
	end
	for _, a in { "Money", "Bank", "Wanted" } do
		player:GetAttributeChangedSignal(a):Connect(refresh)
	end
	refresh()

	-- avisos abajo en el centro, como subtítulos
	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.BackgroundTransparency = 1
	status.AnchorPoint = Vector2.new(0.5, 1)
	status.Position = UDim2.new(0.5, 0, 1, -24)
	status.Size = UDim2.fromOffset(520, 30)
	status.Font = Enum.Font.GothamBold
	status.TextSize = 20
	status.TextColor3 = WHITE
	status.TextStrokeTransparency = 0.2
	status.Visible = false
	status.Parent = gui

	-- minimapa: solo dentro de un coche
	local box, pivot, world = buildMiniMap(gui)
	task.spawn(drawRoads, world)
	local dot = Instance.new("Frame") -- destino del trabajo
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Size = UDim2.fromOffset(10, 10)
	dot.BackgroundColor3 = Color3.fromRGB(255, 214, 64)
	dot.BorderSizePixel = 0
	dot.ZIndex = 4
	dot.Visible = false
	dot.Parent = world
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(1, 0)
	dotCorner.Parent = dot

	local target: Vector3? = nil
	local reward = 0
	Net.get("JobUpdate").OnClientEvent:Connect(function(state)
		target = if state.active then state.target else nil
		reward = state.reward or 0
		status.Visible = target ~= nil
		taxi.Visible = target == nil
		if target then
			dot.Position = UDim2.fromOffset(target.X * SCALE, target.Z * SCALE)
		end
		dot.Visible = target ~= nil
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

	local lastArrive = 0
	RunService.RenderStepped:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local inCar = humanoid ~= nil and humanoid.SeatPart ~= nil and humanoid.SeatPart:IsA("VehicleSeat")
		box.Visible = inCar
		if root and inCar then
			local p = root.Position
			world.Position = UDim2.fromOffset(-p.X * SCALE, -p.Z * SCALE)
			local look = workspace.CurrentCamera.CFrame.LookVector
			pivot.Rotation = -90 - math.deg(math.atan2(look.Z, look.X))
		end
		if not target or not root then
			return
		end
		local offset = root.Position - target
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
		status.Text = ("Destino a %d m  ·  %s"):format(math.floor(distance / 2.9), money(reward))
		if distance < 20 and os.clock() - lastArrive > 1 then
			lastArrive = os.clock()
			Net.get("JobArrive"):FireServer()
		end
	end)
end

return HudController
