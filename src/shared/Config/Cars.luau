--!strict
-- Modelos de coche (nombres provisionales: los elige Caleb).
-- Tamaños en studs (escala de avatar). Velocidades en studs/s (~2.9 studs = 1 m).

export type CarModel = {
	name: string,
	rarity: number, -- 1 Común ... 5 Legendario
	top: number, -- velocidad máxima
	acc: number, -- aceleración
	turn: number, -- giro (radianes/s a buena velocidad)
	wheelbase: number?, -- coches del taller AC: batalla en studs (escala respecto al avatar)
	paint: Color3?, -- coches del taller AC: color de la pintura (la receta del adaptador web)
	fade: number?, -- cuánto giro pierde a velocidad máxima (0..1, por defecto 0.35): menos = más aplomo
	price: number,
	size: Vector3, -- ancho, alto, largo
	color: Color3,
	asset: number?, -- modelo de la tienda que se usa como carrocería (debe estar en el inventario de Calepi19)
	brand: string?, -- marca inventada (nunca una real)
	class: string?, -- categoría que se ve en el menú
	profile: string?, -- perfil de chasis del taller (LC01..LC08) de un vehículo del catálogo
}

local Cars = {}

Cars.RARITY = { "Común", "Poco común", "Raro", "Épico", "Legendario" }

Cars.MODELS = {
	brisa = {
		name = "Brisa",
		rarity = 1,
		top = 115,
		acc = 45,
		turn = 2.3,
		price = 6000,
		size = Vector3.new(7, 4.6, 13),
		color = Color3.fromRGB(232, 226, 214),
	},
	coral = {
		name = "Coral",
		rarity = 1,
		top = 125,
		acc = 48,
		turn = 2.2,
		price = 12000,
		size = Vector3.new(7.6, 4.8, 15),
		color = Color3.fromRGB(255, 127, 102),
	},
	marea = {
		name = "Marea",
		rarity = 2,
		top = 130,
		acc = 50,
		turn = 2.0,
		price = 18000,
		size = Vector3.new(8, 5.8, 16),
		color = Color3.fromRGB(79, 143, 191),
	},
	faro = {
		name = "Faro GT",
		rarity = 3,
		top = 155,
		acc = 62,
		turn = 2.3,
		price = 60000,
		size = Vector3.new(7.6, 4.2, 15),
		color = Color3.fromRGB(44, 44, 52),
	},
	tempest = {
		name = "Tempest X",
		rarity = 4,
		top = 180,
		acc = 72,
		turn = 2.5,
		price = 150000,
		size = Vector3.new(8, 3.9, 15.6),
		color = Color3.fromRGB(179, 27, 42),
	},
	velero = {
		name = "Velero S",
		rarity = 5,
		top = 205,
		acc = 82,
		turn = 2.6,
		price = 400000,
		size = Vector3.new(8.3, 3.6, 16.2),
		color = Color3.fromRGB(242, 242, 242),
	},
	-- Coches de la tienda elegidos por Caleb (2026-12-11). Nombres y marcas provisionales e
	-- inventados: el servidor les quita logos, matrículas y scripts antes de usarlos.
	tormenta = {
		name = "Tormenta",
		brand = "Ventura",
		class = "Superdeportivo",
		rarity = 4,
		top = 185,
		acc = 74,
		turn = 2.5,
		price = 180000,
		size = Vector3.new(8, 4, 16),
		color = Color3.fromRGB(240, 240, 240),
		asset = 8616533377,
	},
	furia = {
		name = "Furia",
		brand = "Ventura",
		class = "Superdeportivo",
		rarity = 4,
		top = 195,
		acc = 78,
		turn = 2.4,
		price = 320000,
		size = Vector3.new(8.5, 4, 17),
		color = Color3.fromRGB(30, 30, 34),
		asset = 14421783553,
	},
	monarca = {
		name = "Monarca",
		brand = "Solari",
		class = "Hiperdeportivo",
		rarity = 5,
		top = 215,
		acc = 85,
		turn = 2.3,
		price = 900000,
		size = Vector3.new(8.5, 4, 17),
		color = Color3.fromRGB(30, 90, 200),
		asset = 84178602199680,
	},
} :: { [string]: CarModel }

-- Orden del menú "Generar coche"
-- 2026-12-15: Caleb pidió dejar solo el Gallardo del taller AC (LC04, se añade al cargar).
-- Los de la tienda (tormenta, furia, monarca) siguen definidos pero fuera del menú.
Cars.MENU = {}
-- Coche que aparece solo al entrar
Cars.FIRST = "LC04"

Cars.STARTER = "brisa"

