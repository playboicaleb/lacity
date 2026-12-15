--!strict
-- Piezas de la tienda para el taller del juego (solo Caleb). Para que el juego pueda cargarlas,
-- Caleb las consigue en la tienda con su cuenta (inventario). Nombres provisionales.
-- 2026-12-15: 12 alerones gratis y sin scripts (hoja: /mnt/project-files/taller/alerones.png).
export type Addon = { key: string, name: string, id: number, slot: string }

return {
	{ key = "A", name = "Ala GT con patas", id = 1152409030, slot = "Wing" }, -- quitar rótulo
	{ key = "B", name = "Ala GT3 roja", id = 110410834247851, slot = "Wing" },
	{ key = "C", name = "Ducktail", id = 16079857823, slot = "Wing" },
	{ key = "D", name = "Duckbill", id = 16269680253, slot = "Wing" },
	{ key = "E", name = "Ala alta doble", id = 8017292304, slot = "Wing" },
	{ key = "F", name = "Ala baja larga", id = 8453800032, slot = "Wing" },
	{ key = "G", name = "Ala tipo GT-R", id = 9178923490, slot = "Wing" },
	{ key = "H", name = "Ala GT3 de carreras", id = 9656847184, slot = "Wing" }, -- quitar rótulo
	{ key = "I", name = "Ala de serie baja", id = 4941806084, slot = "Wing" },
	{ key = "J", name = "Ala GT-35", id = 901242730, slot = "Wing" },
	{ key = "K", name = "Ala GT tipo 5", id = 3983327488, slot = "Wing" },
	{ key = "L", name = "Ala de calle", id = 1233400281, slot = "Wing" },
} :: { Addon }
