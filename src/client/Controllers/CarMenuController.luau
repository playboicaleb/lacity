--!strict
-- Menú emergente para generar coches, con el aire de los menús de GTA 6: panel morado-rosa
-- degradado, títulos en mayúsculas estrechas, fila elegida en blanco y ficha a la derecha.
-- Es una ventana en el centro (no pantalla completa). Lo abre el botón "Generar coche" del HUD.

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared

local Cars = require(Shared.Config.Cars)
local Net = require(Shared.Net)

local player = Players.LocalPlayer

local CarMenu = {}

local W, H = 560, 300
local TITLE = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
local BODY = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)
local BOLD = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
local WHITE = Color3.fromRGB(245, 242, 248)
local DARK = Color3.fromRGB(40, 22, 48)
local PINK = Color3.fromRGB(255, 92, 160)
local MUTED = Color3.fromRGB(214, 196, 222)

local gui: ScreenGui? = nil
local selected = 1
local rows: { TextButton } = {}
local refresh: () -> () = function() end

local function label(parent: Instance, font: Font, size: number, color: Color3, txt: string): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.FontFace = font
	l.TextSize = size
	l.TextColor3 = color
	l.Text = txt
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Size = UDim2.new(1, 0, 0, size + 6)
	l.Parent = parent
	return l
end

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function close()
	if gui then
		gui.Enabled = false
	end
end

