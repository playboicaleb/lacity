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
		arbol = Color3.fromRGB(60, 180, 70),
		arbusto = Color3.fromRGB(40, 140, 60),
	} :: { [string]: Color3 },
	TRANSPARENCIA_VISIBLE = 0.6,
	-- Edificios ya listos (tools/edificios, subidos al grupo): id de la Memoria -> asset.
	-- MemoriaService los pone en su marca. Los demás siguen como marca invisible.
	-- (2026-12-28: barrio playero a la escala de los coches; los ids salen del workflow Edificios)
	EDIFICIOS = {
		["F27-00"] = 116231846795062, -- torre de cristal (entrable)
		["F27-01"] = 101774546850427, -- bloque de balcones en voladizo (sobre podio con garaje)
		["F27-02"] = 113679229806313, -- torre de balcones curvos
		["F27-03"] = 76577745724859, -- hotel art déco
		["F27-04"] = 134956604638405, -- torre blanca de balcones corridos (entrable)
		["F27-05"] = 100861466305750, -- bloque de balcones en voladizo (sobre podio con garaje)
		["F27-06"] = 82276869832498, -- torre de cristal
		["F27-07"] = 99340467760313, -- torre blanca de balcones corridos
		["F27-08"] = 110271936230830, -- hotel art déco
		["F27-09"] = 105045119127757, -- torre de balcones curvos (entrable)
		["F28-00"] = 86280829284509, -- art déco de playa
		["F28-01"] = 75709961993259, -- pisos (entrable)
		["F28-02"] = 76662273067853, -- casa
		["F28-03"] = 131357454701807, -- pisos sobre pilares (parking debajo)
		["F28-04"] = 128392721937797, -- locales
		["F28-05"] = 122020793365548, -- art déco de playa (entrable)
		["F28-06"] = 112194911915555, -- casa
		["F28-08"] = 109074468963156, -- pisos sobre pilares (parking debajo)
		["F28-09"] = 90391163273777, -- casa
		["F28-10"] = 118346507390156, -- pisos (entrable)
		["F28-11"] = 133914842392838, -- locales
		["F28-12"] = 122470856369223, -- art déco de playa
		["F28-13"] = 91046575940032, -- casa
		["F28-15"] = 93788602671677, -- pisos (entrable)
		["F28-16"] = 137204496790367, -- casa
		["F28-17"] = 75705878019307, -- pisos (entrable)
		["F28-18"] = 133824676687744, -- locales
		["F28-20"] = 77126119757680, -- casa
		["F28-21"] = 134980591793085, -- art déco de playa
		["F28-22"] = 131239074931477, -- pisos (entrable)
		["F28-24"] = 130625325077964, -- pisos (entrable)
	} :: { [string]: number },
}
