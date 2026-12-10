--!strict
-- Edificios y casas por código (sin modelos de Studio), con estilo ORIGINAL inspirado en la
-- arquitectura real de la costa de Los Ángeles: bungalows de estilo español con teja, casas
-- modernas de playa, tiendas con toldo, edificios art déco / streamline y torres de cristal.
-- No copia ningún modelo ni diseño de otro juego.
--
-- Architecture.build(parent, cf, sx, h, sz, area, seed) -> Model
--   cf: centro de la base, a nivel del suelo, ya girado. La fachada principal mira a -Z local.
--   area: "santamonica" | "venice" | "marina" (cambia colores y mezcla de estilos)

local LibraryService = require(script.Parent.LibraryService)

local Architecture = {}

local FLOOR = 10 -- altura de un piso en studs

local rgb = Color3.fromRGB

local PALETTES = {
	santamonica = {
		walls = {
			rgb(240, 230, 210),
			rgb(232, 214, 190),
			rgb(245, 240, 232),
			rgb(236, 205, 180),
			rgb(220, 226, 222),
		},
		accent = { rgb(64, 150, 150), rgb(214, 120, 110), rgb(196, 160, 90), rgb(80, 110, 150) },
	},
	venice = {
		walls = {
			rgb(240, 120, 100),
			rgb(80, 190, 190),
			rgb(240, 200, 90),
			rgb(180, 150, 210),
			rgb(150, 210, 170),
			rgb(245, 245, 240),
		},
		accent = { rgb(30, 60, 90), rgb(250, 250, 250), rgb(220, 80, 90), rgb(40, 140, 120) },
	},
	marina = {
		walls = { rgb(250, 250, 248), rgb(225, 230, 235), rgb(210, 215, 220), rgb(240, 236, 228) },
		accent = { rgb(30, 50, 90), rgb(60, 120, 170), rgb(170, 140, 100) },
	},
}

local GLASS = rgb(120, 160, 185)
local DARK_GLASS = rgb(60, 85, 105)
local ROOF_TILE = rgb(180, 90, 60)
local TRIM = rgb(250, 248, 240)
local WOOD = rgb(140, 100, 70)
local PALM_TRUNK = rgb(130, 100, 70)
local PALM_LEAF = rgb(70, 130, 60)

type Ctx = {
	model: Model,
	cf: CFrame,
	rng: Random,
}

local function pick<T>(rng: Random, list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

-- Pieza en coordenadas locales del edificio (offset = centro de la pieza).
local function part(
	ctx: Ctx,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	detail: boolean?,
	class: string?
): BasePart
	local p = Instance.new((class or "Part") :: any) :: BasePart
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = ctx.cf * offset
	p.Color = color
	p.Material = material
	if material == Enum.Material.Glass then
		p.Reflectance = 0.25
	end
	if detail then
		-- los detalles pequeños no hacen sombra ni colisión: ahorra rendimiento en el móvil
		p.CastShadow = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
	end
	p.Parent = ctx.model
	return p
end

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

-- Ventana en una fachada: face = "front" (-Z), "back" (+Z), "left" (-X), "right" (+X)
local function window(
	ctx: Ctx,
	sx: number,
	sz: number,
	face: string,
	u: number,
	y: number,
	w: number,
	h: number,
	color: Color3?
)
	local c = color or GLASS
	if face == "front" then
		part(ctx, Vector3.new(w, h, 0.3), at(u, y, -sz / 2 - 0.1), c, Enum.Material.Glass, true)
	elseif face == "back" then
		part(ctx, Vector3.new(w, h, 0.3), at(u, y, sz / 2 + 0.1), c, Enum.Material.Glass, true)
	elseif face == "left" then
		part(ctx, Vector3.new(0.3, h, w), at(-sx / 2 - 0.1, y, u), c, Enum.Material.Glass, true)
	else
		part(ctx, Vector3.new(0.3, h, w), at(sx / 2 + 0.1, y, u), c, Enum.Material.Glass, true)
	end
end

-- Hilera de ventanas a lo largo de una fachada
local function windowRow(ctx: Ctx, sx: number, sz: number, face: string, y: number, w: number, h: number)
	local span = if face == "front" or face == "back" then sx else sz
	local count = math.max(1, math.floor(span / (w * 2.2)))
	local step = span / count
	for i = 1, count do
		window(ctx, sx, sz, face, -span / 2 + step * (i - 0.5), y, w, h)
	end
end

local function palm(ctx: Ctx, x: number, z: number, height: number)
	local real = LibraryService.palm(height, ctx.rng)
	if real then
		real:PivotTo(ctx.cf * CFrame.new(x, 0, z) * CFrame.Angles(0, ctx.rng:NextNumber(0, math.pi * 2), 0))
		real.Parent = ctx.model
		return
	end
	local trunk = part(
		ctx,
		Vector3.new(height, 1.6, 1.6),
		at(x, height / 2, z) * CFrame.Angles(0, 0, math.rad(90)),
		PALM_TRUNK,
		Enum.Material.Wood,
		false
	)
	trunk.Shape = Enum.PartType.Cylinder
	for i = 0, 5 do
		local yaw = math.rad(i * 60)
		part(
			ctx,
			Vector3.new(1.2, 0.4, 9),
			at(x, height, z) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(-25), 0, 0) * at(0, 0, -4),
			PALM_LEAF,
			Enum.Material.Grass,
			true
		)
	end