local function build(): ScreenGui
	-- perfiles del taller y vehículos del catálogo que el servidor ya preparó
	local keys = table.clone(Cars.WORKSHOP)
	for id in Cars.CATALOG.vehicles do
		table.insert(keys, id)
	end
	for _, key in keys do
		if game:GetService("ReplicatedStorage"):GetAttribute(key) and not table.find(Cars.MENU, key) then
			table.insert(Cars.MENU, key)
		end
	end
	local g = Instance.new("ScreenGui")
	g.Name = "CarMenu"
	g.ResetOnSpawn = false
	g.DisplayOrder = 20
	g.IgnoreGuiInset = true
	g.Parent = player:WaitForChild("PlayerGui")

	-- velo oscuro detrás: tocar fuera cierra
	local veil = Instance.new("TextButton")
	veil.Text = ""
	veil.AutoButtonColor = false
	veil.BackgroundColor3 = Color3.new(0, 0, 0)
	veil.BackgroundTransparency = 0.55
	veil.Size = UDim2.fromScale(1, 1)
	veil.Parent = g
	veil.Activated:Connect(close)

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(W, H)
	panel.BackgroundColor3 = Color3.new(1, 1, 1)
	panel.Active = true
	panel.Parent = g
	corner(panel, 10)
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Color3.fromRGB(78, 38, 92), Color3.fromRGB(150, 72, 136))
	grad.Rotation = 20
	grad.Parent = panel
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 160, 210)
	stroke.Transparency = 0.6
	stroke.Parent = panel
	-- cabe en pantallas pequeñas
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	local function fit()
		local cam = workspace.CurrentCamera
		if cam then
			local v = cam.ViewportSize
			scale.Scale = math.min(1.25, v.X * 0.92 / W, v.Y * 0.86 / H)
		end
	end
	fit()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end

	-- cabecera
	local head = label(panel, TITLE, 24, WHITE, "GARAJE")
	head.Position = UDim2.fromOffset(18, 10)
	head.Size = UDim2.fromOffset(200, 30)
	local tab = Instance.new("TextLabel")
	tab.FontFace = TITLE
	tab.TextSize = 15
	tab.Text = "COCHES"
	tab.TextColor3 = DARK
	tab.BackgroundColor3 = WHITE
	tab.Position = UDim2.fromOffset(120, 14)
	tab.Size = UDim2.fromOffset(78, 24)
	tab.Parent = panel
	local x = Instance.new("TextButton")
	x.Text = "✕"
	x.FontFace = BOLD
	x.TextSize = 20
	x.TextColor3 = WHITE
	x.BackgroundTransparency = 1
	x.AnchorPoint = Vector2.new(1, 0)
	x.Position = UDim2.new(1, -6, 0, 4)
	x.Size = UDim2.fromOffset(40, 40)
	x.Parent = panel
	x.Activated:Connect(close)

	-- lista a la izquierda
	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(14, 52)
	list.Size = UDim2.fromOffset(300, H - 100)
	list.ScrollBarThickness = 3
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	-- ficha a la derecha
	local info = Instance.new("Frame")
	info.BackgroundTransparency = 1
	info.Position = UDim2.fromOffset(330, 52)
	info.Size = UDim2.fromOffset(W - 346, H - 100)
	info.Parent = panel
	local infoLayout = Instance.new("UIListLayout")
	infoLayout.Padding = UDim.new(0, 4)
	infoLayout.SortOrder = Enum.SortOrder.LayoutOrder
	infoLayout.Parent = info
	local name = label(info, TITLE, 24, WHITE, "")
	name.LayoutOrder = 1
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local line = Instance.new("Frame")
	line.BorderSizePixel = 0
	line.BackgroundColor3 = PINK
	line.Size = UDim2.new(1, 0, 0, 1)
	line.LayoutOrder = 2
	line.Parent = info
	local lineGrad = Instance.new("UIGradient")
	lineGrad.Transparency = NumberSequence.new(0, 1)
	lineGrad.Parent = line
	local sub = label(info, BODY, 15, MUTED, "")
	sub.LayoutOrder = 3
	local bars: { Frame } = {}
	for i, stat in { "Velocidad", "Aceleración", "Manejo" } do
		local rowF = Instance.new("Frame")
		rowF.BackgroundTransparency = 1
		rowF.Size = UDim2.new(1, 0, 0, 24)
		rowF.LayoutOrder = 3 + i
		rowF.Parent = info
		local t = label(rowF, BODY, 14, WHITE, stat)
		t.Size = UDim2.new(0.42, 0, 1, 0)
		local track = Instance.new("Frame")
		track.BorderSizePixel = 0
		track.BackgroundColor3 = Color3.new(1, 1, 1)
		track.BackgroundTransparency = 0.8
		track.Position = UDim2.new(0.44, 0, 0.5, -3)
		track.Size = UDim2.new(0.56, 0, 0, 6)
		track.Parent = rowF
		local fill = Instance.new("Frame")
		fill.BorderSizePixel = 0
		fill.BackgroundColor3 = WHITE
		fill.Size = UDim2.fromScale(0.5, 1)
		fill.Parent = track
		bars[i] = fill
	end

	-- pie con los botones, como las ayudas de mando de abajo a la derecha
	local go = Instance.new("TextButton")
	go.Name = "Spawn"
	go.Text = "GENERAR"
	go.FontFace = TITLE
	go.TextSize = 18
	go.TextColor3 = DARK
	go.BackgroundColor3 = WHITE
	go.AnchorPoint = Vector2.new(1, 1)
	go.Position = UDim2.new(1, -16, 1, -12)
	go.Size = UDim2.fromOffset(150, 34)
	go.Parent = panel
	corner(go, 17)
	local back = Instance.new("TextButton")
	back.Text = "CERRAR"
	back.FontFace = TITLE
	back.TextSize = 18
	back.TextColor3 = WHITE
	back.BackgroundTransparency = 1
	back.AnchorPoint = Vector2.new(1, 1)
	back.Position = UDim2.new(1, -176, 1, -12)
	back.Size = UDim2.fromOffset(90, 34)
	back.Parent = panel
	back.Activated:Connect(close)
	local count = label(panel, BODY, 15, MUTED, "")
	count.Position = UDim2.new(0, 18, 1, -40)
	count.Size = UDim2.fromOffset(100, 24)

	-- filas
	for i, key in Cars.MENU do
		local spec = Cars.MODELS[key]
		local r = Instance.new("TextButton")
		r.Text = ""
		r.AutoButtonColor = false
		r.BorderSizePixel = 0
		r.Size = UDim2.new(1, -6, 0, 38)
		r.LayoutOrder = i
		r.Parent = list
		local g2 = Instance.new("UIGradient")
		g2.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.6, 0.05),
			NumberSequenceKeypoint.new(1, 0.6),
		})
		g2.Parent = r
		local sep = Instance.new("Frame")
		sep.BorderSizePixel = 0
		sep.BackgroundColor3 = Color3.new(1, 1, 1)
		sep.BackgroundTransparency = 0.85
		sep.Position = UDim2.new(0, 0, 1, -1)
		sep.Size = UDim2.new(1, 0, 0, 1)
		sep.Parent = r
		local n = label(r, BODY, 17, WHITE, (spec.brand or "") .. " " .. spec.name)
		n.Name = "Name"
		n.Position = UDim2.fromOffset(12, 0)
		n.Size = UDim2.new(0.62, 0, 1, 0)
		local c = label(r, BODY, 14, MUTED, spec.class or Cars.RARITY[spec.rarity])
		c.Name = "Class"
		c.TextXAlignment = Enum.TextXAlignment.Right
		c.Position = UDim2.new(0.6, 0, 0, 0)
		c.Size = UDim2.new(0.4, -12, 1, 0)
		r.Activated:Connect(function()
			if selected == i then
				Net.get("CarSpawn"):FireServer(key)
				close()
			else
				selected = i
				refresh()
			end
		end)
		rows[i] = r
	end

	refresh = function()
		for i, r in rows do
			local on = i == selected
			r.BackgroundTransparency = if on then 0 else 1
			r.BackgroundColor3 = WHITE
			local n = r:FindFirstChild("Name") :: TextLabel
			local c = r:FindFirstChild("Class") :: TextLabel
			n.TextColor3 = if on then DARK else WHITE
			c.TextColor3 = if on then DARK else MUTED
		end
		local spec = Cars.MODELS[Cars.MENU[selected]]
		name.Text = ((spec.brand or "") .. " " .. spec.name):upper()
		sub.Text = (spec.class or "") .. " · " .. Cars.RARITY[spec.rarity]
		bars[1].Size = UDim2.fromScale(math.clamp(spec.top / 220, 0.05, 1), 1)
		bars[2].Size = UDim2.fromScale(math.clamp(spec.acc / 90, 0.05, 1), 1)
		bars[3].Size = UDim2.fromScale(math.clamp(spec.turn / 2.8, 0.05, 1), 1)
		count.Text = ("%d / %d"):format(selected, #Cars.MENU)
	end
	go.Activated:Connect(function()
		Net.get("CarSpawn"):FireServer(Cars.MENU[selected])
		close()
	end)
	refresh()
	return g
end

function CarMenu.toggle()
	if not gui then
		gui = build()
		return
	end
	local g = gui :: ScreenGui
	g.Enabled = not g.Enabled
end

return CarMenu