-- Coche de prueba de la tienda de Roblox (A-Chassis 1.7.2). Debe estar en el inventario del
-- dueño del juego para que InsertService pueda cargarlo. 0 = desactivado.
Cars.LIBRARY_CAR_ID = 0 -- era 13999609938; apagado desde que hay menú de coches (2026-12-11)

-- Coches del taller ya subidos a Roblox: id del vehículo = id del Model. Salen del catálogo
-- Vehiculos.json (lo mantiene el administrador web por el workflow "Vehículos"); los ocultos no
-- se cargan pero se conservan. El Gallardo (LC04) es de AC SIN licencia: solo pruebas privadas.
Cars.CATALOG = require(script.Parent.Vehiculos) :: any
-- Motores globales (gráfico, físicas, sonido): cambiarlos aquí afecta a todos los vehículos sin
-- tocar sus módulos. Hoy solo existen los actuales (pbr-v1, arcade-v1, basic-v1).
Cars.ENGINES = Cars.CATALOG.engines
Cars.WORKSHOP_ASSETS = {} :: { [string]: number }
for id, v in Cars.CATALOG.vehicles do
	local geometry = v.modules and v.modules.geometry
	if v.status == "publicado" and geometry and geometry.asset then
		Cars.WORKSHOP_ASSETS[id] = geometry.asset
	end
end

Cars.WORKSHOP = { "LC01", "LC02", "LC03", "LC04", "LC05", "LC06", "LC07", "LC08" }
for i, key in Cars.WORKSHOP do
	local template = ({ "tormenta", "furia", "faro", "tempest", "coral", "coral", "marea", "marea" })[i]
	local spec = table.clone(Cars.MODELS[template])
	spec.asset = nil
	spec.name = key
	spec.brand = "Taller"
	spec.class = ({
		"Cuña corta",
		"Cuña larga",
		"Gran turismo",
		"Berlinetta",
		"Sedán",
		"Familiar",
		"Todoterreno",
		"Pickup",
	})[i]
	Cars.MODELS[key] = spec
end

-- Manejo de los prototipos del taller según su chasis (batalla y vía del GLB):
-- LC01 corta (batalla 9.6, vía 7.4) = ágil y nerviosa; LC02 larga (10.5, 7.9) = rápida y aplomada.
local TUNE = {
	-- Gallardo LP560-4: tracción total, batalla corta (2.56 m): rápido, ágil y estable
	-- escala 4,8 studs/m (no 3,9): con la real, el pelo del avatar sentado atravesaba el techo
	LC04 = {
		top = 200,
		acc = 84,
		turn = 2.5,
		fade = 0.3,
		wheelbase = 12.3,
		size = Vector3.new(9.1, 5.6, 20.9),
	},
	LC01 = { top = 190, acc = 82, turn = 2.7, fade = 0.42, size = Vector3.new(8, 4.55, 16) },
	LC02 = { top = 205, acc = 80, turn = 2.35, fade = 0.25, size = Vector3.new(8.5, 4.52, 17.6) },
}
for key, tune in TUNE do
	for k, v in tune do
		(Cars.MODELS[key] :: any)[k] = v
	end
	Cars.MODELS[key].rarity = 4
end
-- Cada vehículo del catálogo toma el manejo de su perfil de chasis (LC01..LC08) y su apariencia
-- (separada de la geometría: se puede cambiar sin volver a subir el modelo).
-- Cada vehículo del catálogo es un conjunto de módulos versionados (Vehiculos.json):
-- chassis (perfil LC01..LC08 de WorkshopBody), physics (ajustes de manejo), geometry (modelo y
-- medidas), materials (apariencia, separada de la geometría), sound y modkit. Cambiar un módulo no
-- obliga a volver a subir el modelo ni cambia el id del vehículo.
for id, v in Cars.CATALOG.vehicles do
	local m = v.modules or {}
	local profile = m.chassis and m.chassis.profile
	local base = profile and Cars.MODELS[profile]
	if base then
		local spec = if id == profile then base else table.clone(base)
		spec.name = v.name
		spec.brand = v.brand
		spec.class = v.category
		spec.profile = profile
		for k, value in (m.physics and m.physics.tune) or {} do
			(spec :: any)[k] = value
		end
		local g = m.geometry or {}
		if g.wheelbase then
			spec.wheelbase = g.wheelbase
		end
		if g.size then
			spec.size = Vector3.new(g.size[1], g.size[2], g.size[3])
		end
		if m.materials and typeof(m.materials.paint) == "string" then
			spec.paint = Color3.fromHex(m.materials.paint)
		end
		Cars.MODELS[id] = spec
	end
end
return Cars