end

-- Tejado a dos aguas de teja (la cumbrera va a lo largo de X)
local function gableRoof(ctx: Ctx, sx: number, sz: number, y: number, rise: number)
	local over = 1.5
	local half = sz / 2 + over
	for side = -1, 1, 2 do
		part(
			ctx,
			Vector3.new(sx + over * 2, rise, half),
			at(0, y + rise / 2, side * half / 2) * CFrame.Angles(0, if side < 0 then 0 else math.pi, 0),
			ROOF_TILE,
			Enum.Material.ClayRoofTiles,
			false,
			"WedgePart"
		)
	end
end

-- 1) Bungalow de estilo español: estuco claro, teja roja, puerta en arco, porche y palmera
local function spanishHouse(ctx: Ctx, sx: number, h: number, sz: number, pal: any)
	local rng = ctx.rng
	local wall = pick(rng, pal.walls)
	local accent = pick(rng, pal.accent)
	local floors = if h > FLOOR * 1.6 then 2 else 1
	local wallH = floors * FLOOR
	part(ctx, Vector3.new(sx, wallH, sz), at(0, wallH / 2, 0), wall, Enum.Material.Plaster)
	gableRoof(ctx, sx, sz, wallH, math.min(sz * 0.35, 7))
	-- puerta con arco (marco de color + puerta de madera)
	part(
		ctx,
		Vector3.new(4.2, 7.5, 0.4),
		at(0, 3.75, -sz / 2 - 0.15),
		accent,
		Enum.Material.SmoothPlastic,
		true
	)
	part(ctx, Vector3.new(3.4, 7, 0.5), at(0, 3.5, -sz / 2 - 0.2), WOOD, Enum.Material.WoodPlanks, true)
	local arch = part(
		ctx,
		Vector3.new(0.5, 4.2, 4.2),
		at(0, 7.4, -sz / 2 - 0.15) * CFrame.Angles(0, math.rad(90), 0),
		accent,
		Enum.Material.SmoothPlastic,
		true
	)
	arch.Shape = Enum.PartType.Cylinder
	for f = 1, floors do
		local y = (f - 1) * FLOOR + 5.5
		for _, u in { -sx / 2 + sx * 0.2, sx / 2 - sx * 0.2 } do
			window(ctx, sx, sz, "front", u, y, 3.5, 4)
			-- jardinera bajo la ventana
			part(
				ctx,
				Vector3.new(4, 0.8, 1),
				at(u, y - 2.6, -sz / 2 - 0.6),
				accent,
				Enum.Material.SmoothPlastic,
				true
			)
		end
		windowRow(ctx, sx, sz, "left", y, 3, 4)
		windowRow(ctx, sx, sz, "right", y, 3, 4)
	end
	-- porche con columnas y techo plano
	if rng:NextNumber() < 0.6 then
		part(
			ctx,
			Vector3.new(sx * 0.5, 0.8, 5),
			at(0, 8.6, -sz / 2 - 2.5),
			ROOF_TILE,
			Enum.Material.ClayRoofTiles,
			true
		)
		for _, u in { -sx * 0.23, sx * 0.23 } do
			part(
				ctx,
				Vector3.new(0.9, 8.2, 0.9),
				at(u, 4.1, -sz / 2 - 4.5),
				TRIM,
				Enum.Material.Plaster,
				true
			)
		end
	end
	-- chimenea
	if rng:NextNumber() < 0.4 then
		part(ctx, Vector3.new(2.4, 6, 2.4), at(sx / 2 - 3, wallH + 3, sz * 0.15), wall, Enum.Material.Brick)
	end
	if rng:NextNumber() < 0.55 then
		palm(ctx, -sx / 2 - 3, -sz / 2 - 3, rng:NextNumber(22, 34))
	end
