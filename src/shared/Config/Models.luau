--!strict
-- Modelos de la tienda de Roblox (Creator Store) que se usan en el mapa en vez de los edificios
-- generados por código. Cómo añadir uno:
--   1. En create.roblox.com/store/models, abre un modelo GRATIS y pulsa "Obtener" (queda en tu
--      inventario: InsertService solo carga modelos del dueño del juego).
--   2. Copia el número de su enlace (…/store/asset/<NÚMERO>/…) y añádelo abajo con su tipo.
-- Al cargarlos se BORRAN todos sus scripts (los modelos gratis a veces traen virus) y se
-- anclan todas las piezas. Se escalan para caber en el solar de cada edificio del mapa.
--   kind: "gallery" (solo galería), "lighting" (shader: usa su cielo, atmósfera y efectos), "house" (casas bajas), "shop" (2-4 pisos), "midrise" (5-10 pisos), "tower" (rascacielos)
--   area: opcional, "santamonica" | "venice" | "marina" para usarlo solo en ese barrio
--   chance: opcional, 0-1, parte de los solares de ese tipo que usan modelos (por defecto 0.7)

export type Entry = { id: number, kind: string, area: string?, chance: number? }

local Models: { Entry } = {
	-- Descargados por Caleb el 2026-12-10. "gallery" = solo se ven en la galería para elegir piezas.
	{ id = 8490242417, kind = "lighting" }, -- Extreme shaders
	{ id = 17383957280, kind = "house", chance = 0.4 }, -- Modern house
	{ id = 15823512019, kind = "gallery" }, -- City building kit
	{ id = 10057040881, kind = "gallery" }, -- Realistic Assets
	{ id = 13388285234, kind = "gallery" }, -- Realistic Terrain Asset Pack
}

return Models
