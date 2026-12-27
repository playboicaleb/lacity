--!strict
-- Modelos de la tienda de Roblox (Creator Store) que se usan en el mapa en vez de los edificios
-- generados por código. Cómo añadir uno:
--   1. En create.roblox.com/store/models, abre un modelo GRATIS y pulsa "Obtener" (queda en tu
--      inventario: InsertService solo carga modelos del dueño del juego).
--   2. Copia el número de su enlace (…/store/asset/<NÚMERO>/…) y añádelo abajo con su tipo.
-- Al cargarlos se BORRAN todos sus scripts (los modelos gratis a veces traen virus) y se
-- anclan todas las piezas. Se escalan para caber en el solar de cada edificio del mapa.
--   kind: "materials" (MaterialVariant PBR + overrides), "palm", "gallery" (solo galería), "lighting" (shader: usa su cielo, atmósfera y efectos), "house" (casas bajas), "shop" (2-4 pisos), "midrise" (5-10 pisos), "tower" (rascacielos)
--   area: opcional, "santamonica" | "venice" | "marina" para usarlo solo en ese barrio
--   path: opcional, carpeta dentro del paquete cuyos hijos son las plantillas (p. ej. "Folder")
--   chance: opcional, 0-1, parte de los solares de ese tipo que usan modelos (por defecto 0.7)

export type Entry = {
	id: number,
	kind: string,
	area: string?,
	chance: number?,
	path: string?,
	overrides: { [string]: string }?,
	whole: boolean?,
}

local Models: { Entry } = {
	-- Elegidos tras analizar las 31 descargas de Caleb (2026-12-10) en un servidor de Roblox.
	-- (el cielo ya no viene de la tienda: "Realistic Sky" traía el sol pintado en una cara.
	-- Ahora es el de Poly Haven, ver Sky/SkyConfig.)
	-- Materiales PBR del "Realistic city pack": asfalto, pasto, arena, aceras, ladrillo...
	{
		id = 99479110531330,
		kind = "materials",
		overrides = {
			Asphalt = "Asphalt 1",
			-- texturas CC0 propias (default.project.json, "LaCity ..."): elegidas por Caleb 2026-12-12
			Pavement = "LaCity Sidewalk Pavement",
			Brick = "LaCity Brick",
			Pebble = "LaCity Gravel",
			Cobblestone = "LaCity Pavers Cobble",
			WoodPlanks = "LaCity Boardwalk",
			Slate = "LaCity Roof Tiles",
		},
	},
	-- Césped y tierra (las mismas que el juego viejo): Grass = ambientCG Ground003, Leafy = Poly Haven
	-- sparse_grass, Dry = ambientCG Ground102, re-subidas al grupo Iverion Studios. El terreno
	-- solo las dibuja con el TexturePack que genera Studio, por eso van en un modelo guardado desde
	-- Studio (Save to Roblox, creador: el grupo) y no en default.project.json. Va después del pack.
	-- Terreno PROPIO (tools/terrain/procedural.py, 2026-12-27): arena de playa, orilla mojada, césped
	-- de barrio, pradera y tierra, guardado desde Studio por el grupo (TexturePack incluido).
	{
		id = 89410574003701,
		kind = "materials",
		overrides = {
			Sand = "LaCity Beach",
			Mud = "LaCity Wet Sand",
			Grass = "LaCity Lawn",
			LeafyGrass = "LaCity Meadow",
			Ground = "LaCity Dirt",
		},
	},
	-- 11 edificios completos con mallas y texturas PBR (City building kit)
	{ id = 15823512019, kind = "shop,midrise,tower", path = "Folder", chance = 1 },
	-- Palmera realista de una sola malla (ligera para el móvil)
	{ id = 471214939, kind = "palm" },
	-- Farol de calle de una malla (sin luz para no gastar rendimiento de día)
	{ id = 8916801819, kind = "lamp" },
	-- Mobiliario urbano: banca, farol de parque y basurero (PBR)
	{ id = 130595135180135, kind = "furniture" },
	{ id = 16842657534, kind = "busstop", whole = true },
	{ id = 4477106901, kind = "traffic", whole = true },
	{ id = 9821363498, kind = "sign", whole = true },
	-- Playa
	{ id = 10969289501, kind = "lifeguard", whole = true },
	{ id = 5008213023, kind = "umbrella", whole = true },
	{ id = 733589460, kind = "umbrella", whole = true },
	-- Edificios especiales (uno de cada, junto a su barrio)
	{ id = 17559322538, kind = "special:bank", whole = true },
	{ id = 6741042683, kind = "special:jewelry", whole = true },
	{ id = 18909128992, kind = "special:gas", whole = true },
	{ id = 98144700747458, kind = "special:dealer", whole = true },
	{ id = 13441086000, kind = "special:police", whole = true },
	-- Mansión para las colinas (propiedad cara)
	{ id = 93115987040579, kind = "special:mansion", whole = true },
	-- Árboles de calle (1-2 mallas) y segunda palmera
	{ id = 6020696518, kind = "tree", whole = true },
	{ id = 16050465137, kind = "tree", whole = true },
	{ id = 4586726395, kind = "palm", whole = true },
	-- Yates amarrados en la marina (decorativos)
	{ id = 5644807063, kind = "yacht", whole = true },
}

return Models