end

-- 2) Casa moderna de playa: cajas blancas apiladas, cristal grande, madera y terraza en el techo
local function modernHouse(ctx: Ctx, sx: number, h: number, sz: number, pal: any)
	local rng = ctx.rng
	local wall = pick(rng, pal.walls)
	local accent = pick(rng, pal.accent)
	part(ctx, Vector3.new(sx, FLOOR, sz), at(0, FLOOR / 2, 0), wall, Enum.Material.SmoothPlastic)
	-- ventanal de suelo a techo en la fachada
	part(
		ctx,
		Vector3.new(sx * 0.6, FLOOR - 2.5, 0.3),
		at(-sx * 0.15, FLOOR / 2, -sz / 2 - 0.1),
		GLASS,
		Enum.Material.Glass,
		true
	)
	part(
		ctx,
		Vector3.new(sx * 0.2, FLOOR - 1, 0.4),
		at(sx * 0.35, FLOOR / 2, -sz / 2 - 0.15),
		WOOD,
		Enum.Material.WoodPlanks,
		true
	)
	windowRow(ctx, sx, sz, "left", FLOOR / 2, 4, 5)
	windowRow(ctx, sx, sz, "right", FLOOR / 2, 4, 5)
	local top = FLOOR
	if h > FLOOR * 1.4 or rng:NextNumber() < 0.5 then
		-- segundo volumen desplazado, con voladizo hacia el frente
		local ux, uz = sx * 0.7, sz * 0.75
		local off = sx * 0.15 * (if rng:NextNumber() < 0.5 then -1 else 1)
		part(
			ctx,
			Vector3.new(ux, FLOOR, uz),
			at(off, FLOOR * 1.5, -sz * 0.125 - 1.5),
			accent,
			Enum.Material.SmoothPlastic
		)
		part(
			ctx,
			Vector3.new(ux * 0.8, FLOOR - 3, 0.3),
			at(off, FLOOR * 1.5, -sz * 0.125 - 1.5 - uz / 2 - 0.1),
			DARK_GLASS,
			Enum.Material.Glass,
			true
		)
		top = FLOOR * 2
	end
	-- terraza en el techo con barandilla de cristal
	part(ctx, Vector3.new(sx, 0.6, sz), at(0, FLOOR + 0.3, 0), WOOD, Enum.Material.WoodPlanks, true)
	part(ctx, Vector3.new(sx, 3, 0.3), at(0, FLOOR + 1.8, sz / 2 - 0.2), GLASS, Enum.Material.Glass, true).Transparency =
		0.4
	if top == FLOOR and rng:NextNumber() < 0.5 then
		part(
			ctx,
			Vector3.new(sx * 0.4, 0.3, sz * 0.4),
			at(0, FLOOR + 3.5, 0),
			accent,
			Enum.Material.Fabric,
			true
		) -- toldo
	end
	if rng:NextNumber() < 0.5 then
		palm(ctx, sx / 2 + 3, -sz / 2 - 3, rng:NextNumber(24, 36))
	end
end

-- Cuerpo con bandas: cristal continuo + franjas de muro por piso + pilares en esquinas.
local function bandedBlock(
	ctx: Ctx,
	sx: number,
	sz: number,
	y0: number,
	floors: number,
	wall: Color3,
	glass: Color3
)
	local hgt = floors * FLOOR
	part(ctx, Vector3.new(sx - 1, hgt, sz - 1), at(0, y0 + hgt / 2, 0), glass, Enum.Material.Glass)
	for f = 0, floors do
		part(
			ctx,
			Vector3.new(sx, 2.2, sz),
			at(0, y0 + f * FLOOR + 1.1 - (if f == floors then 2.2 else 0), 0),
			wall,
			Enum.Material.Concrete,
			f ~= 0 and f ~= floors
		)
	end
	for _, c in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
		part(
			ctx,
			Vector3.new(2, hgt, 2),
			at(c[1] * (sx / 2 - 0.8), y0 + hgt / 2, c[2] * (sz / 2 - 0.8)),
			wall,
			Enum.Material.Concrete,
			true
		)
	end
