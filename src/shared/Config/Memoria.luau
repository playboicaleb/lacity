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
	-- Edificios ya listos (tools/edificios, subidos al grupo): id de la Memoria -> asset.
	-- MemoriaService los pone en su marca. Los demás siguen como marca invisible.
	-- (2026-12-27, v3: tamaño A, base x1,5; piscina solo en el entrable de cada grupo de 4)
	EDIFICIOS = {
		["F27-00"] = 73069448302772, -- torre de cristal (entrable, con piscina)
		["F27-01"] = 111945762050982, -- bloque de balcones en voladizo
		["F27-02"] = 125092911222611, -- torre de balcones curvos
		["F27-03"] = 107204869875922, -- hotel art déco
		["F27-04"] = 116903111853530, -- torre blanca de balcones corridos
	} :: { [string]: number },
}
