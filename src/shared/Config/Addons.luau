--!strict
-- Piezas de la tienda para el taller del juego (solo Caleb). La lista vive en Accesorios.json
-- (biblioteca compartida con el administrador web). Para que el juego pueda cargarlas, Caleb las
-- consigue en la tienda con su cuenta (inventario). Nombres provisionales.
export type Addon = { key: string, name: string, id: number, slot: string }

local library = require(script.Parent.Accesorios) :: any
local list: { Addon } = {}
for _, item in library.items do
	if item.source == "tienda" and item.id then
		table.insert(list, { key = item.key, name = item.name, id = item.id, slot = item.slot })
	end
end
return list
