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
}

local Models: { Entry } = {
	-- Elegidos tras analizar las 31 descargas de Caleb (2026-12-10) en un servidor de Roblox.
	-- Cielo y efectos (sin desenfoque)
	{ id = 8754255888, kind = "lighting" }, -- Realistic Sky
	-- Materiales PBR del "Realistic city pack": asfalto, pasto, arena, aceras, ladrillo...
	{
		id = 99479110531330,
		kind = "materials",
		overrides = {
			Asphalt = "Asphalt 1",
			Grass = "Grass 1",
			Sand = "Sand 1",
			Pavement = "Pavement 1",
			Brick = "Brick 1",
			Ground = "Ground 1",
			Mud = "Mud 1",
			Pebble = "Gravel 1",
			Cobblestone = "Cobblestone 1",
			WoodPlanks = "Wood 4",
			Slate = "Slate 1",
		},
	},
	-- 11 edificios completos con mallas y texturas PBR (City building kit)
	{ id = 15823512019, kind = "shop,midrise,tower", path = "Folder", chance = 1 },
	-- Palmera realista de una sola malla (ligera para el móvil)
	{ id = 471214939, kind = "palm" },
	-- Farol de calle de una malla (sin luz para no gastar rendimiento de día)
	{ id = 8916801819, kind = "lamp" },
}

return Models
