--!strict
-- Ajustes (Caleb, 2026-12-28): botón redondo ⚙ junto a los botones de Roblox (mismo negro y la
-- misma altura, separado) que abre el menú de ajustes. Por ahora tiene una sección: Misiones,
-- con pestañas (Historia, Golpes, Creativo, Guardadas), carpetas por conjunto con imagen y,
-- dentro, la lista de misiones con la imagen grande de la elegida. Durante una misión muestra
-- el objetivo arriba y una marca en el mundo. El servidor decide todo (MisionService).
-- Mando: Y abre y cierra el menú.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Net = require(ReplicatedStorage.Shared.Net)
local Catalogo = require(ReplicatedStorage.Shared.Config.Misiones)

local player = Players.LocalPlayer

local AjustesController = {}

-- Colores del mapa (aurora azul/verde, sin morado)
local PANEL = Color3.fromRGB(8, 14, 32)
local CARD = Color3.fromRGB(22, 36, 66)
local ACCENT = Color3.fromRGB(64, 255, 170)
local BLUE = Color3.fromRGB(40, 130, 255)
local CYAN = Color3.fromRGB(40, 200, 255)
local TEXT = Color3.fromRGB(240, 248, 255)
local MUTED = Color3.fromRGB(159, 180, 216)
local DARK = Color3.fromRGB(6, 16, 30)
local RED = Color3.fromRGB(255, 96, 96)
local BOLD = Enum.Font.GothamBold
local BLACK = Enum.Font.GothamBlack
local MEDIUM = Enum.Font.GothamMedium

type Estado = {
	cargado: boolean?,
	xp: number,
	completadas: { [string]: number },
	guardadas: { string },
	activa: string?,
	objetivo: { texto: string, pos: Vector3? }?,
}

local estado: Estado = { xp = 0, completadas = {}, guardadas = {} }
local modo = "historia"
local abierto = false

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

