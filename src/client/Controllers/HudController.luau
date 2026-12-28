--!strict
-- HUD de calle (distribución de los juegos de mundo abierto, con piezas propias):
-- arriba a la derecha banco y efectivo, estrellas de búsqueda y los botones de admin;
-- abajo a la izquierda el minimapa cuando vas en coche; los avisos abajo en el centro.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage.Shared
local Core = require(Shared.Physics.Core)

local Net = require(Shared.Net)
local CarMenu = require(script.Parent.CarMenuController)
local Mapa = require(script.Parent.MapaController)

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

-- Minimapa: un ViewportFrame con el mapa (suelo, calles, edificios) visto desde arriba; gira con
-- la cámara. El ViewportFrame recorta siempre a su caja (un CanvasGroup no lo hace en todos los
-- móviles). Tocarlo (o M) abre el mapa completo (MapaController). Estilo propio de La City:
-- rectángulo redondeado con borde de aurora que se mueve, placa «LA CITY» y el jugador en el centro.
-- Abajo a la izquierda (más grande en PC). Sin «N» (Caleb, 2026-12-28).
local TOUCH = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local MAP_W, MAP_H = if TOUCH then 170 else 270, if TOUCH then 104 else 156
local HEIGHT = 3200 -- altura de la cámara (studs del mapa): ~1.100 studs de alto a la vista
-- El mapa va diminuto en el visor (ver MapaController). Con la cámara lejos (0,01 × 3200 = 32 studs)
-- el iPhone ya no distinguía las capas y el suelo desaparecía (Caleb 2026-12-28: todo azul entre
-- calles): la precisión de profundidad cae con la distancia al cuadrado. Cámara a ~10 studs.
local MINI_SCALE, MINI_GAP = 0.003, 0.002
local MINI_FOV = 20

