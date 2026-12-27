--!strict
-- Panel del taller del juego (solo desarrolladores): alerones de la tienda sobre tu coche,
-- moverlos/escalarlos/girarlos, quitar o poner grupos de piezas y pintura. El servidor valida.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Net = require(ReplicatedStorage.Shared.Net)
local Addons = require(ReplicatedStorage.Shared.Config.Addons)

local TallerController = {}

local DARK = Color3.fromRGB(18, 20, 24)
local MID = Color3.fromRGB(48, 55, 69)
local ON = Color3.fromRGB(198, 250, 131)
local SWATCHES = { "#b01218", "#f2b705", "#e8e8e6", "#121417", "#1d4e89", "#2f7d4f", "#ff6a00", "#7b7f86" }
local NAMES = {
	Hood = "Capó",
	BumperFront = "Parachoques del.",
	BumperRear = "Parachoques tras.",
	Wing = "Alerón de serie",
	Deck = "Tapa trasera",
	Exhaust = "Escape",
	Grille = "Rejillas",
	Brake = "Frenos",
	MirrorL = "Espejo izq.",
	MirrorR = "Espejo der.",
	DoorFL = "Puerta izq.",
	DoorFR = "Puerta der.",
	LampFL = "Faro izq.",
	LampFR = "Faro der.",
	LampRL = "Piloto izq.",
	LampRR = "Piloto der.",
	LampF = "Faros",
	LampR = "Pilotos",
	SillL = "Faldón izq.",
	SillR = "Faldón der.",
	Glass = "Cristales",
	Roof = "Parabrisas",
	Engine = "Motor",
	Body = "Carrocería",
	Interior = "Interior",
}

local function corner(g: GuiObject, r: number)
	Instance.new("UICorner", g).CornerRadius = UDim.new(0, r)
end

local function myCar(): Model?
	local player = Players.LocalPlayer
	for _, m in workspace:GetChildren() do
		if
			m:IsA("Model")
			and m:GetAttribute("ArcadeCar")
			and m:GetAttribute("OwnerUserId") == player.UserId
		then
			return m
		end
	end
	return nil
end

