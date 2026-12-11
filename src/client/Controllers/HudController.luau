--!strict
-- HUD sencillo con la distribución de los juegos de mundo abierto modernos (gráficos propios):
--   arriba a la derecha: estrellas de búsqueda, dinero en el banco, efectivo y debajo los
--   botones de admin; arriba a la izquierda: barra de vida (solo si te hacen daño) y avisos.
-- El minimapa (abajo a la izquierda, solo en coche) está en MinimapController.

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local Shared = game:GetService("ReplicatedStorage").Shared

local Net = require(Shared.Net)

local player = Players.LocalPlayer

local HudController = {}

local FONT = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
local FONT_HEAVY = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.ExtraBold)
local WHITE = Color3.new(1, 1, 1)
local CASH = Color3.fromRGB(94, 214, 120) -- verde efectivo
local BANK = Color3.fromRGB(150, 98, 238) -- morado banco
local ACCENT = Color3.fromRGB(240, 92, 170) -- rosa (vida, botones)

local function new(class: string, props: { [string]: any }): any
	local o = Instance.new(class)
	for k, v in props do
		if k ~= "Parent" then
			(o :: any)[k] = v
		end
	end
	o.Parent = props.Parent
	return o
end

-- texto blanco con borde fino oscuro, sin fondo (como los HUD de mundo abierto)
local function text(parent: Instance, props: { [string]: any }): TextLabel
	local l = new("TextLabel", {
		BackgroundTransparency = 1,
		FontFace = FONT_HEAVY,
		TextColor3 = WHITE,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = parent,
	})
	for k, v in props do
		(l :: any)[k] = v
	end
	new("UIStroke", { Thickness = 1.5, Transparency = 0.35, Parent = l })
	return l
end

local function money(n: number): string
	local s = tostring(math.floor(math.abs(n)))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return (if n < 0 then "-$" else "$") .. out
end

-- icono del banco: círculo morado con un edificio de columnas hecho con barras
local function bankIcon(parent: Instance): Frame
	local f = new("Frame", { Size = UDim2.fromOffset(26, 26), BackgroundColor3 = BANK, Parent = parent })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = f })
	new("UIStroke", { Thickness = 1.5, Color = Color3.new(0, 0, 0), Transparency = 0.5, Parent = f })
	local function bar(x: number, y: number, w: number, h: number)
		new("Frame", {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			BackgroundColor3 = WHITE,
			BorderSizePixel = 0,
			Parent = f,
		})
	end
	bar(6, 6, 14, 3) -- techo
	for _, x in { 7, 12, 17 } do
		bar(x, 10, 2, 8) -- columnas
	end
	bar(6, 18, 14, 2) -- base
	return f
end

-- icono del efectivo: billete verde
local function cashIcon(parent: Instance): Frame
	local f = new("Frame", { Size = UDim2.fromOffset(28, 18), BackgroundColor3 = CASH, Parent = parent })
	new("UICorner", { CornerRadius = UDim.new(0, 4), Parent = f })
	new("UIStroke", { Thickness = 1.5, Color = Color3.new(0, 0, 0), Transparency = 0.5, Parent = f })
	local dot = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(9, 9),
		BackgroundTransparency = 1,
		Parent = f,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = dot })
	new("UIStroke", { Thickness = 2, Color = WHITE, Parent = dot })
	return f
end

local function moneyRow(parent: Instance, order: number, icon: (Instance) -> Frame): TextLabel
	local row = new("Frame", {
		LayoutOrder = order,
		Size = UDim2.fromOffset(260, 32),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = row,
	})
	local amount = text(row, { LayoutOrder = 1, Size = UDim2.fromOffset(220, 32), TextSize = 26, Text = "" })
	icon(row).LayoutOrder = 2
	return amount
end

