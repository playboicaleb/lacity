--!strict
-- Manzana piloto (alternativa C + borde costero de B; docs/manzana-piloto/README.md, plano de #46).
-- Primera manzana "de verdad" de la reforma de calles: si funciona, el patrón se repite por la ciudad.
--   · Calle local nueva en el borde NE (calzada 30), que corta la supermanzana.
--   · Edificios de la tienda (City building kit) en el perímetro: bajos comerciales y apartamentos,
--     con etiqueta "Property" para el sistema de propiedades que vendrá.
--   · Plaza en el centro, pasaje diagonal desde T1, parque con palmeras junto al acantilado,
--     balcón al mar al otro lado de la calle del acantilado, aparcamiento al SE y parada de taxi en T1.
-- Coordenadas locales (u, v) del plano de Codex: origen en el eje de la avenida en T1,
--   X = -1987 + 0.720u + 0.694v,  Z = -2105 - 0.694u + 0.720v.
-- La avenida sigue con su ancho actual: la franja v 44-72 queda reservada (césped y palmeras) para
-- cuando la reforma la pase a 144 en todo el eje.

local CollectionService = game:GetService("CollectionService")

local PilotBlock = {}

PilotBlock.ENABLED = true

local OX, OZ = -1987, -2105
local CU, SU = 0.720, -0.694 -- dirección u en (X, Z)
local CV, SV = 0.694, 0.720 -- dirección v en (X, Z)
local U_DIR = Vector3.new(CU, 0, SU)

-- límites de la reserva (studs locales)
local U0, U1 = -254, 124
local V0, V1 = 72, 376

local function toWorld(u: number, v: number): (number, number)
	return OX + CU * u + CV * v, OZ + SU * u + SV * v
end

local function toLocal(x: number, z: number): (number, number)
	local dx, dz = x - OX, z - OZ
	return CU * dx + SU * dz, CV * dx + SV * dz
end

-- ¿cae (x, z) en la manzana piloto? (con margen, para quitar las huellas de OSM que asoman)
function PilotBlock.inside(x: number, z: number, margin: number?): boolean
	if not PilotBlock.ENABLED then
		return false
	end
	local m = margin or 0
	local u, v = toLocal(x, z)
	return u >= U0 - m and u <= U1 + m and v >= V0 - 28 - m and v <= V1 + m
end

-- calle local nueva (borde NE), antes de limpiar y unir la red: se prolonga 12 studs por cada lado
-- para que corte la avenida y la secundaria (los cabos sueltos los quita RoadGraph.prune)
function PilotBlock.addStreets(streets: any)
	if not PilotBlock.ENABLED then
		return
	end
	local p = {}
	for v = -12, 425, 36 do
		local x, z = toWorld(147, math.min(v, 425))
		table.insert(p, x)
		table.insert(p, z)
	end
	local x, z = toWorld(147, 425)
	table.insert(p, x)
	table.insert(p, z)
	table.insert(streets.roads, { k = "secondary", w = 30, p = p, pilot = true })
end

export type Ctx = {
	heightAt: (number, number) -> number,
	makePart: ({ [string]: any }) -> Part,
	cellFor: (number, number) -> Instance,
	LibraryService: any,
	paint: (Instance, CFrame, number, number, Color3) -> (),
}

-- marco de un punto local: X = u, Z = v (LookVector = -v, hacia la avenida)
local function frame(u: number, v: number, y: number): CFrame
	local x, z = toWorld(u, v)
	return CFrame.fromMatrix(Vector3.new(x, y, z), U_DIR, Vector3.yAxis)
end

-- giro para que la fachada (LookVector del modelo) mire hacia `face`: "-v" avenida, "+v" secundaria,
-- "+u" calle nueva, "-u" acantilado
local FACE_YAW = { ["-v"] = 0, ["+u"] = -math.pi / 2, ["+v"] = math.pi, ["-u"] = math.pi / 2 }

-- altura buscada por uso (barrio mixto de 2-8 plantas: nada de rascacielos en el piloto)
local TARGET_H = { shop = 60, apartment = 95 }

type Lot = { u: { number }, v: { number }, face: string, use: string, kinds: { string } }

-- solares del perímetro (fondo 60-70) y el bloque de apartamentos junto al aparcamiento
local LOTS: { Lot } = {
	{ u = { 30, 124 }, v = { 76, 140 }, face = "-v", use = "shop", kinds = { "shop", "midrise" } },
	{ u = { -192, -128 }, v = { 76, 140 }, face = "-v", use = "shop", kinds = { "shop", "midrise" } },
	{ u = { 60, 124 }, v = { 150, 226 }, face = "+u", use = "apartment", kinds = { "midrise", "shop" } },
	{ u = { 60, 124 }, v = { 242, 300 }, face = "+u", use = "shop", kinds = { "shop", "midrise" } },
	{ u = { 44, 124 }, v = { 312, 372 }, face = "+v", use = "shop", kinds = { "shop", "midrise" } },
	{ u = { -150, -46 }, v = { 312, 372 }, face = "+v", use = "shop", kinds = { "shop", "midrise" } },
	{
		u = { -40, 44 },
		v = { 214, 296 },
		face = "-u",
		use = "apartment",
		kinds = { "midrise", "shop" },
	},
	{ u = { -206, -150 }, v = { 230, 300 }, face = "-u", use = "apartment", kinds = { "midrise", "shop" } },
}

local PAVING = Color3.fromRGB(196, 190, 178)

function PilotBlock.build(city: Instance, ctx: Ctx)
	if not PilotBlock.ENABLED then
		return
	end
	local t0 = os.clock()
	local folder = Instance.new("Model")
	folder.Name = "PilotBlock"
	folder.Parent = city
	local rng = Random.new(2026)
	-- altura real del terreno ya esculpido (la rejilla queda 1-2 studs por debajo por los vóxeles)
	task.wait()
	local terrainOnly = RaycastParams.new()
	terrainOnly.FilterType = Enum.RaycastFilterType.Include
	terrainOnly.FilterDescendantsInstances = { workspace.Terrain }
	local function h(u: number, v: number): number
		local x, z = toWorld(u, v)
		local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -1200, 0), terrainOnly)
		return if hit then hit.Position.Y else ctx.heightAt(x, z)
	end
	local stats = { lots = 0, built = 0, props = 0 }

	-- 1. edificios del perímetro
	for i, lot in LOTS do
		stats.lots += 1
		local uc, vc = (lot.u[1] + lot.u[2]) / 2, (lot.v[1] + lot.v[2]) / 2
		local su, sv = lot.u[2] - lot.u[1], lot.v[2] - lot.v[1]
		local low, high = math.huge, -math.huge
		for _, c in
			{
				{ lot.u[1], lot.v[1] },
				{ lot.u[2], lot.v[1] },
				{ lot.u[1], lot.v[2] },
				{ lot.u[2], lot.v[2] },
				{ uc, vc },
			}
		do
			local g = h(c[1], c[2])
			low, high = math.min(low, g), math.max(high, g)
		end
		local bottom = low - 2
		high = math.min(high, low + 1.5)
		local yaw = FACE_YAW[lot.face]
		local base = frame(uc, vc, high) * CFrame.Angles(0, yaw, 0)
		-- ancho de fachada y fondo en el marco del modelo
		local across, deep = su, sv
		if lot.face == "+u" or lot.face == "-u" then
			across, deep = sv, su
		end
		local foundation = ctx.makePart({
			Name = "Foundation",
			Size = Vector3.new(across, high - bottom + 0.6, deep),
			CFrame = base * CFrame.new(0, -(high - bottom) / 2 + 0.3, 0),
			Color = Color3.fromRGB(175, 172, 165),
			Material = Enum.Material.Pavement,
			Parent = folder,
		})
		foundation:SetAttribute("PilotLot", i)
		local model = nil
		for _, kind in lot.kinds do
			model = ctx.LibraryService.pick(
				kind,
				"santamonica",
				across * 0.92,
				deep * 0.92,
				Random.new(i * 31),
				TARGET_H[lot.use]
			)
			if model then
				break
			end
		end
		if model then
			model:PivotTo(base * CFrame.new(0, 0.6, 0))
			model:SetAttribute("Use", lot.use)
			model:SetAttribute("PilotLot", i)
			CollectionService:AddTag(model, "Property")
			model.Parent = folder
			stats.built += 1
		else
			warn(
				("[PilotBlock] solar %d (%dx%d) sin edificio de la tienda que encaje"):format(i, across, deep)
			)
		end
	end

	-- 2. caminos: tramos que siguen el suelo (pasaje diagonal, a la plaza, del aparcamiento a casa)
	local function path(points: { { number } }, width: number)
		for k = 2, #points do
			local a, b = points[k - 1], points[k]
			local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
			local n = math.max(1, math.ceil(len / 12))
			for s = 1, n do
				local u0 = a[1] + (b[1] - a[1]) * (s - 1) / n
				local v0 = a[2] + (b[2] - a[2]) * (s - 1) / n
				local u1 = a[1] + (b[1] - a[1]) * s / n
				local v1 = a[2] + (b[2] - a[2]) * s / n
				local x0, z0 = toWorld(u0, v0)
				local x1, z1 = toWorld(u1, v1)
				local p0 = Vector3.new(x0, h(u0, v0) + 0.25, z0)
				local p1 = Vector3.new(x1, h(u1, v1) + 0.25, z1)
				local seg = (p1 - p0).Magnitude
				ctx.makePart({
					Name = "Path",
					Size = Vector3.new(width, 1, seg + width * 0.5),
					CFrame = CFrame.lookAt((p0 + p1) / 2, p1) * CFrame.new(0, -0.5, 0),
					Color = PAVING,
					Material = Enum.Material.Pavement,
					Parent = folder,
				})
			end
		end
	end
	path({ { 0, 44 }, { 0, 76 }, { -165, 165 } }, 12) -- pasaje desde T1
	path({ { -165, 165 }, { -250, 96 }, { -254, 96 } }, 10) -- de la plaza al parque y al balcón
	path({ { 0, 312 }, { -54, 300 }, { -54, 260 }, { -44, 255 } }, 8) -- aparcamiento → apartamentos
	path({ { 124, 234 }, { 52, 234 }, { 52, 206 }, { -150, 172 } }, 8) -- calle nueva → plaza

	-- 3. plaza nivelada (losa redonda) con mobiliario y palmeras
	local pu, pv, pr = -165, 165, 34
	local py = h(pu, pv)
	local plow = math.min(h(pu - pr, pv), h(pu + pr, pv), h(pu, pv - pr), h(pu, pv + pr))
	local px, pz = toWorld(pu, pv)
	ctx.makePart({
		Name = "Plaza",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(py - plow + 2.6, pr * 2, pr * 2),
		CFrame = CFrame.new(px, (py + 0.6 + plow - 2) / 2, pz) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(206, 198, 184),
		Material = Enum.Material.Pavement,
		Parent = folder,
	})
	for k = 0, 5 do
		local a = k * math.pi / 3
		local pos = Vector3.new(px, py + 0.6, pz) + Vector3.new(math.cos(a), 0, math.sin(a)) * (pr - 6)
		local item = if k % 2 == 0
			then ctx.LibraryService.prop("palm", rng:NextNumber(28, 36), rng)
			else ctx.LibraryService.prop("furniture", rng:NextNumber(4, 6), rng)
		if item then
			item:PivotTo(CFrame.lookAt(pos, Vector3.new(px, pos.Y, pz)))
			item.Parent = folder
			stats.props += 1
		end
	end

	-- 4. parque junto al acantilado: palmeras en hilera y algún banco/maceta
	for v = 84, 364, 28 do
		local u = -238 + rng:NextNumber(-3, 3)
		local x, z = toWorld(u, v)
		local palm = ctx.LibraryService.prop("palm", rng:NextNumber(30, 40), rng)
		if palm then
			palm:PivotTo(CFrame.new(x, h(u, v), z) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
			palm.Parent = folder
			stats.props += 1
		end
		if v % 56 == 28 then
			local fu = -224
			local fx, fz = toWorld(fu, v + 14)
			local item = ctx.LibraryService.prop("furniture", rng:NextNumber(4, 6), rng)
			if item then
				local pos = Vector3.new(fx, h(fu, v + 14), fz)
				item:PivotTo(CFrame.lookAt(pos, pos - U_DIR))
				item.Parent = folder
				stats.props += 1
			end
		end
	end
	-- reserva de la avenida (v 44-72): palmeras en hilera, sin piezas
	for u = U0 + 20, U1 - 10, 48 do
		if math.abs(u) < 14 then
			continue -- deja libre la entrada del pasaje en T1
		end
		local x, z = toWorld(u, 60)
		local palm = ctx.LibraryService.prop("palm", rng:NextNumber(30, 38), rng)
		if palm then
			palm:PivotTo(CFrame.new(x, h(u, 60), z))
			palm.Parent = folder
			stats.props += 1
		end
	end

	-- 5. aparcamiento al SE (asfalto "parking" de Config/Asphalt) con plazas pintadas
	local Asphalt = require(game:GetService("ReplicatedStorage").Shared.Config.Asphalt)
	local lotY = math.max(h(0, 376), h(-30, 340), h(30, 340), h(0, 312)) + 0.4
	local lotLow = math.min(h(-33, 312), h(33, 312), h(-33, 376), h(33, 376))
	local style = Asphalt.Styles.parking
	local hasVariant = game:GetService("MaterialService"):FindFirstChild(style.variant) ~= nil
	local lotCf = frame(0, 344, lotY)
	ctx.makePart({
		Name = "Parking",
		Size = Vector3.new(66, lotY - lotLow + 2, 64),
		CFrame = lotCf * CFrame.new(0, -(lotY - lotLow + 2) / 2, 0),
		Color = if hasVariant then style.color else Color3.fromRGB(52, 52, 55),
		Material = Enum.Material.Asphalt,
		MaterialVariant = if hasVariant then style.variant else "",
		Parent = folder,
	})
	for row = -1, 1, 2 do
		for k = -3, 3 do
			ctx.paint(
				folder,
				lotCf * CFrame.new(k * 9.4, 0, row * 18),
				0.5,
				18,
				Color3.fromRGB(212, 212, 206)
			)
		end
	end

	-- 6. balcón al mar al otro lado de la calle del acantilado (v = 96): tablero con baranda
	local bx, bz = toWorld(-324, 96)
	local hit = workspace:Raycast(Vector3.new(bx, 400, bz), Vector3.new(0, -800, 0))
	local deckY = if hit then hit.Position.Y else h(-324, 96) + 1.4
	local deckCf = frame(-342, 96, deckY)
	ctx.makePart({
		Name = "Balcony",
		Size = Vector3.new(30, 1.2, 36),
		CFrame = deckCf * CFrame.new(0, -0.6, 0),
		Color = Color3.fromRGB(150, 118, 86),
		Material = Enum.Material.WoodPlanks,
		Parent = folder,
	})
	for _, r in { { -15, 0, 0.6, 36 }, { 0, -18, 30, 0.6 }, { 0, 18, 30, 0.6 } } do
		ctx.makePart({
			Name = "Railing",
			Size = Vector3.new(r[3], 3.6, r[4]),
			CFrame = deckCf * CFrame.new(r[1], 1.8, r[2]),
			Color = Color3.fromRGB(235, 235, 230),
			Material = Enum.Material.Metal,
			Transparency = 0.35,
			Parent = folder,
		})
	end

	-- 7. parada de taxi en T1 (bordillo amarillo en la acera de la manzana) y punto para el trabajo de taxi
	local tx, tz = toWorld(0, 33)
	local taxiCf = CFrame.fromMatrix(Vector3.new(tx, h(0, 33) + 0.65, tz), U_DIR, Vector3.yAxis)
	local hitT = workspace:Raycast(Vector3.new(tx, 400, tz), Vector3.new(0, -800, 0))
	if hitT then
		taxiCf = CFrame.fromMatrix(hitT.Position, U_DIR, Vector3.yAxis)
	end
	ctx.paint(folder, taxiCf, 36, 0.6, Color3.fromRGB(214, 172, 54))
	local stop = ctx.makePart({
		Name = "TaxiStop",
		Size = Vector3.new(36, 6, 9),
		CFrame = taxiCf * CFrame.new(0, 3, -4.5),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = folder,
	})
	CollectionService:AddTag(stop, "TaxiStop")

	print(
		("[PilotBlock] %d/%d edificios, %d objetos, plaza Y=%.1f, balcón Y=%.1f, en %.1f s"):format(
			stats.built,
			stats.lots,
			stats.props,
			py,
			deckY,
			os.clock() - t0
		)
	)
	PilotBlock.stats = stats
end

PilotBlock.stats = nil :: any
PilotBlock.toWorld = toWorld
PilotBlock.toLocal = toLocal

return PilotBlock