local function frame(parent: Instance, color: Color3, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function label(parent: Instance, txt: string, font: Enum.Font, size: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = font
	l.TextSize = size
	l.TextColor3 = color
	l.Text = txt
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Size = UDim2.new(1, 0, 0, size + 4)
	l.Parent = parent
	return l
end

local function gradient(parent: Instance, a: Color3, b: Color3, rotation: number?)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(a, b)
	g.Rotation = rotation or 0
	g.Parent = parent
end

local function pill(parent: Instance, txt: string, bg: Color3, fg: Color3): TextLabel
	local l = label(parent, " " .. txt .. " ", BOLD, 9, fg)
	l.BackgroundColor3 = bg
	l.BackgroundTransparency = 0.72
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.new(0, 0, 0, 16)
	l.TextXAlignment = Enum.TextXAlignment.Center
	corner(l, 5)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 4)
	pad.Parent = l
	return l
end

-- ===================== botón redondo junto a los de Roblox =====================

local function crearBoton(onClick: () -> ()): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "LaCityAjustesBoton"
	gui.ResetOnSpawn = false
	-- TopbarInset viene en el espacio seguro de la interfaz de Roblox (en el iPhone empieza
	-- después de la muesca): la ScreenGui usa ese mismo espacio o el botón cae sobre el micrófono
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 30
	gui.Parent = player:WaitForChild("PlayerGui")

	local b = Instance.new("TextButton")
	b.Name = "Ajustes"
	b.Text = ""
	b.AutoButtonColor = false
	b.BackgroundColor3 = Color3.new(0, 0, 0)
	b.BackgroundTransparency = 0.17 -- medido sobre la barra de Roblox en el iPhone
	b.BorderSizePixel = 0
	b.Parent = gui
	corner(b, 999)

	-- engranaje hecho con piezas (sin imágenes): 4 barras cruzadas = 8 dientes, aro y agujero
	local icono = frame(b, Color3.new(0, 0, 0), 1)
	icono.AnchorPoint = Vector2.new(0.5, 0.5)
	icono.Position = UDim2.fromScale(0.5, 0.5)
	icono.Size = UDim2.fromScale(0.5, 0.5)
	for i = 0, 3 do
		local d = frame(icono, Color3.new(1, 1, 1))
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.fromScale(0.5, 0.5)
		d.Size = UDim2.fromScale(0.2, 1)
		d.Rotation = i * 45
		corner(d, 2)
	end
	local aro = frame(icono, Color3.new(1, 1, 1))
	aro.AnchorPoint = Vector2.new(0.5, 0.5)
	aro.Position = UDim2.fromScale(0.5, 0.5)
	aro.Size = UDim2.fromScale(0.72, 0.72)
	corner(aro, 999)
	local hueco = frame(icono, Color3.fromRGB(28, 28, 32))
	hueco.AnchorPoint = Vector2.new(0.5, 0.5)
	hueco.Position = UDim2.fromScale(0.5, 0.5)
	hueco.Size = UDim2.fromScale(0.34, 0.34)
	corner(hueco, 999)

	local function colocar()
		local inset = GuiService.TopbarInset
		local h = if inset.Height > 0 then inset.Height else 58
		local s = math.clamp(h - 14, 32, 44) -- barra nueva: 58 de alto y botones de 44
		b.Size = UDim2.fromOffset(s, s)
		b.Position = UDim2.fromOffset(inset.Min.X + 12, math.max(0, inset.Min.Y + h - s - 2))
	end
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(colocar)
	colocar()

	b.MouseEnter:Connect(function()
		b.BackgroundTransparency = 0.05
	end)
	b.MouseLeave:Connect(function()
		b.BackgroundTransparency = 0.17
	end)
	b.Activated:Connect(onClick)
	return gui
end

-- ===================== menú =====================
-- Misiones > pestañas (Historia, Golpes, Creativo, Guardadas) > carpetas (conjuntos, con imagen)
-- > carpeta abierta: lista de misiones a la izquierda e imagen grande de la elegida a la derecha.

local menuGui: ScreenGui
local contenido: Frame
local tabs: { [string]: TextButton } = {}
local xpLabel: TextLabel
local primerBoton: GuiObject? = nil
local carpeta: string? = nil -- conjunto abierto
local elegida: { [string]: string } = {} -- conjunto -> misión elegida

local function boton(parent: Instance, txt: string, a: Color3, b: Color3, fg: Color3): TextButton
	local btn = Instance.new("TextButton")
	btn.AutoButtonColor = true
	btn.BackgroundColor3 = Color3.new(1, 1, 1)
	btn.BorderSizePixel = 0
	btn.Font = BLACK
	btn.TextSize = 11
	btn.TextColor3 = fg
	btn.Text = txt
	btn.Size = UDim2.fromOffset(122, 30)
	btn.Selectable = true
	btn.Parent = parent
	corner(btn, 8)
	gradient(btn, a, b)
	return btn
end

-- imagen con recorte; sin imagen, un degradado azul/verde
local function imagen(parent: Instance, id: string?): ImageLabel
	local img = Instance.new("ImageLabel")
	img.BorderSizePixel = 0
	img.ScaleType = Enum.ScaleType.Crop
	img.Image = id or ""
	img.BackgroundColor3 = Color3.new(1, 1, 1)
	img.Parent = parent
	if not id or id == "" then
		gradient(img, Color3.fromRGB(28, 50, 96), Color3.fromRGB(18, 58, 58), 35)
	end
	return img
end

-- sombra hacia abajo para leer el texto sobre la imagen
local function velo(parent: Instance, desde: number)
	local v = frame(parent, PANEL, 0)
	v.Size = UDim2.fromScale(1, 1)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(desde, 1),
		NumberSequenceKeypoint.new(1, 0.08),
	})
	g.Parent = v
end

local function nombreFalta(reqs: { string }): string?
	for _, req in reqs do
		if (estado.completadas[req] or 0) <= 0 then
			local r = Catalogo.get(req)
			return r and r.nombre or req
		end
	end
	return nil
end

-- misiones visibles de un conjunto en la pestaña actual
local function misionesDe(c: Catalogo.Conjunto): { Catalogo.Mision }
	if modo ~= "guardadas" then
		return c.misiones
	end
	local out = {}
	for _, m in c.misiones do
		if table.find(estado.guardadas, m.id) then
			table.insert(out, m)
		end
	end
	return out
end

local function conjuntosDe(): { Catalogo.Conjunto }
	local out = {}
	for _, c in Catalogo.CONJUNTOS do
		local cm = if modo == "guardadas" then "creativo" else modo
		if c.modo == cm and #misionesDe(c) > 0 then
			table.insert(out, c)
		end
	end
	return out
end

local function hechasDe(lista: { Catalogo.Mision }): number
	local n = 0
	for _, m in lista do
		if (estado.completadas[m.id] or 0) > 0 then
			n += 1
		end
	end
	return n
end

local function barra(parent: Instance, frac: number): Frame
	local bar = frame(parent, Color3.new(1, 1, 1), 0.88)
	bar.Size = UDim2.new(1, 0, 0, 4)
	corner(bar, 2)
	local fill = frame(bar, Color3.new(1, 1, 1))
	fill.Size = UDim2.fromScale(frac, 1)
	fill.Visible = frac > 0
	corner(fill, 2)
	gradient(fill, ACCENT, BLUE)
	return bar
end

local render: () -> ()