function HudController.start()
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false) -- barra propia
	end)

	local gui = new("ScreenGui", {
		Name = "Hud",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	-- todo se diseña para una pantalla de 720 px de alto y se escala (en el iPhone sale más pequeño)
	local scale = new("UIScale", { Parent = gui })
	local function rescale()
		local camera = workspace.CurrentCamera
		scale.Scale = math.clamp(camera.ViewportSize.Y / 720, 0.68, 1.25)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()

	---------------------------------------------------------------- columna derecha
	local right = new("Frame", {
		Name = "Right",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 10),
		Size = UDim2.fromOffset(260, 400),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	new("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0, 2),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = right,
	})

	-- estrellas: el espacio está siempre; apagadas casi transparentes, encendidas blancas
	local starRow = new("Frame", {
		LayoutOrder = 1,
		Size = UDim2.fromOffset(260, 34),
		BackgroundTransparency = 1,
		Parent = right,
	})
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0, 2),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = starRow,
	})
	local stars: { TextLabel } = {}
	for i = 1, 5 do
		local s = text(starRow, {
			LayoutOrder = i,
			Size = UDim2.fromOffset(30, 34),
			Text = "★",
			TextSize = 32,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		stars[i] = s
	end
	local blink: thread? = nil
	local function refreshStars()
		local level = player:GetAttribute("Wanted")
		local n = if typeof(level) == "number" then level else 0
		for i, s in stars do
			s.TextTransparency = if i <= n then 0 else 0.82
			s.TextColor3 = WHITE
			local stroke = s:FindFirstChildOfClass("UIStroke") :: UIStroke
			stroke.Transparency = if i <= n then 0.2 else 0.85
		end
		-- al subir de nivel, las estrellas parpadean un momento
		if blink then
			task.cancel(blink)
		end
		if n > 0 then
			blink = task.spawn(function()
				for k = 1, 6 do
					for i = 1, n do
						stars[i].TextTransparency = if k % 2 == 1 then 0.6 else 0
					end
					task.wait(0.25)
				end
				blink = nil
			end)
		end
	end
	player:GetAttributeChangedSignal("Wanted"):Connect(refreshStars)
	refreshStars()

	local bankLabel = moneyRow(right, 2, bankIcon)
	local cashLabel = moneyRow(right, 3, cashIcon)

	-- "+$500" en verde que aparece debajo y se desvanece cuando cambia el efectivo
	local delta = text(right, {
		LayoutOrder = 4,
		Size = UDim2.fromOffset(220, 22),
		TextSize = 20,
		Text = "",
		TextColor3 = CASH,
		TextTransparency = 1,
	})
	local deltaStroke = delta:FindFirstChildOfClass("UIStroke") :: UIStroke
	deltaStroke.Transparency = 1
	local function flash(amount: number)
		delta.Text = (if amount > 0 then "+" else "") .. money(amount)
		delta.TextColor3 = if amount > 0 then CASH else Color3.fromRGB(235, 80, 80)
		delta.TextTransparency, deltaStroke.Transparency = 0, 0.35
		local info = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 1.8)
		TweenService:Create(delta, info, { TextTransparency = 1 }):Play()
		TweenService:Create(deltaStroke, info, { Transparency = 1 }):Play()
	end

	local lastCash: number? = nil
	local function refreshMoney()
		local cash, bank = player:GetAttribute("Cash"), player:GetAttribute("Bank")
		bankLabel.Text = if typeof(bank) == "number" then money(bank) else "…"
		cashLabel.Text = if typeof(cash) == "number" then money(cash) else "…"
		if typeof(cash) == "number" then
			if lastCash and cash ~= lastCash then
				flash(cash - lastCash)
			end
			lastCash = cash
		end
	end
	player:GetAttributeChangedSignal("Cash"):Connect(refreshMoney)
	player:GetAttributeChangedSignal("Bank"):Connect(refreshMoney)
	refreshMoney()

	-- botones de admin, mismo estilo: barra oscura, texto blanco en mayúsculas, raya rosa
	local admin = new("Frame", {
		LayoutOrder = 5,
		Size = UDim2.fromOffset(200, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		Parent = right,
	})
	new("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = admin,
	})
	new("UIPadding", { PaddingTop = UDim.new(0, 8), Parent = admin })
	local function button(order: number, label: string, onPress: () -> ())
		local b = new("TextButton", {
			LayoutOrder = order,
			Size = UDim2.fromOffset(200, 36),
			BackgroundColor3 = Color3.fromRGB(10, 10, 14),
			BackgroundTransparency = 0.35,
			AutoButtonColor = false,
			FontFace = FONT,
			Text = label,
			TextColor3 = WHITE,
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = admin,
		})
		new("UICorner", { CornerRadius = UDim.new(0, 4), Parent = b })
		new("UIPadding", { PaddingLeft = UDim.new(0, 16), Parent = b })
		new("Frame", {
			Position = UDim2.new(0, -16, 0, 0),
			Size = UDim2.new(0, 4, 1, 0),
			BackgroundColor3 = ACCENT,
			BorderSizePixel = 0,
			Parent = b,
		})
		b.Activated:Connect(function()
			b.BackgroundColor3 = ACCENT
			b.BackgroundTransparency = 0.1
			TweenService:Create(
				b,
				TweenInfo.new(0.3),
				{ BackgroundColor3 = Color3.fromRGB(10, 10, 14), BackgroundTransparency = 0.35 }
			):Play()
			onPress()
		end)
	end
	button(1, "GENERAR COCHE", function()
		Net.get("CarSpawn"):FireServer()
	end)
	button(2, "DINERO DE PRUEBA", function()
		Net.get("AdminAction"):FireServer("money")
	end)
	button(3, "ESTRELLAS +1", function()
		Net.get("AdminAction"):FireServer("wanted")
	end)
	button(4, "REAPARECER", function()
		Net.get("AdminAction"):FireServer("respawn")
	end)
	local function refreshAdmin()
		admin.Visible = player:GetAttribute("Admin") == true
	end
	player:GetAttributeChangedSignal("Admin"):Connect(refreshAdmin)
	refreshAdmin()

	---------------------------------------------------------------- columna izquierda
	-- barra de vida fina, solo visible si te falta vida
	local health = new("Frame", {
		Name = "Health",
		Position = UDim2.fromOffset(18, 14),
		Size = UDim2.fromOffset(190, 8),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.5,
		Visible = false,
		Parent = gui,
	})
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = health })
	local fill = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = ACCENT, Parent = health })
	new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = fill })
	local function watchHealth(character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		local function refresh()
			local f = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
			fill.Size = UDim2.fromScale(f, 1)
			health.Visible = f < 0.999
		end
		humanoid.HealthChanged:Connect(refresh)
		refresh()
	end
	player.CharacterAdded:Connect(watchHealth)
	if player.Character then
		task.spawn(watchHealth, player.Character)
	end

	-- avisos del servidor: caja oscura arriba a la izquierda unos segundos
	local notice = new("TextLabel", {
		Name = "Notice",
		Position = UDim2.fromOffset(18, 30),
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(10, 10, 14),
		BackgroundTransparency = 0.3,
		FontFace = FONT,
		TextColor3 = WHITE,
		TextSize = 16,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
		Parent = gui,
	})
	new("UICorner", { CornerRadius = UDim.new(0, 4), Parent = notice })
	new("UIPadding", {
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 10),
		Parent = notice,
	})
	local shown = 0
	Net.get("Notify").OnClientEvent:Connect(function(message: string)
		shown += 1
		local mine = shown
		notice.Text = message
		notice.Visible = true
		task.delay(4, function()
			if shown == mine then
				notice.Visible = false
			end
		end)
	end)
end

return HudController
