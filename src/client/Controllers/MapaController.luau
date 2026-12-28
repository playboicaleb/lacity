--!strict
-- Mapa completo y GPS (Caleb, 2026-12-27). Se abre con M (Select en mando) o tocando el minimapa.
-- Estilo propio de La City (Caleb pidió que no se pareciera a GTA): colores de aurora boreal con el
-- azul de base (paleta de día y de noche), bordes con degradado de aurora, placa «LA CITY».
-- Se puede MANEJAR con el mapa abierto: no bloquea los controles ni oscurece la pantalla y el mapa
-- sigue al jugador hasta que lo arrastras (◎ vuelve a seguirlo). El mapa se ve sólido.
-- Tocar/clic en el mapa marca el destino y el GPS calcula la ruta SOLO por calles
-- (Shared/Mapa/Grafo). Sin iconos de lugares por ahora.
-- Datos: ReplicatedStorage.MiniMap / MiniMapCruces (MapService) y MapaFondo / MapaEdificios
-- (MapaService). El minimapa del HUD usa fill() y la ruta de aquí.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage.Shared
local Grafo = require(Shared.Mapa.Grafo)
local Fondo = require(Shared.Mapa.Fondo)
local Core = require(Shared.Physics.Core)

local player = Players.LocalPlayer

local MapaController = {}

-- Colores de aurora boreal (Caleb, 2026-12-27): de NOCHE la opción A (azul marino, calles azul
-- hielo) y de DÍA la B (azul hielo, calles blancas). La placa, los botones y el aro no cambian:
-- azul muy oscuro con un degradado de aurora (solo azul y verde, sin morado) que se mueve despacio.
MapaController.PALETTES = {
	noche = {
		water = Color3.fromRGB(10, 30, 72),
		L = Color3.fromRGB(26, 44, 80),
		S = Color3.fromRGB(44, 64, 104),
		G = Color3.fromRGB(18, 64, 70),
		road = Color3.fromRGB(196, 228, 255),
		casing = Color3.fromRGB(70, 110, 170),
		building = Color3.fromRGB(58, 88, 134),
		entrable = Color3.fromRGB(8, 12, 28),
		route = Color3.fromRGB(64, 255, 170),
	},
	dia = {
		water = Color3.fromRGB(22, 98, 168),
		L = Color3.fromRGB(196, 218, 236),
		S = Color3.fromRGB(226, 222, 206),
		G = Color3.fromRGB(128, 190, 176),
		road = Color3.fromRGB(255, 255, 255),
		casing = Color3.fromRGB(140, 170, 205),
		building = Color3.fromRGB(122, 152, 196),
		entrable = Color3.fromRGB(18, 30, 66),
		route = Color3.fromRGB(40, 224, 150),
	},
}
MapaController.COLORS = {
	accent = Color3.fromRGB(64, 255, 170), -- verde aurora
	text = Color3.fromRGB(240, 248, 255),
	panel = Color3.fromRGB(8, 14, 32),
}
for k, v in MapaController.PALETTES.dia do
	MapaController.COLORS[k] = v
end
MapaController.theme = "dia"

local AURORA = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(64, 255, 170)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(40, 130, 255)),
})
local gradients: { UIGradient } = {}
-- Borde con el degradado de aurora (se mueve en start()).
function MapaController.aurora(stroke: UIStroke)
	local g = Instance.new("UIGradient")
	g.Color = AURORA
	g.Parent = stroke
	table.insert(gradients, g)
end

local C = MapaController.COLORS

-- Capas: suelo, calles, edificios y ruta, una encima de otra separadas por `gap` (en studs del
-- visor). El mapa se dibuja diminuto (scale) para que la cámara quede cerca: así la profundidad
-- tiene precisión de sobra y las capas no parpadean, y la perspectiva casi no las desplaza.

local graph: Grafo.Graph? = nil
local dataListeners: { () -> () } = {}
local routeListeners: { () -> () } = {}
local arriveListeners: { () -> () } = {}

local waypoint: Vector2? = nil
local route: { { number } }? = nil
local routeLength = 0

local function emit(list: { () -> () })
	for _, fn in list do
		task.spawn(fn)
	end
end