end

-- Planta baja comercial: escaparate de cristal, toldo de color y letrero sin marca
local function storefront(ctx: Ctx, sx: number, sz: number, wall: Color3, accent: Color3)
	part(ctx, Vector3.new(sx, FLOOR, sz), at(0, FLOOR / 2, 0), wall, Enum.Material.Plaster)
	part(
		ctx,
		Vector3.new(sx * 0.85, FLOOR - 3, 0.3),
		at(0, (FLOOR - 3) / 2 + 0.5, -sz / 2 - 0.1),
		GLASS,
		Enum.Material.Glass,
		true
	)
	part(
		ctx,
		Vector3.new(sx * 0.9, 0.4, 4.5),
		at(0, FLOOR - 1.3, -sz / 2 - 2) * CFrame.Angles(math.rad(-15), 0, 0),
		accent,
		Enum.Material.Fabric,
		true
	)
	part(
		ctx,
		Vector3.new(sx * 0.5, 2, 0.5),
		at(0, FLOOR + 0.2, -sz / 2 - 0.3),
		accent,
		Enum.Material.Neon,
		true
	)
end

-- 3) Tienda de 2-4 pisos: planta baja comercial y pisos con ventanas
local function shop(ctx: Ctx, sx: number, h: number, sz: number, pal: any)
	local rng = ctx.rng
	local wall = pick(rng, pal.walls)
	local accent = pick(rng, pal.accent)
	storefront(ctx, sx, sz, wall, accent)
	local floors = math.max(1, math.floor(h / FLOOR) - 1)
	local upperH = floors * FLOOR
	part(ctx, Vector3.new(sx, upperH, sz), at(0, FLOOR + upperH / 2, 0), wall, Enum.Material.Plaster)
	for f = 1, floors do
		local y = FLOOR + (f - 0.5) * FLOOR
		windowRow(ctx, sx, sz, "front", y, 3.5, 5)
		windowRow(ctx, sx, sz, "left", y, 3.5, 5)
		windowRow(ctx, sx, sz, "right", y, 3.5, 5)
	end
	-- cornisa
	part(
		ctx,
		Vector3.new(sx + 1, 1.5, sz + 1),
		at(0, FLOOR + upperH + 0.75, 0),
		TRIM,
		Enum.Material.Concrete,
		true
	)
end

-- 4) Edificio art déco / streamline: bandas horizontales, aletas verticales y remate escalonado
local function artDeco(ctx: Ctx, sx: number, h: number, sz: number, pal: any)
	local rng = ctx.rng
	local wall = pick(rng, pal.walls)
	local accent = pick(rng, pal.accent)
	storefront(ctx, sx, sz, wall, accent)
	local floors = math.max(2, math.floor(h / FLOOR) - 1)
	local lower = math.max(1, math.floor(floors * 0.7))
	bandedBlock(ctx, sx, sz, FLOOR, lower, wall, GLASS)
	-- retranqueo superior
	local y = FLOOR + lower * FLOOR
	local tx, tz = sx * 0.75, sz * 0.75
	bandedBlock(ctx, tx, tz, y, floors - lower, wall, GLASS)
	y += (floors - lower) * FLOOR
	-- aletas verticales en la fachada (rasgo típico del art déco)
	for i = -1, 1 do
		part(
			ctx,
			Vector3.new(1, y - FLOOR + 6, 1.6),
			at(i * sx * 0.22, FLOOR + (y - FLOOR + 6) / 2, -sz / 2 - 0.6),
			accent,
			Enum.Material.SmoothPlastic,
			true
		)
	end
	-- corona escalonada y mástil
	part(ctx, Vector3.new(tx * 0.7, 4, tz * 0.7), at(0, y + 2, 0), wall, Enum.Material.Concrete)
	part(ctx, Vector3.new(tx * 0.4, 4, tz * 0.4), at(0, y + 6, 0), accent, Enum.Material.SmoothPlastic)
	if rng:NextNumber() < 0.5 then
		part(ctx, Vector3.new(0.6, 14, 0.6), at(0, y + 15, 0), TRIM, Enum.Material.Metal, true)
	end
end