local function buildMiniMap(gui: ScreenGui): (ViewportFrame, Camera, TextLabel, TextLabel)
	local view = Instance.new("ViewportFrame")
	view.Name = "MiniMap"
	-- abajo a la izquierda en PC y en el móvil (Caleb, 2026-12-28). En el móvil tocarlo abre el mapa
	-- (en PC es Active; en el celular no, para que el joystick funcione encima)
	view.AnchorPoint = Vector2.new(0, 1)
	view.Position = UDim2.new(0, 16, 1, -16)
	view.Size = UDim2.fromOffset(MAP_W, MAP_H)
	view.BackgroundColor3 = Mapa.COLORS.water
	view.BackgroundTransparency = 0.05
	view.BorderSizePixel = 0
	view.Ambient = Color3.new(1, 1, 1)
	view.LightColor = Color3.new(0, 0, 0)
	-- En el celular el minimapa queda donde siempre (abajo a la izquierda) pero NO se queda con los
	-- toques: el joystick funciona encima de él (Caleb, 2026-12-28). El mapa se abre con la placa.
	view.Active = not TOUCH
	view.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = view
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 3
	stroke.Parent = view
	Mapa.aurora(stroke)
	local camera = Instance.new("Camera")
	camera.FieldOfView = MINI_FOV
	camera.Parent = view
	view.CurrentCamera = camera
	-- el jugador: flecha blanca en un círculo oscuro, abajo en el centro
	local me = Instance.new("Frame")
	me.AnchorPoint = Vector2.new(0.5, 0.5)
	me.Position = UDim2.fromScale(0.5, 0.5)
	me.Size = UDim2.fromOffset(18, 18)
	me.BackgroundColor3 = Mapa.COLORS.panel
	me.ZIndex = 3
	me.Parent = view
	local meCorner = Instance.new("UICorner")
	meCorner.CornerRadius = UDim.new(1, 0)
	meCorner.Parent = me
	local meStroke = Instance.new("UIStroke")
	meStroke.Color = WHITE
	meStroke.Thickness = 1.5
	meStroke.Parent = me
	local arrow = Instance.new("TextLabel")
	arrow.Name = "Arrow"
	arrow.BackgroundTransparency = 1
	arrow.Size = UDim2.fromScale(1, 1)
	arrow.Font = Enum.Font.GothamBlack
	arrow.Text = "▲"
	arrow.TextSize = 9
	arrow.TextColor3 = Mapa.COLORS.accent
	arrow.ZIndex = 4
	arrow.Parent = me
	-- distancia al destino, arriba a la izquierda
	local dist = Instance.new("TextLabel")
	dist.BackgroundTransparency = 1
	dist.Position = UDim2.fromOffset(10, 6)
	dist.Size = UDim2.fromOffset(120, 16)
	dist.Font = Enum.Font.GothamBold
	dist.TextSize = 12
	dist.TextColor3 = WHITE
	dist.TextStrokeTransparency = 0.3
	dist.TextXAlignment = Enum.TextXAlignment.Left
	-- placa «LA CITY» abajo a la derecha
	local tag = Instance.new("TextLabel")
	tag.AnchorPoint = Vector2.new(1, 1)
	tag.Position = UDim2.new(1, -8, 1, -6)
	tag.Size = UDim2.fromOffset(if TOUCH then 46 else 58, if TOUCH then 14 else 16)
	tag.BackgroundColor3 = Mapa.COLORS.panel
	tag.BackgroundTransparency = 0.15
	tag.Font = Enum.Font.FredokaOne
	tag.TextSize = if TOUCH then 9 else 11
	tag.TextColor3 = Mapa.COLORS.accent
	tag.Text = "LA CITY"
	tag.ZIndex = 4
	tag.Parent = view
	local tagCorner = Instance.new("UICorner")
	tagCorner.CornerRadius = UDim.new(1, 0)
	tagCorner.Parent = tag
	dist.ZIndex = 4
	dist.Text = ""
	dist.Parent = view
	return view, camera, dist, arrow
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
	-- trabajo de taxi quitado (Caleb, 2026-12-27): JobService sigue en el código pero no arranca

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

	-- minimapa (siempre a la vista; tocarlo abre el mapa completo)
	local view, camera, dist, arrow = buildMiniMap(gui)
	local world = Instance.new("Model")
	world.Name = "Mundo"
	world.Parent = view
	local routeLayer = Instance.new("Model")
	routeLayer.Name = "Ruta"
	routeLayer.Parent = view
	Mapa.onData(function()
		view.BackgroundColor3 = Mapa.COLORS.water -- cambia con el día y la noche
		Mapa.fill(world, MINI_SCALE, MINI_GAP, 20)
	end)
	local pin = Instance.new("Part") -- destino
	pin.Anchored = true
	pin.CanCollide = false
	pin.CanQuery = false
	pin.Shape = Enum.PartType.Cylinder
	pin.Material = Enum.Material.SmoothPlastic
	pin.Color = Mapa.COLORS.route
	pin.Size = Vector3.new(MINI_GAP / 2, 70 * MINI_SCALE, 70 * MINI_SCALE)
	Mapa.onRoute(function()
		Mapa.drawRoute(routeLayer, MINI_SCALE, MINI_GAP, 30)
		local _, _, wp = Mapa.getRoute()
		if wp then
			pin.CFrame = CFrame.new(wp.X * MINI_SCALE, 4 * MINI_GAP, wp.Y * MINI_SCALE)
				* CFrame.Angles(0, 0, math.pi / 2)
			pin.Color = Mapa.COLORS.route
			pin.Parent = view
		else
			pin.Parent = nil
		end
	end)
	if TOUCH then
		-- en el celular el mapa completo se abre tocando la placa «LA CITY» (el resto es del joystick)
		local abrir = Instance.new("TextButton")
		abrir.Text = ""
		abrir.BackgroundTransparency = 1
		abrir.AnchorPoint = Vector2.new(1, 1)
		abrir.Position = UDim2.new(1, 0, 1, 0)
		abrir.Size = UDim2.fromOffset(64, 30)
		abrir.ZIndex = 5
		abrir.Parent = view
		abrir.Activated:Connect(function()
			Mapa.open()
		end)
	else
		view.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				Mapa.open()
			end
		end)
	end

	-- destino de un trabajo (el taxi está quitado, pero el aviso sigue sirviendo): va al GPS
	local target: Vector3? = nil
	local reward = 0
	Net.get("JobUpdate").OnClientEvent:Connect(function(state)
		target = if state.active then state.target else nil
		reward = state.reward or 0
		status.Visible = target ~= nil
		if target then
			Mapa.setWaypoint(target.X, target.Z)
		else
			Mapa.clearWaypoint()
		end
	end)

	local function notify(message: string)
		status.Text = message
		status.Visible = true
		task.delay(3, function()
			if not target then
				status.Visible = false
			end
		end)
	end
	Net.get("Notify").OnClientEvent:Connect(notify)
	Mapa.onArrive(function()
		if not target then
			notify("Has llegado a tu destino")
		end
	end)

	local lastArrive = 0
	RunService.RenderStepped:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		view.Visible = not Mapa.isOpen()
		if root and view.Visible then
			local p = Vector3.new(root.Position.X, 0, root.Position.Z)
			local look = workspace.CurrentCamera.CFrame.LookVector
			local heading = Vector3.new(look.X, 0, look.Z)
			heading = if heading.Magnitude > 0.01 then heading.Unit else Vector3.new(0, 0, -1)
			local center = p * MINI_SCALE
			camera.CFrame = CFrame.lookAt(center + Vector3.new(0, HEIGHT * MINI_SCALE, 0), center, heading)
			-- la flecha apunta hacia donde mira el personaje respecto a la cámara
			local f = root.CFrame.LookVector
			local up = f.X * heading.X + f.Z * heading.Z
			local right = -f.X * heading.Z + f.Z * heading.X
			arrow.Rotation = math.deg(math.atan2(right, up))
			local route, len, wp = Mapa.getRoute()
			dist.Text = if wp and route then Mapa.formatDistance(len) else ""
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
