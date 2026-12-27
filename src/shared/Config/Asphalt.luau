--!strict
-- Asfalto realista (sol de California): qué textura y qué tono lleva cada tipo de calle.
-- Solo hay DOS juegos de texturas PBR (MaterialVariant en default.project.json, compartidos por toda
-- la ciudad, así el iPhone carga 6 imágenes en total); cada tipo cambia solo el tono de la pieza.
-- En una MaterialVariant el Color de la pieza MULTIPLICA la textura: con el antiguo 52,52,55 la
-- textura quedaba al ~20 % (asfalto casi negro). Ahora el tono es claro y la textura manda.
--   Worn  = "asphalt_04" de Poly Haven (CC0), gris claro con manchas: media RGB 134,129,126.
--   Fresh = "Asphalt031" de ambientCG (CC0), árido visible y neutro: media RGB 120,120,120.
-- Resultado aproximado = tono × media de la textura (antes del ColorCorrection de Lighting).

export type Style = { variant: string, color: Color3 }

local Asphalt = {}

Asphalt.WORN = "LaCity Asphalt Worn"
Asphalt.FRESH = "LaCity Asphalt Fresh"

-- Texturas PROPIAS (tools/calles/texturas.py, hechas por código). Caleb (2026-12-27) eligió mezclar
-- por zonas tres modelos: nuevo, gastado y costero (el de hormigón no: "demasiado liso"). El tono ya
-- va en la textura, así que la pieza lleva color blanco.
-- APAGADO (Caleb 2026-12-27: "regresa a las calles como estaban antes... eso va pero después").
-- Para volver a ponerlo: ZONES = true y copiar tools/calles/variantes.json a MaterialService en
-- default.project.json (las texturas ya están subidas al grupo).
Asphalt.ZONES = false
Asphalt.NUEVO = "LaCity Asfalto Nuevo"
Asphalt.GASTADO = "LaCity Asfalto Gastado"
Asphalt.COSTERO = "LaCity Asfalto Costero"
Asphalt.PAINT =
	{ nuevo = "LaCity Pintura Nueva", gastado = "LaCity Pintura Gastada", costero = "LaCity Pintura Gastada" }
Asphalt.WALK = { nuevo = "LaCity Acera", gastado = "LaCity Acera Gastada", costero = "LaCity Acera" }
-- Zonas del trazado de la reforma, en unidades del boceto (marco u/v de Reforma.luau, u a lo largo de
-- la costa y v tierra adentro): costa por debajo de coastV; centro = rectángulo {u0, v0, u1, v1};
-- autopista y ramales siempre "nuevo"; el resto (oeste, este, colinas, marina) "gastado".
Asphalt.Zones = { coastV = 700, centro = { -700, 700, 1300, 1450 } }

-- tipos de calle (valores ajustables a ojo en el iPhone; el comentario es el resultado aproximado)
Asphalt.Styles = {
	-- avenidas: gris claro algo cálido, envejecido por el sol (~118,114,108)
	avenue = { variant = Asphalt.WORN, color = Color3.fromRGB(225, 225, 219) },
	-- costanera y calles junto al mar: más blanqueada y con polvo de arena (~128,123,114)
	coastal = { variant = Asphalt.WORN, color = Color3.fromRGB(244, 243, 231) },
	-- secundarias: algo más oscuras y neutras, más tráfico de barrio (~106,103,99)
	secondary = { variant = Asphalt.WORN, color = Color3.fromRGB(202, 204, 200) },
	-- autopistas: casi hormigón, gris frío y claro (~124,123,120)
	motorway = { variant = Asphalt.WORN, color = Color3.fromRGB(236, 243, 243) },
	-- tramos recién asfaltados: gris carbón, no negro (~78,77,76)
	fresh = { variant = Asphalt.FRESH, color = Color3.fromRGB(166, 164, 162) },
	-- modelos propios por zona (Caleb 2026-12-27)
	nuevo = { variant = Asphalt.NUEVO, color = Color3.fromRGB(255, 255, 255) },
	gastado = { variant = Asphalt.GASTADO, color = Color3.fromRGB(255, 255, 255) },
	costero = { variant = Asphalt.COSTERO, color = Color3.fromRGB(255, 255, 255) },
	-- aparcamientos (para cuando haya; aún no hay solares con aparcamiento): muy descolorido (~126,122,116)
	parking = { variant = Asphalt.WORN, color = Color3.fromRGB(240, 240, 234) },
} :: { [string]: Style }

-- desgaste (piezas finas sin colisión ni sombra encima de la calzada)
Asphalt.Wear = {
	-- parches de reparación: asfalto nuevo más oscuro (~88,86,83) o viejo más claro
	patch = { variant = Asphalt.FRESH, color = Color3.fromRGB(187, 183, 176) },
	patchOld = { variant = Asphalt.WORN, color = Color3.fromRGB(240, 236, 226) },
	-- sellado de grietas ("serpientes de alquitrán"): líneas finas oscuras (~60,58,56)
	seal = { variant = Asphalt.FRESH, color = Color3.fromRGB(128, 123, 119) },
	-- suciedad lateral junto a la cuneta: más cálida y apagada (~108,100,88)
	dirt = { variant = Asphalt.WORN, color = Color3.fromRGB(206, 198, 178) },
	-- marcas de neumáticos al frenar antes de los cruces: apenas más oscuras (~96,93,90)
	tire = { variant = Asphalt.WORN, color = Color3.fromRGB(184, 184, 180) },
} :: { [string]: Style }

-- tipo de OSM -> estilo
Asphalt.ByKind = {
	primary = "avenue",
	primary_link = "avenue",
	secondary = "secondary",
	secondary_link = "secondary",
	tertiary = "secondary",
	residential = "secondary",
	trunk = "coastal",
	trunk_link = "coastal",
	motorway = "motorway",
	motorway_link = "motorway",
} :: { [string]: string }

-- parte de las avenidas y secundarias que están recién asfaltadas (por calle de OSM, determinista)
Asphalt.FRESH_SHARE = 0.14
-- una calle cuyo punto medio queda por debajo de esta altura (studs) cuenta como costera
Asphalt.COAST_Y = 24
-- prioridad para el color de un cruce: manda la calle más importante que llega
Asphalt.Rank = {
	motorway = 5,
	coastal = 4,
	costero = 4,
	avenue = 3,
	nuevo = 3,
	fresh = 2,
	gastado = 1,
	secondary = 1,
	parking = 0,
} :: { [string]: number }

-- densidades (por stud de calle)
Asphalt.PATCH_PER_STUD = 1 / 150
Asphalt.SEAL_PER_STUD = 1 / 120
Asphalt.TIRE_SHARE = 0.5 -- parte de las bocas de cruce de avenidas con marcas de frenada

return Asphalt