local function value(name: string): string?
	local v = ReplicatedStorage:FindFirstChild(name)
	return if v and v:IsA("StringValue") and v.Value ~= "" then v.Value else nil
end

-- Pieza plana y fina (sin sombras ni colisión: solo se ve dentro de un ViewportFrame).
local function slab(parent: Instance, cf: CFrame, size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

local function disc(parent: Instance, x: number, y: number, z: number, d: number, t: number, color: Color3)
	local p =
		slab(parent, CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(t, d, d), color)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Dibuja suelo, calles y edificios en `parent` (un Model dentro de un ViewportFrame).
-- scale: studs del mapa -> studs del visor. roadMin: ancho mínimo de calle en studs del mapa.
function MapaController.fill(parent: Instance, scale: number, gap: number, roadMin: number?)
	parent:ClearAllChildren()
	local t = gap / 2
	local ground = value("MapaFondo")
	if ground then
		local g = Fondo.parse(ground, { W = true })
		if g then
			for _, r in g.rects do
				slab(
					parent,
					CFrame.new(r.x * scale, 0, r.z * scale),
					Vector3.new(r.w * scale, t, r.d * scale),
					C[r.k] or C.L
				)
			end
		end
	end
	local g = graph
	if g then
		local minW = roadMin or 10
		local all = table.clone(g.segs)
		for _, s in g.spokes do
			table.insert(all, s)
		end
		-- dos pasadas: borde tostado (más ancho, debajo) y calzada blanca encima
		for pass = 1, 2 do
			local y = pass * gap
			local extra = if pass == 1 then math.max(6, minW * 0.35) else 0
			for _, s in all do
				local ax, az, bx, bz = s[1], s[2], s[3], s[4]
				local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
				if len > 0.5 then
					local w = math.max(minW, s[5]) + extra
					local a = Vector3.new(ax * scale, y, az * scale)
					local b = Vector3.new(bx * scale, y, bz * scale)
					-- un poco más largo para tapar la junta con el tramo siguiente
					slab(
						parent,
						CFrame.lookAt((a + b) / 2, b),
						Vector3.new(w * scale, t, (len + w * 0.5) * scale),
						if pass == 1 then C.casing else C.road
					)
				end
			end
		end
		for _, j in g.cruces do
			-- círculo del ancho de la calle que llega (redondea la junta; no un borrón del tamaño
			-- de todo el cruce)
			local d = math.max(minW, math.min(j[3] * 2, j[4] or j[3] * 2))
			disc(parent, j[1] * scale, 2 * gap, j[2] * scale, d * scale, t, C.road)
		end
	end
	local buildings = value("MapaEdificios")
	if buildings then
		for line in buildings:gmatch("[^;]+") do
			local x, z, w, d, yaw, e = line:match("(-?%d+),(-?%d+),(%d+),(%d+),(-?[%d.]+),(%d)")
			if x then
				slab(
					parent,
					CFrame.new((tonumber(x) :: number) * scale, 3 * gap, (tonumber(z) :: number) * scale)
						* CFrame.Angles(0, tonumber(yaw) :: number, 0),
					Vector3.new((tonumber(w) :: number) * scale, t, (tonumber(d) :: number) * scale),
					if e == "1" then C.entrable else C.building
				)
			end
		end
	end
end

-- Ruta rosa en `parent` (se vuelve a crear cada vez que cambia).
function MapaController.drawRoute(parent: Instance, scale: number, gap: number, width: number)
	parent:ClearAllChildren()
	local pts = route
	if not pts then
		return
	end
	local y = 4 * gap
	local t = gap / 2
	for k = 2, #pts do
		local a = Vector3.new(pts[k - 1][1] * scale, y, pts[k - 1][2] * scale)
		local b = Vector3.new(pts[k][1] * scale, y, pts[k][2] * scale)
		local len = (b - a).Magnitude
		if len > 0.01 then
			slab(
				parent,
				CFrame.lookAt((a + b) / 2, b),
				Vector3.new(width * scale, t, len + width * scale),
				C.route
			)
		end
	end
end

function MapaController.onData(fn: () -> ())
	table.insert(dataListeners, fn)
end
function MapaController.onRoute(fn: () -> ())
	table.insert(routeListeners, fn)
end
function MapaController.onArrive(fn: () -> ())
	table.insert(arriveListeners, fn)
end

function MapaController.getRoute(): ({ { number } }?, number, Vector2?)
	return route, routeLength, waypoint
end

local function rootPosition(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return if root then root.Position else nil
end

local function recompute()
	local g = graph
	local wp = waypoint
	local p = rootPosition()
	if not g or not wp or not p then
		route, routeLength = nil, 0
		emit(routeListeners)
		return
	end
	local pts, len = Grafo.route(g, p.X, p.Z, wp.X, wp.Y)
	if pts then
		-- empieza en el jugador
		table.insert(pts, 1, { p.X, p.Z })
		len += math.sqrt((pts[2][1] - p.X) ^ 2 + (pts[2][2] - p.Z) ^ 2)
	end
	route, routeLength = pts, len
	emit(routeListeners)
end

-- Destino: se pega al punto de calle más cercano (el GPS no va por lo que no es calle).
function MapaController.setWaypoint(x: number, z: number)
	local g = graph
	if g then
		local e, _, qx, qz = Grafo.nearest(g, x, z)
		if e then
			x, z = qx, qz
		end
	end
	waypoint = Vector2.new(x, z)
	recompute()
end

function MapaController.clearWaypoint()
	waypoint = nil
	route, routeLength = nil, 0
	emit(routeListeners)
end

function MapaController.formatDistance(studs: number): string
	local m = Core.meters(studs)
	if m >= 1000 then
		return ("%.1f km"):format(m / 1000)
	end
	return ("%d m"):format(math.floor(m / 10 + 0.5) * 10)
end

local function loadData()
	local function rebuild()
		local roads = value("MiniMap")
		if roads then
			graph = Grafo.build(roads, value("MiniMapCruces"))
		end
		emit(dataListeners)
		if waypoint then
			recompute()
		end
	end
	local pending = false
	local function later()
		if pending then
			return
		end
		pending = true
		task.delay(0.5, function()
			pending = false
			rebuild()
		end)
	end
	local watched: { [string]: boolean } = {}
	local function watch(child: Instance)
		if child:IsA("StringValue") and not watched[child.Name] then
			local n = child.Name
			if n == "MiniMap" or n == "MiniMapCruces" or n == "MapaFondo" or n == "MapaEdificios" then
				watched[n] = true
				child:GetPropertyChangedSignal("Value"):Connect(later)
				later()
			end
		end
	end
	for _, child in ReplicatedStorage:GetChildren() do
		watch(child)
	end
	ReplicatedStorage.ChildAdded:Connect(watch)
end

---------------------------------------------------------------------------------------------------
-- Pantalla del mapa completo

-- Con todo el mapa a la vista la cámara queda a ~15 studs del visor y a ~0,7 con el zoom máximo.
-- No alejarla más: en el iPhone las capas (suelo, calles, edificios) se funden y el suelo no sale.
local SCALE = 0.001
local GAP = 0.003
local FOV = 40
local TAN = math.tan(math.rad(FOV / 2))

local gui: ScreenGui
local view: ViewportFrame
local camera: Camera
local world: Model
local routeLayer: Model
local meMarker: Frame
local meArrow: TextLabel
local pin: Frame
local info: TextLabel
local clearButton: TextButton
local scaleBar: Frame
local scaleLabel: TextLabel

local isOpen = false
local follow = true -- el mapa sigue al jugador hasta que lo arrastras
local center = Vector2.zero -- centro de la vista (studs del mapa)
local halfH = 1500 -- media altura visible (studs del mapa)
local minHalf, maxHalf = 250, 6000
local drawnRouteWidth = 0

local function bounds(): (number, number, number, number)
	local g = graph
	if g then
		return g.minX, g.maxX, g.minZ, g.maxZ
	end
	return -4000, 4000, -4000, 4000
end

local function studsPerPixel(): number
	return 2 * halfH / math.max(1, view.AbsoluteSize.Y)
end

local function clampView()
	local x0, x1, z0, z1 = bounds()
	local fitHalf =
		math.max((z1 - z0) / 2, (x1 - x0) / 2 * view.AbsoluteSize.Y / math.max(1, view.AbsoluteSize.X))
	maxHalf = fitHalf * 1.25
	halfH = math.clamp(halfH, minHalf, maxHalf)
	center = Vector2.new(math.clamp(center.X, x0, x1), math.clamp(center.Y, z0, z1))
end

local function toWorld(screen: Vector2): Vector2
	local rel = screen - view.AbsolutePosition - view.AbsoluteSize / 2
	return center + rel * studsPerPixel()
end

local function toScreen(x: number, z: number): Vector2
	return (Vector2.new(x, z) - center) / studsPerPixel() + view.AbsoluteSize / 2
end

local function redrawRoute()
	-- 5 píxeles de ancho a cualquier zoom
	drawnRouteWidth = 5 * studsPerPixel()
	MapaController.drawRoute(routeLayer, SCALE, GAP, drawnRouteWidth)
end

local function updateCamera()
	clampView()
	local h = halfH * SCALE / TAN
	local c = Vector3.new(center.X * SCALE, 0, center.Y * SCALE)
	-- norte arriba: la pantalla mira hacia -Z
	camera.CFrame = CFrame.lookAt(c + Vector3.new(0, h, 0), c, Vector3.new(0, 0, -1))
	if route and math.abs(drawnRouteWidth - 5 * studsPerPixel()) > drawnRouteWidth * 0.25 then
		redrawRoute()
	end
	-- escala: un tramo redondo de unos 110 píxeles
	local meters = Core.meters(110 * studsPerPixel())
	local nice = 10
	for _, n in { 10, 25, 50, 100, 250, 500, 1000, 2000, 5000 } do
		if n <= meters then
			nice = n
		end
	end
	scaleBar.Size = UDim2.fromOffset(math.floor(nice * Core.studsPerMeter / studsPerPixel()), 3)
	scaleLabel.Text = if nice >= 1000 then ("%d km"):format(nice // 1000) else ("%d m"):format(nice)
end

local function zoomAt(factor: number, screen: Vector2?)
	local before = if screen then toWorld(screen) else center
	halfH = math.clamp(halfH * factor, minHalf, maxHalf)
	if screen then
		-- el punto bajo el dedo/cursor se queda quieto
		local after = toWorld(screen)
		center += before - after
	end
	updateCamera()
end

local function label(parent: Instance, txt: string, size: number, bold: boolean?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = if bold then Enum.Font.GothamBold else Enum.Font.GothamMedium
	l.TextSize = size
	l.TextColor3 = C.text
	l.Text = txt
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Size = UDim2.new(1, 0, 0, size + 6)
	l.Parent = parent
	return l
end

local function roundButton(parent: Instance, txt: string, size: Vector2): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(size.X, size.Y)
	b.BackgroundColor3 = C.panel
	b.BackgroundTransparency = 0.15
	b.AutoButtonColor = true
	b.Font = Enum.Font.GothamBold
	b.TextSize = 15
	b.TextColor3 = C.text
	b.Text = txt
	b.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = b
	MapaController.aurora(stroke)
	return b
end

local function swatch(parent: Instance, color: Color3, txt: string, round: boolean?)
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromOffset(28 + #txt * 7, 20)
	row.Parent = parent
	local s = Instance.new("Frame")
	s.Size = UDim2.fromOffset(14, 14)
	s.Position = UDim2.fromOffset(0, 3)
	s.BackgroundColor3 = color
	s.BorderSizePixel = 0
	s.Parent = row
	local corner = Instance.new("UICorner")
	corner.CornerRadius = if round then UDim.new(1, 0) else UDim.new(0, 3)
	corner.Parent = s
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Transparency = 0.5
	stroke.Parent = s
	local l = label(row, txt, 13)
	l.Position = UDim2.fromOffset(22, 0)
	l.Size = UDim2.new(1, -22, 1, 0)
end

local function marker(parent: Instance, color: Color3, size: number): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Size = UDim2.fromOffset(size, size)
	f.BackgroundColor3 = color
	f.ZIndex = 5
	f.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = f
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 2
	stroke.Parent = f
	return f
end

local function buildGui()
	gui = Instance.new("ScreenGui")
	gui.Name = "Mapa"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	-- por DEBAJO del HUD y de los controles táctiles: con el mapa abierto se sigue manejando
	gui.DisplayOrder = -1
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	view = Instance.new("ViewportFrame")
	view.Name = "Vista"
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundColor3 = C.water -- sólido (Caleb); se sigue manejando porque no bloquea controles
	view.BackgroundTransparency = 0
	view.BorderSizePixel = 0
	view.Ambient = Color3.new(1, 1, 1)
	view.LightColor = Color3.new(0, 0, 0)
	view.Active = true
	view.Parent = gui
	camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = view
	view.CurrentCamera = camera
	world = Instance.new("Model")
	world.Name = "Mundo"
	world.Parent = view
	routeLayer = Instance.new("Model")
	routeLayer.Name = "Ruta"
	routeLayer.Parent = view

	pin = marker(view, C.route, 18)
	pin.Visible = false
	meMarker = marker(view, C.panel, 24)
	meArrow = Instance.new("TextLabel")
	meArrow.BackgroundTransparency = 1
	meArrow.Size = UDim2.fromScale(1, 1)
	meArrow.Font = Enum.Font.GothamBlack
	meArrow.Text = "▲"
	meArrow.TextSize = 12
	meArrow.TextColor3 = C.accent
	meArrow.ZIndex = 6
	meArrow.Parent = meMarker

	-- arriba a la izquierda: placa con el nombre de la ciudad y el destino
	local top = Instance.new("Frame")
	top.Position = UDim2.fromOffset(20, 60)
	top.Size = UDim2.fromOffset(250, 62)
	top.BackgroundColor3 = C.panel
	top.BackgroundTransparency = 0.15
	top.Active = true
	top.Parent = gui
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(0, 16)
	tc.Parent = top
	local ts = Instance.new("UIStroke")
	ts.Color = Color3.new(1, 1, 1)
	ts.Thickness = 2
	ts.Parent = top
	MapaController.aurora(ts)
	local title = label(top, "LA CITY", 24, true)
	title.Font = Enum.Font.FredokaOne
	title.TextColor3 = C.accent
	title.Position = UDim2.fromOffset(14, 6)
	title.Size = UDim2.new(1, -28, 0, 28)
	info = label(top, "", 12)
	info.Position = UDim2.fromOffset(14, 36)
	info.Size = UDim2.new(1, -28, 0, 18)

	-- a la derecha: cerrar, zoom, seguir, quitar destino
	local tools = Instance.new("Frame")
	tools.BackgroundTransparency = 1
	tools.AnchorPoint = Vector2.new(1, 0)
	tools.Position = UDim2.new(1, -20, 0, 120)
	tools.Size = UDim2.fromOffset(44, 260)
	tools.Parent = gui
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Right
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = tools
	local close = roundButton(tools, "✕", Vector2.new(44, 44))
	close.LayoutOrder = 1
	close.Activated:Connect(function()
		MapaController.close()
	end)
	local plus = roundButton(tools, "+", Vector2.new(44, 44))
	plus.LayoutOrder = 2
	plus.TextSize = 22
	plus.Activated:Connect(function()
		zoomAt(0.7)
	end)
	local minus = roundButton(tools, "−", Vector2.new(44, 44))
	minus.LayoutOrder = 3
	minus.TextSize = 22
	minus.Activated:Connect(function()
		zoomAt(1 / 0.7)
	end)
	local me = roundButton(tools, "◎", Vector2.new(44, 44))
	me.LayoutOrder = 4
	me.TextSize = 20
	me.Activated:Connect(function()
		follow = true
		updateCamera()
	end)
	clearButton = roundButton(tools, "Quitar destino", Vector2.new(130, 36))
	clearButton.LayoutOrder = 5
	clearButton.TextSize = 13
	clearButton.Visible = false
	clearButton.Activated:Connect(MapaController.clearWaypoint)

	-- abajo en el centro: leyenda en una fila y escala (no tapa los controles de los lados)
	local legend = Instance.new("Frame")
	legend.AnchorPoint = Vector2.new(0.5, 1)
	legend.Position = UDim2.new(0.5, 0, 1, -14)
	legend.Size = UDim2.fromOffset(560, 34)
	legend.BackgroundColor3 = C.panel
	legend.BackgroundTransparency = 0.15
	legend.Active = true -- tocar la leyenda no marca destino
	legend.Parent = gui
	local lc = Instance.new("UICorner")
	lc.CornerRadius = UDim.new(1, 0)
	lc.Parent = legend
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingTop = UDim.new(0, 7)
	pad.Parent = legend
	local ll = Instance.new("UIListLayout")
	ll.FillDirection = Enum.FillDirection.Horizontal
	ll.Padding = UDim.new(0, 12)
	ll.SortOrder = Enum.SortOrder.LayoutOrder
	ll.Parent = legend
	swatch(legend, C.panel, "Tú", true)
	swatch(legend, C.route, "Destino", true)
	swatch(legend, C.entrable, "Con interior")
	swatch(legend, C.building, "Edificio")
	local sc = Instance.new("Frame")
	sc.BackgroundTransparency = 1
	sc.Size = UDim2.fromOffset(150, 20)
	sc.Parent = legend
	scaleBar = Instance.new("Frame")
	scaleBar.Position = UDim2.fromOffset(0, 9)
	scaleBar.BackgroundColor3 = C.accent
	scaleBar.BorderSizePixel = 0
	scaleBar.Size = UDim2.fromOffset(100, 3)
	scaleBar.Parent = sc
	scaleLabel = label(sc, "", 12)
	scaleLabel.AnchorPoint = Vector2.new(1, 0)
	scaleLabel.Position = UDim2.new(1, 0, 0, 0)
	scaleLabel.Size = UDim2.fromOffset(46, 20)
	scaleLabel.TextXAlignment = Enum.TextXAlignment.Right
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		-- en el móvil la leyenda va arriba, debajo de la placa, para no tapar los controles
		legend.AnchorPoint = Vector2.new(0, 0)
		legend.Position = UDim2.fromOffset(20, 130)
	end
end

local function updateInfo()
	local _, len, wp = MapaController.getRoute()
	clearButton.Visible = wp ~= nil
	if wp then
		info.Text = if route
			then "Destino a " .. MapaController.formatDistance(len) .. " por calle"
			else "Sin ruta por calle hasta ahí"
	else
		info.Text = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
			then "Toca el mapa para marcar un destino"
			else "Haz clic en el mapa para marcar un destino"
	end
end

local function updateMarkers()
	local p = rootPosition()
	if p then
		local s = toScreen(p.X, p.Z)
		meMarker.Position = UDim2.fromOffset(s.X, s.Y)
		meMarker.Visible = true
		local look = workspace.CurrentCamera.CFrame.LookVector
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			look = root.CFrame.LookVector
		end
		-- norte arriba: girar la flecha hacia donde mira el jugador
		meArrow.Rotation = math.deg(math.atan2(look.X, -look.Z))
	else
		meMarker.Visible = false
	end
	local wp = waypoint
	pin.Visible = wp ~= nil
	if wp then
		local s = toScreen(wp.X, wp.Y)
		pin.Position = UDim2.fromOffset(s.X, s.Y)
	end
end

function MapaController.isOpen(): boolean
	return isOpen
end

function MapaController.open()
	if isOpen then
		return
	end
	isOpen = true
	gui.Enabled = true
	follow = true -- los controles siguen funcionando: el mapa acompaña al jugador
	updateCamera()
	redrawRoute()
	updateInfo()
end

function MapaController.close()
	if not isOpen then
		return
	end
	isOpen = false
	gui.Enabled = false
end

function MapaController.toggle()
	if isOpen then
		MapaController.close()
	else
		MapaController.open()
	end
end

local function bindInput()
	-- arrastrar para mover, tocar/clic para marcar destino, pellizcar o rueda para zoom
	local dragStart: Vector2? = nil
	local dragCenter = Vector2.zero
	local moved = false
	local touches = 0
	local pinchHalf = halfH

	view.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			if t == Enum.UserInputType.Touch then
				touches += 1
			end
			if touches <= 1 then
				dragStart = Vector2.new(input.Position.X, input.Position.Y)
				dragCenter = center
				moved = false
			else
				moved = true -- dos dedos: es un pellizco, no un toque
			end
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not isOpen then
			return
		end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseWheel then
			zoomAt(
				if input.Position.Z > 0 then 0.8 else 1.25,
				Vector2.new(input.Position.X, input.Position.Y)
			)
		elseif (t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch) and dragStart then
			if touches > 1 then
				return
			end
			local pos = Vector2.new(input.Position.X, input.Position.Y)
			local delta = pos - (dragStart :: Vector2)
			if delta.Magnitude > 8 then
				moved = true
			end
			if moved then
				follow = false -- lo mueves tú: deja de seguir al jugador hasta pulsar ◎
				center = dragCenter - delta * studsPerPixel()
				updateCamera()
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			if t == Enum.UserInputType.Touch then
				touches = math.max(0, touches - 1)
			end
			if dragStart and not moved and isOpen then
				local w = toWorld(Vector2.new(input.Position.X, input.Position.Y))
				MapaController.setWaypoint(w.X, w.Y)
			end
			if touches == 0 then
				dragStart = nil
			end
		end
	end)
	UserInputService.TouchPinch:Connect(function(_, scale, _, state)
		if not isOpen then
			return
		end
		if state == Enum.UserInputState.Begin then
			pinchHalf = halfH
			moved = true
		elseif state == Enum.UserInputState.Change and scale > 0 then
			halfH = math.clamp(pinchHalf / scale, minHalf, maxHalf)
			updateCamera()
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not isOpen then
			return
		end
		-- en mando los botones son para manejar: solo la cruceta abajo cambia el zoom
		if input.KeyCode == Enum.KeyCode.DPadDown then
			zoomAt(if halfH > 1500 then 0.25 else 2)
		elseif
			not processed
			and (input.KeyCode == Enum.KeyCode.Equals or input.KeyCode == Enum.KeyCode.KeypadPlus)
		then
			zoomAt(0.7)
		elseif
			not processed
			and (input.KeyCode == Enum.KeyCode.Minus or input.KeyCode == Enum.KeyCode.KeypadMinus)
		then
			zoomAt(1 / 0.7)
		end
	end)
	ContextActionService:BindAction("LaCityMapa", function(_, state)
		if state == Enum.UserInputState.Begin then
			MapaController.toggle()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.M, Enum.KeyCode.ButtonSelect)

	RunService.RenderStepped:Connect(function()
		if not isOpen then
			return
		end
		if follow then
			local p = rootPosition()
			if p and (Vector2.new(p.X, p.Z) - center).Magnitude > 0.5 then
				center = Vector2.new(p.X, p.Z)
				updateCamera()
			end
		end
		updateMarkers()
	end)
	view:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if isOpen then
			updateCamera()
		end
	end)
end

function MapaController.start()
	buildGui()
	bindInput()
	MapaController.onData(function()
		MapaController.fill(world, SCALE, GAP, 24)
		if isOpen then
			updateCamera()
		end
	end)
	MapaController.onRoute(function()
		if isOpen then
			redrawRoute()
			updateInfo()
		end
	end)
	loadData()
	-- día / noche: cambia la paleta del mapa y del minimapa
	task.spawn(function()
		while true do
			local t = Lighting.ClockTime
			local theme = if t >= 6.5 and t < 18.5 then "dia" else "noche"
			if theme ~= MapaController.theme then
				MapaController.theme = theme
				for k, v in MapaController.PALETTES[theme] do
					C[k] = v
				end
				view.BackgroundColor3 = C.water
				emit(dataListeners)
				emit(routeListeners)
			end
			task.wait(5)
		end
	end)
	-- el degradado de aurora de los bordes se mueve despacio
	RunService.RenderStepped:Connect(function()
		local r = (os.clock() * 24) % 360
		for _, g in gradients do
			g.Rotation = r
		end
	end)
	-- GPS: la ruta sigue al jugador; al llegar se quita el destino
	local last = 0
	RunService.Heartbeat:Connect(function()
		local wp = waypoint
		if not wp or os.clock() - last < 0.75 then
			return
		end
		last = os.clock()
		local p = rootPosition()
		if p and (Vector2.new(p.X, p.Z) - wp).Magnitude < 30 then
			MapaController.clearWaypoint()
			emit(arriveListeners)
			return
		end
		recompute()
	end)
end

return MapaController