local function vistaCarpetas()
	local modoInfo
	for _, m in Catalogo.MODOS do
		if m.id == modo then
			modoInfo = m
		end
	end
	local hint = label(
		contenido,
		if modo == "guardadas"
			then "Tus misiones guardadas de Creativo"
			else ("Elige una carpeta · %s jugadores"):format(
				if modoInfo and modoInfo.maxJugadores > 8
					then "hasta " .. modoInfo.maxJugadores
					else "1-" .. (modoInfo and modoInfo.maxJugadores or 8)
			),
		MEDIUM,
		10,
		MUTED
	)
	hint.Size = UDim2.new(1, 0, 0, 14)

	local scroll = Instance.new("ScrollingFrame")
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(0, 20)
	scroll.Size = UDim2.new(1, 0, 1, -20)
	scroll.ScrollBarThickness = 3
	scroll.ScrollBarImageColor3 = ACCENT
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.Selectable = false
	scroll.Parent = contenido
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(1 / 3, -7, 0, 122)
	grid.CellPadding = UDim2.fromOffset(10, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll

	local lista = conjuntosDe()
	if #lista == 0 then
		local vacio = label(
			scroll,
			if modo == "guardadas"
				then "Aún no has guardado misiones. En Creativo, abre una y pulsa Guardar."
				elseif modo == "creativo" then "Aún no hay actividades creativas (hasta 32 jugadores)."
				else "Aún no hay misiones aquí.",
			MEDIUM,
			11,
			MUTED
		)
		vacio.TextWrapped = true
		grid.CellSize = UDim2.new(1, 0, 0, 40)
		return
	end
	local total = math.max(3, #lista)
	for i = 1, total do
		local c = lista[i]
		local celda = frame(scroll, PANEL, 1)
		celda.LayoutOrder = i
		-- pestaña de la carpeta
		local oreja = frame(celda, if c then ACCENT else CARD, if c then 0.55 else 0.5)
		oreja.Size = UDim2.new(0.46, 0, 0, 14)
		corner(oreja, 6)
		local libre = c ~= nil and Catalogo.conjuntoLibre(c, estado.completadas)
		local cuerpo = Instance.new("TextButton")
		cuerpo.Text = ""
		cuerpo.AutoButtonColor = false
		cuerpo.BackgroundColor3 = CARD
		cuerpo.BackgroundTransparency = if c then 0 else 0.5
		cuerpo.BorderSizePixel = 0
		cuerpo.Position = UDim2.fromOffset(0, 8)
		cuerpo.Size = UDim2.new(1, 0, 1, -8)
		cuerpo.ClipsDescendants = true
		cuerpo.Selectable = c ~= nil
		cuerpo.Parent = celda
		corner(cuerpo, 11)
		local pad = frame(cuerpo, PANEL, 1)
		pad.Position = UDim2.fromOffset(11, 0)
		pad.Size = UDim2.new(1, -22, 1, -10)
		if not c or not libre then
			cuerpo.BackgroundTransparency = 0.55
			local k = label(pad, ("CONJUNTO %d"):format(i), BOLD, 9, ACCENT)
			k.Position = UDim2.fromOffset(0, 10)
			k.TextTransparency = 0.4
			local n = label(pad, if c then c.nombre:upper() else "PRÓXIMAMENTE", BLACK, 11, MUTED)
			n.Position = UDim2.fromOffset(0, 24)
			n.TextTruncate = Enum.TextTruncate.AtEnd
			local falta = if c
				then nombreFalta(c.requiere or {})
				else (if i > 1 and lista[i - 1] then lista[i - 1].nombre else nil)
			local l =
				label(pad, "🔒 " .. (if falta then "Termina " .. falta else "Bloqueado"), MEDIUM, 10, MUTED)
			l.Position = UDim2.fromOffset(0, 42)
			l.TextTransparency = 0.3
			continue
		end
		local conj = c :: Catalogo.Conjunto
		local img = imagen(cuerpo, conj.imagen)
		img.Size = UDim2.fromScale(1, 1)
		img.ZIndex = 0
		velo(cuerpo, 0.2)
		pad.ZIndex = 2
		local vis = misionesDe(conj)
		local hechas = hechasDe(vis)
		local k = label(pad, ("CONJUNTO %d"):format(i), BOLD, 9, ACCENT)
		k.AnchorPoint = Vector2.new(0, 1)
		k.Position = UDim2.new(0, 0, 1, -44)
		local n = label(pad, conj.nombre:upper(), BLACK, 14, TEXT)
		n.AnchorPoint = Vector2.new(0, 1)
		n.Position = UDim2.new(0, 0, 1, -24)
		n.TextTruncate = Enum.TextTruncate.AtEnd
		local b = barra(pad, if #vis > 0 then hechas / #vis else 0)
		b.AnchorPoint = Vector2.new(0, 1)
		b.Position = UDim2.new(0, 0, 1, -16)
		local p = label(pad, ("%d / %d"):format(hechas, #vis), MEDIUM, 10, MUTED)
		p.AnchorPoint = Vector2.new(0, 1)
		p.Position = UDim2.new(0, 0, 1, 0)
		local a = label(pad, "ABRIR ›", BOLD, 10, MUTED)
		a.AnchorPoint = Vector2.new(0, 1)
		a.Position = UDim2.new(0, 0, 1, 0)
		a.TextXAlignment = Enum.TextXAlignment.Right
		cuerpo.Activated:Connect(function()
			carpeta = conj.id
			render()
		end)
		primerBoton = primerBoton or cuerpo
	end
end

local function vistaCarpeta(c: Catalogo.Conjunto)
	local vis = misionesDe(c)
	local numConjunto = 0
	for _, x in Catalogo.CONJUNTOS do
		if x.modo == c.modo then
			numConjunto += 1
		end
		if x == c then
			break
		end
	end
	-- cabecera: volver, ruta y nombre, progreso
	local atras = Instance.new("TextButton")
	atras.Text = "‹"
	atras.Font = BOLD
	atras.TextSize = 18
	atras.TextColor3 = TEXT
	atras.BackgroundColor3 = Color3.new(1, 1, 1)
	atras.BackgroundTransparency = 0.92
	atras.Size = UDim2.fromOffset(24, 24)
	atras.Position = UDim2.fromOffset(0, 2)
	atras.Parent = contenido
	corner(atras, 999)
	atras.Activated:Connect(function()
		carpeta = nil
		render()
	end)
	local ruta = label(contenido, ("%s · CONJUNTO %d"):format(modo:upper(), numConjunto), MEDIUM, 9, MUTED)
	ruta.Position = UDim2.fromOffset(32, 0)
	ruta.Size = UDim2.new(1, -140, 0, 12)
	local titulo = label(contenido, c.nombre:upper(), BLACK, 14, TEXT)
	titulo.Position = UDim2.fromOffset(32, 11)
	titulo.Size = UDim2.new(1, -140, 0, 18)
	local prog = label(contenido, ("%d / %d completadas"):format(hechasDe(vis), #vis), MEDIUM, 10, MUTED)
	prog.TextXAlignment = Enum.TextXAlignment.Right
	prog.Position = UDim2.fromOffset(0, 8)

	-- elegida por defecto: la primera sin completar que esté libre, si no la primera
	local sel = elegida[c.id] and Catalogo.get(elegida[c.id])
	if not sel or not table.find(vis, sel) then
		sel = vis[1]
		for _, m in vis do
			if (estado.completadas[m.id] or 0) == 0 and Catalogo.desbloqueada(m.id, estado.completadas) then
				sel = m
				break
			end
		end
	end
	if estado.activa then
		for _, m in vis do
			if m.id == estado.activa then
				sel = m
			end
		end
	end

	-- lista a la izquierda
	local izq = Instance.new("ScrollingFrame")
	izq.BackgroundTransparency = 1
	izq.BorderSizePixel = 0
	izq.Position = UDim2.fromOffset(0, 36)
	izq.Size = UDim2.new(0, 134, 1, -36)
	izq.ScrollBarThickness = 2
	izq.ScrollBarImageColor3 = ACCENT
	izq.AutomaticCanvasSize = Enum.AutomaticSize.Y
	izq.CanvasSize = UDim2.new()
	izq.Selectable = false
	izq.Parent = contenido
	local ll = Instance.new("UIListLayout")
	ll.Padding = UDim.new(0, 6)
	ll.SortOrder = Enum.SortOrder.LayoutOrder
	ll.Parent = izq
	for i, m in vis do
		local libre = Catalogo.desbloqueada(m.id, estado.completadas)
		local on = m == sel
		local it = Instance.new("TextButton")
		it.Text = ""
		it.AutoButtonColor = false
		it.LayoutOrder = i
		it.BackgroundColor3 = if on then Color3.fromRGB(26, 74, 72) else CARD
		it.BackgroundTransparency = if on then 0 elseif libre then 0.45 else 0.7
		it.Size = UDim2.new(1, -4, 0, 38)
		it.Parent = izq
		corner(it, 9)
		if on then
			gradient(it, Color3.new(1, 1, 1), Color3.fromRGB(110, 150, 220))
			local lb = frame(it, ACCENT)
			lb.Size = UDim2.new(0, 3, 1, 0)
		end
		local n = label(it, tostring(i), BLACK, 10, if libre then DARK else Color3.fromRGB(207, 216, 234))
		n.BackgroundTransparency = 0
		n.BackgroundColor3 = if libre then ACCENT else Color3.fromRGB(58, 72, 102)
		n.TextXAlignment = Enum.TextXAlignment.Center
		n.Size = UDim2.fromOffset(20, 20)
		n.Position = UDim2.new(0, 8, 0.5, -10)
		corner(n, 999)
		local t = label(it, m.nombre, BOLD, 11, TEXT)
		t.Position = UDim2.fromOffset(34, 5)
		t.Size = UDim2.new(1, -38, 0, 14)
		t.TextTruncate = Enum.TextTruncate.AtEnd
		local falta = nombreFalta(m.requiere)
		local sub = label(
			it,
			if falta and not libre
				then "🔒 Completa " .. falta
				elseif (estado.completadas[m.id] or 0) > 0 then "✓ Completada"
				elseif m.tipo == "online" then "Online"
				else "Actividad",
			MEDIUM,
			9,
			MUTED
		)
		sub.Position = UDim2.fromOffset(34, 20)
		sub.Size = UDim2.new(1, -38, 0, 12)
		sub.TextTruncate = Enum.TextTruncate.AtEnd
		if not libre then
			t.TextTransparency = 0.45
			n.BackgroundTransparency = 0.3
		end
		it.Activated:Connect(function()
			elegida[c.id] = m.id
			render()
		end)
	end
	if not sel then
		return
	end
	local m = sel :: Catalogo.Mision

	-- imagen grande de la misión
	local der = frame(contenido, PANEL, 1)
	der.Position = UDim2.fromOffset(144, 36)
	der.Size = UDim2.new(1, -144, 1, -36)
	local caja = Instance.new("Frame")
	caja.BackgroundTransparency = 1
	caja.Size = UDim2.new(1, 0, 1, -40)
	caja.ClipsDescendants = true
	caja.Parent = der
	local img = imagen(caja, m.imagen or c.imagen)
	img.Size = UDim2.fromScale(1, 1)
	img.ZIndex = 0
	corner(img, 10)
	local veloImg = frame(caja, PANEL, 1)
	veloImg.Size = UDim2.fromScale(1, 1)
	corner(veloImg, 10)
	velo(veloImg, 0.45)
	local numero = table.find(c.misiones, m) or 1
	local tipo = if m.tipo == "online"
		then "ONLINE · EN EL JUEGO"
		else ("ACTIVIDAD · %d-%d PERSONAS"):format(
			(m.jugadores or { 1, 1 })[1],
			(m.jugadores or { 1, 1 })[2]
		)
	local chip = pill(caja, tipo, PANEL, TEXT)
	chip.BackgroundTransparency = 0.2
	chip.Position = UDim2.fromOffset(8, 8)
	chip.ZIndex = 2
	local sup = label(caja, ("%s · MISIÓN %d"):format(c.nombre:upper(), numero), BOLD, 9, ACCENT)
	sup.AnchorPoint = Vector2.new(0, 1)
	sup.Position = UDim2.new(0, 12, 1, -28)
	sup.ZIndex = 2
	local grande = label(caja, m.nombre:upper(), BLACK, 18, TEXT)
	grande.AnchorPoint = Vector2.new(0, 1)
	grande.Position = UDim2.new(0, 12, 1, -6)
	grande.Size = UDim2.new(1, -24, 0, 22)
	grande.TextTruncate = Enum.TextTruncate.AtEnd
	grande.ZIndex = 2

	-- premio y botón
	local veces = estado.completadas[m.id] or 0
	local paga = veces == 0 or m.pagaAlRepetir
	local premio = Instance.new("TextLabel")
	premio.BackgroundTransparency = 1
	premio.RichText = true
	premio.Font = MEDIUM
	premio.TextSize = 10
	premio.TextColor3 = MUTED
	premio.TextXAlignment = Enum.TextXAlignment.Left
	premio.AnchorPoint = Vector2.new(0, 1)
	premio.Position = UDim2.new(0, 0, 1, -8)
	premio.Size = UDim2.new(1, -130, 0, 16)
	premio.Text = if paga and (m.premio.dinero > 0 or m.premio.xp > 0)
		then ('Premio  <font color="#7DFFC8" face="GothamBlack" size="12">+$%d · +%d XP</font>'):format(
			m.premio.dinero,
			m.premio.xp
		)
		elseif veces > 0 then "Ya cobrada: al repetirla no paga"
		else ""
	premio.Parent = der

	local acciones = frame(der, PANEL, 1)
	acciones.AnchorPoint = Vector2.new(1, 1)
	acciones.Position = UDim2.new(1, 0, 1, 0)
	acciones.Size = UDim2.fromOffset(260, 30)
	local al = Instance.new("UIListLayout")
	al.FillDirection = Enum.FillDirection.Horizontal
	al.HorizontalAlignment = Enum.HorizontalAlignment.Right
	al.Padding = UDim.new(0, 6)
	al.Parent = acciones

	if c.modo == "creativo" then
		local guardada = table.find(estado.guardadas, m.id) ~= nil
		local g = boton(acciones, if guardada then "★ GUARDADA" else "☆ GUARDAR", CARD, CARD, TEXT)
		g.Size = UDim2.fromOffset(96, 30)
		g.Activated:Connect(function()
			Net.get("Mision"):FireServer("guardar", m.id)
		end)
	end

	local libre = Catalogo.desbloqueada(m.id, estado.completadas)
	local function aviso(txt: string)
		local l = label(acciones, txt, MEDIUM, 10, MUTED)
		l.Size = UDim2.fromOffset(150, 30)
		l.TextXAlignment = Enum.TextXAlignment.Right
	end
	if estado.activa == m.id then
		local b = boton(acciones, "SALIR DE LA MISIÓN", RED, Color3.fromRGB(255, 140, 110), DARK)
		b.Activated:Connect(function()
			Net.get("Mision"):FireServer("salir")
		end)
		primerBoton = b
	elseif not libre then
		aviso("🔒 Completa " .. (nombreFalta(m.requiere) or ""))
	elseif not m.disponible then
		aviso("Próximamente")
	elseif veces > 0 and not m.repetible then
		aviso("✓ Completada")
	else
		local b =
			boton(acciones, if veces > 0 then "REPETIR MISIÓN" else "INICIAR MISIÓN", ACCENT, CYAN, DARK)
		if estado.activa then
			b.AutoButtonColor = false
			b.BackgroundTransparency = 0.6
		end
		b.Activated:Connect(function()
			if estado.activa then
				return
			end
			Net.get("Mision"):FireServer("iniciar", m.id)
			AjustesController.cerrar()
		end)
		primerBoton = b
	end
end

render = function()
	if not contenido then
		return
	end
	for _, ch in contenido:GetChildren() do
		ch:Destroy()
	end
	primerBoton = nil
	for id, t in tabs do
		local on = id == modo
		t.BackgroundTransparency = if on then 0.8 else 0.94
		t.TextColor3 = if on then Color3.fromRGB(125, 255, 200) else MUTED
		local linea = t:FindFirstChild("Linea") :: Frame?
		if linea then
			linea.Visible = on
		end
	end
	xpLabel.Text = ("XP  %d"):format(estado.xp)
	local abiertoC: Catalogo.Conjunto? = nil
	for _, x in conjuntosDe() do
		if x.id == carpeta then
			abiertoC = x
		end
	end
	if abiertoC and Catalogo.conjuntoLibre(abiertoC, estado.completadas) then
		vistaCarpeta(abiertoC)
	else
		carpeta = nil
		vistaCarpetas()
	end
	if abierto and GuiService.SelectedObject ~= nil and primerBoton then
		GuiService.SelectedObject = primerBoton
	end
end

local function crearMenu()
	menuGui = Instance.new("ScreenGui")
	menuGui.Name = "LaCityAjustes"
	menuGui.ResetOnSpawn = false
	menuGui.IgnoreGuiInset = true
	menuGui.DisplayOrder = 29
	menuGui.Enabled = false
	menuGui.Parent = player:WaitForChild("PlayerGui")

	-- fondo: oscurece el juego y cierra al tocar fuera
	local fondo = Instance.new("TextButton")
	fondo.Text = ""
	fondo.AutoButtonColor = false
	fondo.Selectable = false
	fondo.Modal = true -- libera el ratón en primera persona
	fondo.BackgroundColor3 = Color3.fromRGB(4, 8, 20)
	fondo.BackgroundTransparency = 0.45
	fondo.Size = UDim2.fromScale(1, 1)
	fondo.Parent = menuGui
	fondo.Activated:Connect(function()
		AjustesController.cerrar()
	end)

	-- borde con degradado aurora = marco de color + panel encima
	local marco = frame(menuGui, Color3.new(1, 1, 1))
	marco.AnchorPoint = Vector2.new(0.5, 0.5)
	marco.Position = UDim2.new(0.5, 0, 0.5, 18)
	marco.Size = UDim2.fromOffset(564, 304)
	marco.Active = true
	corner(marco, 15)
	gradient(marco, ACCENT, BLUE, 30)
	local escala = Instance.new("UIScale")
	escala.Parent = marco
	local function reescalar()
		local cam = workspace.CurrentCamera
		local vp = cam and cam.ViewportSize or Vector2.new(852, 393)
		escala.Scale = math.clamp(math.min((vp.Y - 40) / 330, vp.X / 620), 0.7, 1.6)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(reescalar)
	reescalar()

	local panel = frame(marco, PANEL, 0.03)
	panel.Position = UDim2.fromOffset(2, 2)
	panel.Size = UDim2.new(1, -4, 1, -4)
	corner(panel, 13)

	-- columna de secciones
	local side = frame(panel, PANEL, 1)
	side.Size = UDim2.new(0, 120, 1, 0)
	local sep = frame(panel, Color3.fromRGB(120, 170, 255), 0.85)
	sep.Position = UDim2.fromOffset(120, 0)
	sep.Size = UDim2.new(0, 1, 1, 0)
	local logo = label(side, "AJUSTES", BLACK, 13, ACCENT)
	logo.Position = UDim2.fromOffset(16, 14)
	local sec = frame(side, Color3.new(1, 1, 1))
	sec.Position = UDim2.fromOffset(10, 42)
	sec.Size = UDim2.new(1, -20, 0, 34)
	corner(sec, 9)
	gradient(sec, Color3.fromRGB(26, 74, 72), Color3.fromRGB(16, 34, 66))
	local secBarra = frame(sec, ACCENT)
	secBarra.Size = UDim2.new(0, 3, 1, 0)
	local secTxt = label(sec, "⚑  Misiones", BOLD, 12, TEXT)
	secTxt.Position = UDim2.fromOffset(12, 7)
	xpLabel = label(side, "XP  0", BOLD, 11, MUTED)
	xpLabel.Position = UDim2.new(0, 16, 1, -28)

	-- contenido
	local main = frame(panel, PANEL, 1)
	main.Position = UDim2.fromOffset(121, 0)
	main.Size = UDim2.new(1, -121, 1, 0)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 14)
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.PaddingBottom = UDim.new(0, 12)
	pad.Parent = main
	label(main, "MISIONES", BLACK, 16, TEXT)

	local cerrar = Instance.new("TextButton")
	cerrar.Text = "✕"
	cerrar.Font = BOLD
	cerrar.TextSize = 14
	cerrar.TextColor3 = TEXT
	cerrar.BackgroundColor3 = Color3.new(1, 1, 1)
	cerrar.BackgroundTransparency = 0.92
	cerrar.AnchorPoint = Vector2.new(1, 0)
	cerrar.Position = UDim2.new(1, 0, 0, -4)
	cerrar.Size = UDim2.fromOffset(26, 26)
	cerrar.Parent = main
	corner(cerrar, 999)
	cerrar.Activated:Connect(function()
		AjustesController.cerrar()
	end)

	local barraTabs = frame(main, PANEL, 1)
	barraTabs.Position = UDim2.fromOffset(0, 26)
	barraTabs.Size = UDim2.new(1, 0, 0, 24)
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal
	tl.Padding = UDim.new(0, 6)
	tl.SortOrder = Enum.SortOrder.LayoutOrder
	tl.Parent = barraTabs
	for i, m in Catalogo.MODOS do
		local t = Instance.new("TextButton")
		t.LayoutOrder = i
		t.AutomaticSize = Enum.AutomaticSize.X
		t.Size = UDim2.new(0, 0, 1, 0)
		t.BackgroundColor3 = Color3.new(1, 1, 1)
		t.Font = BLACK
		t.TextSize = 10
		t.Text = m.nombre:upper()
		t.Parent = barraTabs
		corner(t, 8)
		local tp = Instance.new("UIPadding")
		tp.PaddingLeft = UDim.new(0, 10)
		tp.PaddingRight = UDim.new(0, 10)
		tp.Parent = t
		local linea = frame(t, ACCENT)
		linea.Name = "Linea"
		linea.AnchorPoint = Vector2.new(0, 1)
		linea.Position = UDim2.new(0, -10, 1, 0)
		linea.Size = UDim2.new(1, 20, 0, 2)
		tabs[m.id] = t
		t.Activated:Connect(function()
			modo = m.id
			carpeta = nil
			render()
		end)
	end

	contenido = frame(main, PANEL, 1)
	contenido.Position = UDim2.fromOffset(0, 58)
	contenido.Size = UDim2.new(1, 0, 1, -58)
end

function AjustesController.abrir()
	abierto = true
	menuGui.Enabled = true
	Net.get("Mision"):FireServer("estado")
	render()
	if UserInputService.GamepadEnabled and primerBoton then
		GuiService.SelectedObject = primerBoton
	end
end

function AjustesController.cerrar()
	abierto = false
	menuGui.Enabled = false
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(menuGui) then
		GuiService.SelectedObject = nil
	end
end

-- ===================== durante la misión: objetivo y marca =====================

local banner: Frame
local bannerTitulo: TextLabel
local bannerTexto: TextLabel
local marca: Part? = nil
local marcaDist: TextLabel? = nil

local function crearBanner()
	local gui = Instance.new("ScreenGui")
	gui.Name = "LaCityMision"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")
	banner = frame(gui, PANEL, 0.2)
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, 8)
	banner.Size = UDim2.fromOffset(260, 44)
	banner.Visible = false
	corner(banner, 10)
	local stroke = Instance.new("UIStroke")
	stroke.Color = ACCENT
	stroke.Transparency = 0.4
	stroke.Parent = banner
	bannerTitulo = label(banner, "", BOLD, 9, ACCENT)
	bannerTitulo.TextXAlignment = Enum.TextXAlignment.Center
	bannerTitulo.Position = UDim2.fromOffset(0, 6)
	bannerTexto = label(banner, "", BLACK, 13, TEXT)
	bannerTexto.TextXAlignment = Enum.TextXAlignment.Center
	bannerTexto.Position = UDim2.fromOffset(0, 20)
end

local function quitarMarca()
	if marca then
		marca:Destroy()
		marca = nil
		marcaDist = nil
	end
end

local function ponerMarca(pos: Vector3)
	quitarMarca()
	local p = Instance.new("Part")
	p.Name = "MarcaMision"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = Enum.PartType.Cylinder
	p.Material = Enum.Material.Neon
	p.Color = ACCENT
	p.Transparency = 0.55
	p.Size = Vector3.new(80, 18, 18) -- cilindro tumbado en X: lo ponemos de pie
	p.CFrame = CFrame.new(pos + Vector3.new(0, 40, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local bb = Instance.new("BillboardGui")
	bb.AlwaysOnTop = true
	bb.Size = UDim2.fromOffset(120, 24)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 46, 0)
	bb.Parent = p
	local t = label(bb, "", BLACK, 14, ACCENT)
	t.TextXAlignment = Enum.TextXAlignment.Center
	t.TextStrokeTransparency = 0.3
	t.Size = UDim2.fromScale(1, 1)
	marcaDist = t
	p.Parent = workspace
	marca = p
end

local function actualizarMision()
	local m = estado.activa and Catalogo.get(estado.activa)
	if not m then
		banner.Visible = false
		quitarMarca()
		return
	end
	local c = Catalogo.conjunto(m.id)
	banner.Visible = true
	bannerTitulo.Text = ((c and c.nombre or "") .. " · " .. m.nombre):upper()
	local obj = estado.objetivo
	bannerTexto.Text = obj and obj.texto or ""
	if obj and obj.pos then
		if not marca or (marca.Position - obj.pos - Vector3.new(0, 40, 0)).Magnitude > 1 then
			ponerMarca(obj.pos)
		end
	else
		quitarMarca()
	end
end

function AjustesController.start()
	crearMenu()
	crearBanner()
	crearBoton(function()
		if abierto then
			AjustesController.cerrar()
		else
			AjustesController.abrir()
		end
	end)

	Net.get("MisionEstado").OnClientEvent:Connect(function(nuevo: any)
		if type(nuevo) ~= "table" then
			return
		end
		estado = {
			cargado = true,
			xp = tonumber(nuevo.xp) or 0,
			completadas = if type(nuevo.completadas) == "table" then nuevo.completadas else {},
			guardadas = if type(nuevo.guardadas) == "table" then nuevo.guardadas else {},
			activa = nuevo.activa,
			objetivo = nuevo.objetivo,
		}
		if abierto then
			render()
		end
		actualizarMision()
	end)

	-- Mando: Y abre y cierra; B cierra con el menú abierto
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.ButtonY and not processed then
			if abierto then
				AjustesController.cerrar()
			else
				AjustesController.abrir()
			end
		elseif input.KeyCode == Enum.KeyCode.ButtonB and abierto then
			AjustesController.cerrar()
		end
	end)

	-- distancia a la marca (en metros, 4,8 studs = 1 m)
	RunService.Heartbeat:Connect(function()
		local ch = player.Character
		local root = ch and ch:FindFirstChild("HumanoidRootPart") :: BasePart?
		if marca and marcaDist and root then
			local d = (marca.Position - Vector3.new(0, 40, 0) - root.Position).Magnitude / 4.8
			marcaDist.Text = ("%d m"):format(math.floor(d))
		end
	end)

	Net.get("Mision"):FireServer("estado")
end

return AjustesController
