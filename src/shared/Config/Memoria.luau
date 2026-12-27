--!strict
-- MEMORIA (Caleb, 2026-12-27): el juego recuerda dónde irá lo que aún no está listo
-- (edificios de la playa, palmeras, arbustos...). Cada cosa es una marca invisible en
-- workspace.Memoria con la etiqueta "Memoria" y atributos (Tipo, Id, ...). Cuando un modelo esté
-- listo se busca por etiqueta/tipo y se pone en la marca. Ver docs/sistemas/edificios.md.

return {
	-- En Studio: Workspace > atributo MemoriaVisible = true para ver las marcas mientras juegas.
	VISIBLE = false,
	COLORES = {
		edificio = Color3.fromRGB(80, 170, 255),
		palmera = Color3.fromRGB(90, 220, 90),
		arbusto = Color3.fromRGB(40, 140, 60),
	} :: { [string]: Color3 },
	TRANSPARENCIA_VISIBLE = 0.6,
}
