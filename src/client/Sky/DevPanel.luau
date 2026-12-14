--!strict
-- Panel de pruebas del cielo. Solo aparece a desarrolladores (el servidor marca al jugador con
-- el atributo SkyDev y vuelve a comprobarlo en cada orden). Funciona con dedo y con ratón.
-- Hora, pausa, velocidad, clima y ajustes de atmósfera se cambian para TODOS los jugadores
-- del servidor; la calidad gráfica es solo tuya.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Sky"):WaitForChild("SkyConfig"))
local Net = require(ReplicatedStorage.Shared:WaitForChild("Net"))

local DevPanel = {}

local DARK = Color3.fromRGB(18, 20, 24)
local MID = Color3.fromRGB(44, 48, 56)
local ACCENT = Color3.fromRGB(255, 196, 92)
local TEXT = Color3.fromRGB(235, 236, 240)

local function corner(p: Instance, r: number?)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 6)
	c.Parent = p
end

local function label(parent: Instance, text: string, height: number?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.new(1, 0, 0, height or 18)
	l.Font = Enum.Font.GothamMedium
	l.TextSize = 13
	l.TextColor3 = TEXT
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.Text = text
	l.Parent = parent
	return l
end

local function row(parent: Instance, height: number): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = UDim2.new(1, 0, 0, height)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.Padding = UDim.new(0, 4)
	list.Parent = f
	f.Parent = parent
	return f
end

local function button(parent: Instance, text: string, count: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1 / count, -4, 1, 0)
	b.BackgroundColor3 = MID
	b.AutoButtonColor = true
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 12
	b.TextColor3 = TEXT
	b.TextScaled = false
	b.Text = text
	corner(b)
	b.Activated:Connect(onClick)
	b.Parent = parent
	return b
end

type Slider = { set: (number) -> (), dragging: () -> boolean }

local function slider(
	parent: Instance,
	scroller: ScrollingFrame,
	name: string,
	min: number,
	max: number,
	format: (number) -> string,
	onChange: (number) -> ()
): Slider
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.new(1, 0, 0, 40)
	holder.Parent = parent
	local title = label(holder, name)
	local bar = Instance.new("Frame")
	bar.BackgroundColor3 = MID
	bar.Position = UDim2.new(0, 0, 0, 20)
	bar.Size = UDim2.new(1, 0, 0, 16)
	corner(bar, 8)
	bar.Parent = holder
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = ACCENT
	fill.Size = UDim2.new(0, 0, 1, 0)
	corner(fill, 8)
	fill.Parent = bar

	local value = min
	local dragging = false
	local lastSent = 0
	local function show(v: number)
		value = v
		fill.Size = UDim2.new((v - min) / (max - min), 0, 1, 0)
		title.Text = name .. ": " .. format(v)
	end
	local function fromX(x: number)
		local a = math.clamp((x - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1)
		show(min + a * (max - min))
		if os.clock() - lastSent > 0.12 then
			lastSent = os.clock()
			onChange(value)
		end
	end
	bar.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging = true
			scroller.ScrollingEnabled = false
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		local t = input.UserInputType
		if dragging and (t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch) then
			fromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local t = input.UserInputType
		if dragging and (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch) then
			dragging = false
			scroller.ScrollingEnabled = true
			onChange(value) -- valor final exacto
		end
	end)
	return {
		set = function(v: number)
			if not dragging then
				show(math.clamp(v, min, max))
			end
		end,
		dragging = function()
			return dragging
		end,
	}
end

local function hhmm(h: number): string
	local m = math.floor(h * 60 + 0.5) % (24 * 60)
	return string.format("%02d:%02d", m // 60, m % 60)
end

local function build(controller: any)
	local player = Players.LocalPlayer
	local remote = Net.get("SkyDev")
	local function send(action: string, value: any)
		remote:FireServer(action, value)
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "SkyDevPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.IgnoreGuiInset = false

	local toggle = Instance.new("TextButton")
	toggle.Size = UDim2.fromOffset(44, 44)
	local inset = if UserInputService.TouchEnabled then 60 else 8
	toggle.Position = UDim2.new(0, inset, 0.42, 0)
	toggle.BackgroundColor3 = DARK
	toggle.BackgroundTransparency = 0.2
	toggle.Text = "☀"
	toggle.TextSize = 22
	toggle.TextColor3 = ACCENT
	toggle.Font = Enum.Font.GothamBold
	corner(toggle, 22)
	toggle.Parent = gui

	local panel = Instance.new("ScrollingFrame")
	panel.Visible = false
	panel.Size = UDim2.new(0, 300, 0.8, 0)
	panel.Position = UDim2.new(0, inset + 52, 0.1, 0)
	panel.BackgroundColor3 = DARK
	panel.BackgroundTransparency = 0.12
	panel.BorderSizePixel = 0
	panel.ScrollBarThickness = 4
	panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
	panel.CanvasSize = UDim2.new()
	corner(panel, 10)
	local pad = Instance.new("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		(pad :: any)[side] = UDim.new(0, 10)
	end
	pad.Parent = panel
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 6)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = panel
	panel.Parent = gui
	toggle.Activated:Connect(function()
		panel.Visible = not panel.Visible
	end)

	local info = label(panel, "", 34)
	info.TextColor3 = ACCENT

	local timeSlider = slider(panel, panel, "Hora", 0, 24, hhmm, function(v)
		send("time", v)
	end)

	local r1 = row(panel, 30)
	button(r1, "Pausa", 4, function()
		send("pause", not controller.state():GetAttribute("Paused"))
	end)
	for _, s in { 1, 10, 60 } do
		button(r1, "x" .. s, 4, function()
			send("speed", s)
			send("pause", false)
		end)
	end

	label(panel, "Comparar")
	local r2 = row(panel, 30)
	for _, p in { { "Amanecer", 6.3 }, { "Mediodía", 12 }, { "Atardecer", 18.1 }, { "Noche", 23 } } do
		button(r2, p[1] :: string, 4, function()
			send("time", p[2])
		end)
	end

	label(panel, "Clima")
	local names = Config.WeatherOrder
	for i = 1, #names, 3 do
		local r = row(panel, 30)
		for j = i, math.min(i + 2, #names) do
			local n = names[j]
			button(r, Config.Weathers[n].label, 3, function()
				send("weather", n)
			end)
		end
	end
	local rAuto = row(panel, 30)
	local autoBtn = button(rAuto, "", 1, function()
		send("autoWeather", not controller.state():GetAttribute("AutoWeather"))
	end)

	label(panel, "Calidad gráfica (solo tú)")
	local r3 = row(panel, 30)
	local qButtons = {}
	for _, n in Config.QualityOrder do
		qButtons[n] = button(r3, Config.Qualities[n].label, 4, function()
			controller.setQuality(n)
		end)
	end

	label(panel, "Ajustes en vivo (para todos)")
	local function f2(v: number): string
		return string.format("%.2f", v)
	end
	local params = {
		{ "Exposure", "Exposición", -2, 3, { "Lighting", "ExposureCompensation" } },
		{ "Haze", "Bruma", 0, 6, { "Atmosphere", "Haze" } },
		{ "Glare", "Halo del sol", 0, 4, { "Atmosphere", "Glare" } },
		{ "Density", "Densidad del aire", 0, 1, { "Atmosphere", "Density" } },
		{ "CloudCover", "Nubes", 0, 1, { "Clouds", "Cover" } },
		{ "Humidity", "Humedad", 0, 1, nil },
	}
	local sliders = {}
	for _, p in params do
		local key = p[1] :: string
		sliders[key] = {
			slider(panel, panel, p[2] :: string, p[3] :: number, p[4] :: number, f2, function(v)
				send("override", { key, v })
			end),
			p[5],
		}
	end
	local r4 = row(panel, 30)
	button(r4, "Volver a automático", 1, function()
		send("resetOverrides")
	end)

	gui.Parent = player:WaitForChild("PlayerGui")

	-- refrescar lo que se ve
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.2 or not panel.Visible then
			return
		end
		acc = 0
		local st = controller.state()
		local cur = controller.current()
		local lighting = game:GetService("Lighting")
		timeSlider.set(lighting.ClockTime)
		if cur then
			local w = Config.Weathers[cur.Weather]
			info.Text = string.format(
				"%s  %s · %s\nSol %.0f° · %s",
				hhmm(lighting.ClockTime),
				cur.Name,
				if w then w.label else "?",
				cur.Elevation,
				if st:GetAttribute("Paused")
					then "pausado"
					else "x" .. string.format(
						"%.0f",
						(st:GetAttribute("Rate") or 0) / (24 / (Config.DayLengthMinutes * 60))
					)
			)
			for key, s in sliders do
				local path = s[2]
				local ovr = st:GetAttribute("Ovr_" .. key)
				if typeof(ovr) == "number" then
					s[1].set(ovr)
				elseif path then
					s[1].set(cur[path[1]][path[2]])
				end
			end
		end
		autoBtn.Text = if st:GetAttribute("AutoWeather")
			then "Clima automático: SÍ"
			else "Clima automático: NO"
		for n, b in qButtons do
			b.BackgroundColor3 = if n == controller.quality() then Color3.fromRGB(120, 90, 30) else MID
		end
	end)
end

function DevPanel.start(controller: any)
	local player = Players.LocalPlayer
	local function check()
		if
			player:GetAttribute("SkyDev")
			and not player:WaitForChild("PlayerGui"):FindFirstChild("SkyDevPanel")
		then
			build(controller)
		end
	end
	player:GetAttributeChangedSignal("SkyDev"):Connect(check)
	task.defer(check)
end

return DevPanel