local function build()
	local player = Players.LocalPlayer
	local remote = Net.get("Taller")
	local function send(action: string, value: any)
		remote:FireServer(action, value)
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "TallerPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50

	local inset = if UserInputService.TouchEnabled then 60 else 8
	local toggle = Instance.new("TextButton")
	toggle.Size = UDim2.fromOffset(44, 44)
	-- en la misma fila que ♫ y ☀ (debajo tapaba la velocidad en el iPhone, Caleb 2026-12-27)
	toggle.Position = UDim2.new(0, inset + 52, 0.42, 0)
	toggle.BackgroundColor3 = DARK
	toggle.BackgroundTransparency = 0.2
	toggle.Text = "🔧"
	toggle.TextSize = 20
	toggle.Font = Enum.Font.GothamBold
	toggle.TextColor3 = ON
	corner(toggle, 22)
	toggle.Parent = gui

	local panel = Instance.new("ScrollingFrame")
	panel.Visible = false
	panel.Size = UDim2.new(0, 310, 0.8, 0)
	panel.Position = UDim2.new(0, inset + 104, 0.1, 0)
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

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	local function title(text: string)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = UDim2.new(1, 0, 0, 22)
		l.Text = text
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Font = Enum.Font.GothamBold
		l.TextSize = 15
		l.TextColor3 = ON
		l.LayoutOrder = nextOrder()
		l.Parent = panel
	end
	local function row(): Frame
		local f = Instance.new("Frame")
		f.BackgroundTransparency = 1
		f.Size = UDim2.new(1, 0, 0, 0)
		f.AutomaticSize = Enum.AutomaticSize.Y
		f.LayoutOrder = nextOrder()
		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.new(0.33, -4, 0, 40)
		grid.CellPadding = UDim2.fromOffset(5, 5)
		grid.SortOrder = Enum.SortOrder.LayoutOrder
		grid.Parent = f
		f.Parent = panel
		return f
	end
	local function button(parent: Instance, text: string, onClick: () -> ()): TextButton
		local b = Instance.new("TextButton")
		b.BackgroundColor3 = MID
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 13
		b.TextWrapped = true
		b.Text = text
		corner(b, 7)
		b.Activated:Connect(onClick)
		b.Parent = parent
		return b
	end

	-- alerones de la tienda (solo los que el servidor pudo cargar)
	title("Alerón de la tienda")
	local addonRow = row()
	local status = ReplicatedStorage:WaitForChild("TallerAddons", 30)
	local addonButtons: { [string]: TextButton } = {}
	button(addonRow, "Ninguno", function()
		send("addon", "")
	end)
	for _, a in Addons do
		local b = button(addonRow, a.key .. " · " .. a.name, function()
			send("addon", a.key)
		end)
		addonButtons[a.key] = b
	end
	local function refreshAddons()
		for key, b in addonButtons do
			local ok = status and status:GetAttribute(key)
			b.Visible = ok == true
		end
	end
	if status then
		status.AttributeChanged:Connect(refreshAddons)
	end
	refreshAddons()

	title("Mover · escalar · girar")
	local step = 0.1
	local moveRow = row()
	for _, item in
		{
			{ "◀ Izq.", Vector3.new(-1, 0, 0) },
			{ "▲ Subir", Vector3.new(0, 1, 0) },
			{ "Der. ▶", Vector3.new(1, 0, 0) },
			{ "Adelante", Vector3.new(0, 0, -1) },
			{ "▼ Bajar", Vector3.new(0, -1, 0) },
			{ "Atrás", Vector3.new(0, 0, 1) },
		}
	do
		button(moveRow, item[1], function()
			send("move", item[2] * step)
		end)
	end
	button(moveRow, "− Menor", function()
		send("scale", 0.95)
	end)
	button(moveRow, "Mayor +", function()
		send("scale", 1.05)
	end)
	button(moveRow, "Girar 180°", function()
		send("turn")
	end)
	local fine: TextButton
	fine = button(moveRow, "Paso fino", function()
		step = if step == 0.1 then 0.5 else 0.1
		fine.Text = if step == 0.1 then "Paso fino" else "Paso grande"
	end)

	title("Piezas del coche · toca para quitar o poner")
	local groupRow = row()
	local function refreshGroups()
		for _, c in groupRow:GetChildren() do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		local car = myCar()
		local body = car and car:FindFirstChild("Body")
		if not (car and body) then
			return
		end
		local hidden = {}
		for g in string.gmatch(tostring(car:GetAttribute("Hidden") or ""), "[^,]+") do
			hidden[g] = true
		end
		local seen = {}
		for _, d in body:GetDescendants() do
			local g = d:IsA("BasePart") and d.Name:match("^([^_]+)_")
			if g and not seen[g] and not table.find({ "FL", "FR", "RL", "RR", "Steering" }, g) then
				seen[g] = true
				local b = button(groupRow, NAMES[g] or g, function()
					send("group", g)
					task.delay(0.3, refreshGroups)
				end)
				if hidden[g] then
					b.BackgroundTransparency = 0.7
					b.TextColor3 = Color3.fromRGB(150, 150, 150)
				end
			end
		end
	end

	title("Pintura")
	local paintRow = row()
	for _, hex in SWATCHES do
		local b = button(paintRow, "", function()
			send("paint", Color3.fromHex(hex))
		end)
		b.BackgroundColor3 = Color3.fromHex(hex)
	end

	title("Montaje para el juego")
	local out = Instance.new("TextBox")
	out.Size = UDim2.new(1, 0, 0, 70)
	out.TextWrapped = true
	out.ClearTextOnFocus = false
	out.TextEditable = false
	out.Font = Enum.Font.Code
	out.TextSize = 12
	out.TextXAlignment = Enum.TextXAlignment.Left
	out.TextYAlignment = Enum.TextYAlignment.Top
	out.BackgroundColor3 = Color3.fromRGB(10, 12, 14)
	out.TextColor3 = Color3.fromRGB(220, 240, 220)
	out.LayoutOrder = nextOrder()
	corner(out, 7)
	out.Parent = panel
	local function describe()
		local car = myCar()
		if not car then
			out.Text = "Genera tu coche para usar el taller."
			return
		end
		local o = car:GetAttribute("AddonOffset")
		local p = car:GetAttribute("Paint")
		out.Text = ("TALLER %s · alerón %s · desplazamiento %s · escala %.2f · giro %d · quitado %s · pintura %s"):format(
			car.Name,
			tostring(car:GetAttribute("AddonKey") or "-"),
			if typeof(o) == "Vector3" then ("%.2f,%.2f,%.2f"):format(o.X, o.Y, o.Z) else "0,0,0",
			(car:GetAttribute("AddonScale") :: number?) or 1,
			(car:GetAttribute("AddonTurn") :: number?) or 0,
			tostring(car:GetAttribute("Hidden") or "-"),
			if typeof(p) == "Color3" then "#" .. p:ToHex() else "-"
		)
	end

	toggle.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			refreshAddons()
			refreshGroups()
			describe()
		end
	end)
	task.spawn(function()
		while gui.Parent do
			task.wait(0.5)
			if panel.Visible then
				describe()
			end
		end
	end)
	gui.Parent = player:WaitForChild("PlayerGui")
end

function TallerController.start()
	local player = Players.LocalPlayer
	local function check()
		if
			player:GetAttribute("SkyDev")
			and not player:WaitForChild("PlayerGui"):FindFirstChild("TallerPanel")
		then
			build()
		end
	end
	player:GetAttributeChangedSignal("SkyDev"):Connect(check)
	task.defer(check)
end

return TallerController
