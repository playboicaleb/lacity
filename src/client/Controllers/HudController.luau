--!strict
-- HUD de calle (distribución de los juegos de mundo abierto, con piezas propias):
-- arriba a la derecha banco y efectivo, estrellas de búsqueda y los botones de admin;
-- abajo a la izquierda el minimapa cuando vas en coche; los avisos abajo en el centro.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Shared = ReplicatedStorage.Shared
local Core = require(Shared.Physics.Core)

local Net = require(Shared.Net)
local CarMenu = require(script.Parent.CarMenuController)

local player = Players.LocalPlayer

local HudController = {}

local WHITE = Color3.fromRGB(245, 245, 245)
local CASH = Color3.fromRGB(114, 204, 114)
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
	b.Size = UDim2.new(0, 150, 0, 24)
	b.BackgroundColor3 = Color3.new(0, 0, 0)
	b.BackgroundTransparency = 0.45
	b.BorderSizePixel = 0
	b.AutoButtonColor = true
	b.Font = Enum.Font.GothamBold
	b.TextSize = 12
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

-- Minimapa: un ViewportFrame con las calles en 3D vistas desde arriba. El ViewportFrame recorta
-- siempre a su caja (un CanvasGroup no lo hace en todos los móviles).
local MAP_W, MAP_H = 150, 92
local HEIGHT = 1400 -- altura de la cámara del minimapa (studs)

local function buildMiniMap(gui: ScreenGui): (ViewportFrame, Camera, TextLabel)
	local view = Instance.new("ViewportFrame")
	view.Name = "MiniMap"
	view.AnchorPoint = Vector2.new(0, 1)
	view.Position = UDim2.new(0, 16, 1, -16)
	view.Size = UDim2.fromOffset(MAP_W, MAP_H)
	view.BackgroundColor3 = Color3.fromRGB(120, 128, 134)
	view.BackgroundTransparency = 0.25
	view.BorderSizePixel = 0
	view.Ambient = Color3.new(1, 1, 1)
	view.LightColor = Color3.new(1, 1, 1)
	view.LightDirection = Vector3.new(0, -1, 0)
	view.Visible = false
	view.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = view
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(235, 235, 235)
	stroke.Thickness = 1.5
	stroke.Transparency = 0.4
	stroke.Parent = view
	local camera = Instance.new("Camera")
	camera.FieldOfView = 20
	camera.Parent = view
	view.CurrentCamera = camera
	-- el jugador: flecha blanca en un círculo oscuro, abajo en el centro
	local me = Instance.new("Frame")
	me.AnchorPoint = Vector2.new(0.5, 0.5)
	me.Position = UDim2.new(0.5, 0, 0.72, 0)
	me.Size = UDim2.fromOffset(14, 14)
	me.BackgroundColor3 = Color3.fromRGB(30, 30, 34)
	me.ZIndex = 3
	me.Parent = view
	local meCorner = Instance.new("UICorner")
	meCorner.CornerRadius = UDim.new(1, 0)
	meCorner.Parent = me
	local arrow = Instance.new("TextLabel")
	arrow.BackgroundTransparency = 1
	arrow.Size = UDim2.fromScale(1, 1)
	arrow.Font = Enum.Font.GothamBlack
	arrow.Text = "▲"
	arrow.TextSize = 8
	arrow.TextColor3 = WHITE
	arrow.ZIndex = 4
	arrow.Parent = me
	-- distancia al destino, arriba a la izquierda
	local dist = Instance.new("TextLabel")
	dist.BackgroundTransparency = 1
	dist.Position = UDim2.fromOffset(8, 4)
	dist.Size = UDim2.fromOffset(120, 16)
	dist.Font = Enum.Font.GothamBold
	dist.TextSize = 11
	dist.TextColor3 = WHITE
	dist.TextStrokeTransparency = 0.5
	dist.TextXAlignment = Enum.TextXAlignment.Left
	dist.ZIndex = 4
	dist.Text = ""
	dist.Parent = view
	return view, camera, dist
end

local function flat(parent: Instance, a: Vector3, b: Vector3, width: number, color: Color3): Part
	local len = (b - a).Magnitude
	local part = Instance.new("Part")
	part.Anchored = true
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = Vector3.new(width, 0.2, len + width)
	part.CFrame = CFrame.lookAt((a + b) / 2, b)
	part.Parent = parent
	return part
end

local function drawRoads(view: ViewportFrame)
	local data = ReplicatedStorage:WaitForChild("MiniMap", 120)
	if not data or not data:IsA("StringValue") then
		return
	end
	local color = Color3.fromRGB(236, 236, 236)
	local layer: Model? = nil
	local function draw()
		-- se redibuja si el servidor cambia de trazado (prueba de la reforma de calles)
		if layer then
			layer:Destroy()
		end
		local roads = Instance.new("Model")
		roads.Name = "Roads"
		for line in data.Value:gmatch("[^;]+") do
			local x1, z1, x2, z2, w = line:match("(-?[%d.]+),(-?[%d.]+),(-?[%d.]+),(-?[%d.]+),([%d.]+)")
			if x1 then
				local a = Vector3.new(tonumber(x1) :: number, 0, tonumber(z1) :: number)
				local b = Vector3.new(tonumber(x2) :: number, 0, tonumber(z2) :: number)
				if (b - a).Magnitude > 0.5 then
					flat(roads, a, b, math.max(10, (tonumber(w) :: number) * 1.2), color)
				end
			end
		end
		roads.Parent = view
		layer = roads
	end
	draw()
	data:GetPropertyChangedSignal("Value"):Connect(draw)