-- 5) Torre de cristal moderna con retranqueos, cuarto de máquinas y a veces helipuerto
local function tower(ctx: Ctx, sx: number, h: number, sz: number, pal: any)
	local rng = ctx.rng
	local wall = if rng:NextNumber() < 0.5 then TRIM else pick(rng, pal.walls)
	local glass = if rng:NextNumber() < 0.5 then GLASS else DARK_GLASS
	local accent = pick(rng, pal.accent)
	-- vestíbulo alto de cristal
	part(ctx, Vector3.new(sx, FLOOR * 1.5, sz), at(0, FLOOR * 0.75, 0), glass, Enum.Material.Glass)
	part(ctx, Vector3.new(sx + 4, 1, 6), at(0, FLOOR * 1.5, -sz / 2 - 3), wall, Enum.Material.Concrete, true)
	local floors = math.max(4, math.floor(h / FLOOR) - 1)
	local cuts = { 0.6, 0.85, 1 }
	local scale = { 1, 0.85, 0.7 }
	local y, done = FLOOR * 1.5, 0
	for i = 1, 3 do
		local n = math.floor(floors * cuts[i]) - done
		if n > 0 then
			-- en torres muy altas se agrupan las franjas de 2 en 2 para no gastar piezas
			local group = if n > 20 then 2 else 1
			local bx, bz = sx * scale[i], sz * scale[i]
			local hgt = n * FLOOR
			part(ctx, Vector3.new(bx - 1, hgt, bz - 1), at(0, y + hgt / 2, 0), glass, Enum.Material.Glass)
			for f = group, n, group do
				part(
					ctx,
					Vector3.new(bx, 1.2, bz),
					at(0, y + f * FLOOR - 0.6, 0),
					wall,
					Enum.Material.Concrete,
					true
				)
			end
			for _, c in { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
				part(
					ctx,
					Vector3.new(1.6, hgt, 1.6),
					at(c[1] * (bx / 2 - 0.6), y + hgt / 2, c[2] * (bz / 2 - 0.6)),
					wall,
					Enum.Material.Metal,
					true
				)
			end
			y += hgt
			done += n
		end
	end
	local rx, rz = sx * 0.7, sz * 0.7
	if rng:NextNumber() < 0.4 and rx > 24 then
		-- helipuerto
		local pad = part(
			ctx,
			Vector3.new(1, rx * 0.8, rx * 0.8),
			at(0, y + 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
			rgb(60, 60, 65),
			Enum.Material.Concrete
		)
		pad.Shape = Enum.PartType.Cylinder
		part(
			ctx,
			Vector3.new(rx * 0.3, 0.2, 1.2),
			at(0, y + 1.05, 0),
			TRIM,
			Enum.Material.SmoothPlastic,
			true
		)
	else
		part(ctx, Vector3.new(rx * 0.5, 6, rz * 0.5), at(0, y + 3, 0), wall, Enum.Material.Metal)
		part(ctx, Vector3.new(rx, 1.5, rz), at(0, y + 0.75, 0), accent, Enum.Material.Neon, true) -- franja de luz en la corona
	end
end

-- Elige el estilo según altura, tamaño y barrio
function Architecture.build(
	parent: Instance,
	cf: CFrame,
	sx: number,
	h: number,
	sz: number,
	area: string,
	seed: number
): Model
	local model = Instance.new("Model")
	model.Name = "Building"
	local ctx: Ctx = { model = model, cf = cf, rng = Random.new(seed) }
	local pal = PALETTES[area] or PALETTES.santamonica
	if h <= 22 and math.max(sx, sz) <= 50 then
		-- casa de tamaño real (máx. ~11x9 m); el resto del solar queda como jardín
		sx, sz = math.clamp(sx, 14, 34), math.clamp(sz, 14, 28)
		local modernChance = if area == "santamonica" then 0.25 else 0.65
		if ctx.rng:NextNumber() < modernChance then
			model.Name = "House"
			modernHouse(ctx, sx, h, sz, pal)
		else
			model.Name = "House"
			spanishHouse(ctx, sx, h, sz, pal)
		end
	elseif h <= 45 then
		shop(ctx, sx, math.max(h, FLOOR * 2), sz, pal)
	elseif h <= 100 then
		artDeco(ctx, sx, h, sz, pal)
	else
		tower(ctx, sx, h, sz, pal)
	end
	model.Parent = parent
	return model
end

return Architecture
