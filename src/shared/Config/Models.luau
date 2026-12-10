--!strict
-- Modelos de la tienda de Roblox (Creator Store) que se usan en el mapa en vez de los edificios
-- generados por código. Cómo añadir uno:
--   1. En create.roblox.com/store/models, abre un modelo GRATIS y pulsa "Obtener" (queda en tu
--      inventario: InsertService solo carga modelos del dueño del juego).
--   2. Copia el número de su enlace (…/store/asset/<NÚMERO>/…) y añádelo abajo con su tipo.
-- Al cargarlos se BORRAN todos sus scripts (los modelos gratis a veces traen virus) y se
-- anclan todas las piezas. Se escalan para caber en el solar de cada edificio del mapa.
--   kind: "lighting" (shader: usa su cielo, atmósfera y efectos), "house" (casas bajas), "shop" (2-4 pisos), "midrise" (5-10 pisos), "tower" (rascacielos)
--   area: opcional, "santamonica" | "venice" | "marina" para usarlo solo en ese barrio
--   chance: opcional, 0-1, parte de los solares de ese tipo que usan modelos (por defecto 0.7)

export type Entry = { id: number, kind: string, area: string?, chance: number? }

local Models: { Entry } = {
	-- { id = 1234567890, kind = "house" },
}

return Models