end

function HudController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true -- arriba del todo, como en los juegos de calle
	gui.Parent = player:WaitForChild("PlayerGui")

	-- columna de la derecha: banco, efectivo, estrellas y botones de admin
	local column = Instance.new("Frame")
	column.Name = "Column"
	column.BackgroundTransparency = 1
	column.AnchorPoint = Vector2.new(1, 0)
	column.Position = UDim2.new(1, -16, 0, 6)
	column.Size = UDim2.fromOffset(200, 300)
	column.Parent = gui
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.HorizontalAlignment = Enum.HorizontalAlignment.Right
	list.Parent = column

	local stars = text(column, "Stars", 16, WHITE)
	stars.LayoutOrder = 1
	local bank = text(column, "Bank", 16, WHITE)
	bank.LayoutOrder = 2
	local cash = text(column, "Cash", 19, CASH)
	cash.LayoutOrder = 3
	local gap = Instance.new("Frame")
	gap.BackgroundTransparency = 1
	gap.Size = UDim2.fromOffset(1, 2)
	gap.LayoutOrder = 4
	gap.Parent = column

	local carButton = button(column, "CarButton", "Generar coche")
	carButton.LayoutOrder = 5
	carButton.Activated:Connect(CarMenu.toggle)
	local taxi = button(column, "TaxiButton", "Trabajo: taxi")
	taxi.LayoutOrder = 6
	taxi.Activated:Connect(function()
		Net.get("JobStart"):FireServer("Taxi")
	end)

	local function refresh()
		local m = player:GetAttribute("Money")
		local b = player:GetAttribute("Bank")
		cash.Text = if typeof(m) == "number" then money(m) else "..."
		bank.Text = money(if typeof(b) == "number" then b else 0)
		local w = player:GetAttribute("Wanted")
		local n = if typeof(w) == "number" then math.clamp(math.floor(w), 0, 5) else 0
		-- las estrellas solo salen cuando te busca la policía
		stars.Text = string.rep("★", n) .. string.rep("☆", 5 - n)
		stars.Visible = n > 0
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
	local view, camera, dist = buildMiniMap(gui)
	task.spawn(drawRoads, view)
	local routeColor = Color3.fromRGB(255, 72, 170)
	local route: Part? = nil
	local pin = Instance.new("Part") -- destino del trabajo
	pin.Anchored = true
	pin.Shape = Enum.PartType.Cylinder
	pin.Size = Vector3.new(1, 34, 34)
	pin.CFrame = CFrame.Angles(0, 0, math.pi / 2)
	pin.Color = routeColor
	pin.Material = Enum.Material.SmoothPlastic

	local target: Vector3? = nil
	local reward = 0
	Net.get("JobUpdate").OnClientEvent:Connect(function(state)
		target = if state.active then state.target else nil
		reward = state.reward or 0
		status.Visible = target ~= nil
		taxi.Visible = target == nil
		if target then
			pin.CFrame = CFrame.new(target.X, 1, target.Z) * CFrame.Angles(0, 0, math.pi / 2)
			pin.Parent = view
		else
			pin.Parent = nil
			dist.Text = ""
		end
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
		view.Visible = inCar
		if root and inCar then
			local p = Vector3.new(root.Position.X, 0, root.Position.Z)
			local look = workspace.CurrentCamera.CFrame.LookVector
			local heading = Vector3.new(look.X, 0, look.Z)
			heading = if heading.Magnitude > 0.01 then heading.Unit else Vector3.new(0, 0, -1)
			-- el jugador queda abajo: el centro de la vista va un poco por delante
			local center = p + heading * (HEIGHT * 0.075)
			camera.CFrame = CFrame.lookAt(center + Vector3.new(0, HEIGHT, 0), center, heading)
			if target then
				-- ruta rosa en línea recta hasta el destino y la distancia, como en un GPS
				local t = Vector3.new(target.X, 0, target.Z)
				local len = math.max(1, (t - p).Magnitude)
				route = route or flat(view, p, t, 14, routeColor)
				local r = route :: Part
				r.Size = Vector3.new(14, 0.3, len)
				r.CFrame = CFrame.lookAt((p + t) / 2 + Vector3.new(0, 0.5, 0), t + Vector3.new(0, 0.5, 0))
				dist.Text = ("%d m"):format(math.floor(Core.meters((t - p).Magnitude)))
			elseif route then
				route:Destroy()
				route = nil
			end
		end
		if not target or not root then
			return
		end
		local offset = root.Position - target
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
		status.Text = ("Destino a %d m  ·  %s"):format(math.floor(Core.meters(distance)), money(reward))
		if distance < 20 and os.clock() - lastArrive > 1 then
			lastArrive = os.clock()
			Net.get("JobArrive"):FireServer()
		end
	end)
end

return HudController
