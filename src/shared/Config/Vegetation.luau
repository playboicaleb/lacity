--!strict
-- Vegetación: especies (modelos gratis de la tienda, revisados), biomas de la ciudad y calidad.
-- Cambia aquí densidades, alturas, colores y especies sin tocar el código del reparto.
--
-- Packs (todos gratis, en el inventario de Calepi19; se les quitan los scripts al cargarlos):
--   10840661513  Duvall Drive Landscaping Pack (Roblox): matas de hierba, maleza, flores, arbustos
--   6432306802   Roblox Forest Pack: piedras pequeñas, palitos, flores silvestres, helechos secos
--   10524735828  Ultimate Nature Pack (modelos de Poly Haven, uso comercial permitido): helechos
--   13536410655  PBR Foliage and Nature Pack: arbustos y rocas de granito
--   95016802576171 Mediterranean Nature Assets: sicomoro, adelfa, olivo, higuera, ciprés

export type Species = {
	pack: number,
	name: string, -- nombre del modelo dentro del pack (el primero que se encuentre)
	minScale: number,
	maxScale: number,
	maxTilt: number, -- grados de inclinación al azar
	near: boolean, -- true = solo cerca (hierba, piedritas); false = también lejos (arbustos)
	tint: boolean?, -- teñir de sano a seco según la zona
	wind: number?, -- fuerza de viento (WindShake); nil = no se mueve
	shadow: boolean?, -- proyecta sombra (solo lo grande: la sombra cuesta en el móvil)
}

export type SpeciesUse = { species: string, weight: number }

export type Biome = {
	density: number, -- probabilidad de planta por punto de muestreo (en High)
	patchScale: number, -- tamaño de las manchas (studs)
	patchFloor: number, -- 0 = matas muy marcadas con claros; 1 = uniforme
	dryness: number, -- 0 sano .. 1 seco
	species: { SpeciesUse },
	dry: { SpeciesUse }?, -- especies en las manchas secas
}

export type Quality = {
	radius: number, -- distancia máxima de la vegetación (studs)
	nearRadius: number, -- hierba y detalles pequeños solo hasta aquí
	density: number,
	wind: boolean,
	interaction: boolean, -- hierba que se aparta al pasar
	maxPlants: number,
	budgetMs: number, -- tiempo de generación por frame
}

local LANDSCAPING = 10840661513
local FOREST = 6432306802
local NATURE = 10524735828
local MEDITERRANEAN = 95016802576171
-- Hierba 3D PROPIA (tools/terrain/grass_mesh.py, subida por tools/terrain/own.sh): parches de 4x4
-- studs con briznas curvas y flores amarillas. Caleb la pidió hecha por Claude (2026-12-27).
local MEADOW = 94661952361980

local Species: { [string]: Species } = {
	-- hierba y maleza (Landscaping Pack)
	GrassA = {
		pack = LANDSCAPING,
		name = "GrassBunch_1",
		minScale = 0.8,
		maxScale = 1.5,
		maxTilt = 12,
		near = true,
		tint = true,
		wind = 0.6,
	},
	GrassB = {
		pack = LANDSCAPING,
		name = "GrassBunch_2",
		minScale = 0.7,
		maxScale = 1.3,
		maxTilt = 12,
		near = true,
		tint = true,
		wind = 0.6,
	},
	GrassC = {
		pack = LANDSCAPING,
		name = "GrassBunch_3",
		minScale = 0.8,
		maxScale = 1.6,
		maxTilt = 12,
		near = true,
		tint = true,
		wind = 0.6,
	},
	Clover = {
		pack = LANDSCAPING,
		name = "CloverPatch",
		minScale = 0.6,
		maxScale = 1.1,
		maxTilt = 4,
		near = true,
		tint = true,
	},
	Weed1 = {
		pack = LANDSCAPING,
		name = "WeedsBunch_1",
		minScale = 0.9,
		maxScale = 1.6,
		maxTilt = 15,
		near = true,
		tint = true,
		wind = 0.5,
	},
	Weed2 = {
		pack = LANDSCAPING,
		name = "WeedBunch_2",
		minScale = 0.9,
		maxScale = 1.6,
		maxTilt = 15,
		near = true,
		tint = true,
		wind = 0.5,
	},
	Weed3 = {
		pack = LANDSCAPING,
		name = "WeedBunch_3",
		minScale = 1,
		maxScale = 1.8,
		maxTilt = 15,
		near = true,
		tint = true,
		wind = 0.6,
	},
	Weed4 = {
		pack = LANDSCAPING,
		name = "WeedBunch_4",
		minScale = 1,
		maxScale = 1.8,
		maxTilt = 15,
		near = true,
		tint = true,
		wind = 0.5,
	},
	Weed5 = {
		pack = LANDSCAPING,
		name = "WeedBunch_5",
		minScale = 1,
		maxScale = 1.8,
		maxTilt = 15,
		near = true,
		tint = true,
		wind = 0.5,
	},
	Weed6 = {
		pack = LANDSCAPING,
		name = "WeedBunch_6",
		minScale = 0.9,
		maxScale = 1.6,
		maxTilt = 15,
		near = true,
		tint = true,
		wind = 0.5,
	},
	Weed7 = {
		pack = LANDSCAPING,
		name = "WeedBunch_7",
		minScale = 0.9,
		maxScale = 1.7,
		maxTilt = 15,
		near = true,
		tint = true,
		wind = 0.5,
	},
	-- suelo: tierra suelta y hojas (planos casi a ras)
	Dirt = {
		pack = LANDSCAPING,
		name = "DirtScattered_Small",
		minScale = 0.7,
		maxScale = 1.4,
		maxTilt = 0,
		near = true,
	},
	DirtLarge = {
		pack = LANDSCAPING,
		name = "DirtScattered_Large",
		minScale = 0.7,
		maxScale = 1.2,
		maxTilt = 0,
		near = false,
	},
	Leaves = {
		pack = LANDSCAPING,
		name = "LeafOverlay_Small_A",
		minScale = 0.6,
		maxScale = 1.1,
		maxTilt = 0,
		near = true,
	},
	-- flores y jardín
	FlowerSmall = {
		pack = LANDSCAPING,
		name = "Flower_Plant_A_Sm",
		minScale = 0.8,
		maxScale = 1.2,
		maxTilt = 8,
		near = true,
		wind = 0.4,
	},
	FlowerMed = {
		pack = LANDSCAPING,
		name = "Flower_Plant_A_Med",
		minScale = 0.8,
		maxScale = 1.1,
		maxTilt = 6,
		near = false,
		wind = 0.3,
	},
	MarigoldA = {
		pack = LANDSCAPING,
		name = "Marigold_A",
		minScale = 0.8,
		maxScale = 1.2,
		maxTilt = 8,
		near = true,
		wind = 0.3,
	},
	MarigoldB = {
		pack = LANDSCAPING,
		name = "Marigold_B",
		minScale = 0.8,
		maxScale = 1.2,
		maxTilt = 8,
		near = true,
		wind = 0.3,
	},
	Shrub1 = {
		pack = LANDSCAPING,
		name = "Flowering_Shrub_01",
		minScale = 0.9,
		maxScale = 1.3,
		maxTilt = 5,
		near = false,
		wind = 0.3,
	},
	Shrub3 = {
		pack = LANDSCAPING,
		name = "Flowering_Shrub_03",
		minScale = 0.9,
		maxScale = 1.3,
		maxTilt = 5,
		near = false,
		wind = 0.3,
	},
	Shrub5 = {
		pack = LANDSCAPING,
		name = "Flowering_Shrub_05",
		minScale = 0.9,
		maxScale = 1.3,
		maxTilt = 5,
		near = false,
		wind = 0.3,
	},
	SnakePlant = {
		pack = LANDSCAPING,
		name = "Snake Plant",
		minScale = 0.8,
		maxScale = 1.2,
		maxTilt = 4,
		near = false,
	},
	Banana = {
		pack = LANDSCAPING,
		name = "Bananna",
		minScale = 0.9,
		maxScale = 1.5,
		maxTilt = 4,
		near = false,
		wind = 0.35,
		shadow = true,
	},
	Philodendron = {
		pack = LANDSCAPING,
		name = "Philodendron",
		minScale = 0.8,
		maxScale = 1.2,
		maxTilt = 4,
		near = false,
		wind = 0.25,
	},
	Fern = {
		pack = NATURE,
		name = "fern_02_d",
		minScale = 0.35,
		maxScale = 0.55,
		maxTilt = 6,
		near = false,
		wind = 0.3,
	},
	-- arbustos y árboles mediterráneos (clima de California)
	Oleander = {
		pack = MEDITERRANEAN,
		name = "Oleander1",
		minScale = 0.35,
		maxScale = 0.55,
		maxTilt = 3,
		near = false,
		wind = 0.15,
		shadow = true,
	},
	OleanderBig = {
		pack = MEDITERRANEAN,
		name = "Oleander2",
		minScale = 0.3,
		maxScale = 0.45,
		maxTilt = 3,
		near = false,
		wind = 0.15,
		shadow = true,
	},
	DeadOleander = {
		pack = MEDITERRANEAN,
		name = "DeadOleander1",
		minScale = 0.3,
		maxScale = 0.5,
		maxTilt = 5,
		near = false,
		shadow = true,
	},
	Olive = {
		pack = MEDITERRANEAN,
		name = "Olive1",
		minScale = 0.7,
		maxScale = 1.0,
		maxTilt = 2,
		near = false,
		wind = 0.08,
		shadow = true,
	},
	Fig = {
		pack = MEDITERRANEAN,
		name = "Fig1",
		minScale = 0.7,
		maxScale = 1.0,
		maxTilt = 2,
		near = false,
		wind = 0.08,
		shadow = true,
	},
	Cypress = {
		pack = MEDITERRANEAN,
		name = "Cypress1",
		minScale = 0.8,
		maxScale = 1.2,
		maxTilt = 1,
		near = false,
		wind = 0.06,
		shadow = true,
	},
	DeadOlive = {
		pack = MEDITERRANEAN,
		name = "DeadOlive1",
		minScale = 0.6,
		maxScale = 1.0,
		maxTilt = 4,
		near = false,
		shadow = true,
	},
	Sycamore = {
		pack = MEDITERRANEAN,
		name = "Sycamore1",
		minScale = 0.6,
		maxScale = 0.85,
		maxTilt = 1,
		near = false,
		wind = 0.05,
		shadow = true,
	},
	-- monte seco, piedras y palitos (Forest Pack)
	DryFern = {
		pack = FOREST,
		name = "DyingFern01",
		minScale = 0.6,
		maxScale = 1.0,
		maxTilt = 8,
		near = false,
		wind = 0.3,
	},
	Laurel = {
		pack = FOREST,
		name = "MountainLaurelBush_Var01",
		minScale = 0.7,
		maxScale = 1.2,
		maxTilt = 5,
		near = false,
		wind = 0.2,
		shadow = true,
	},
	Wildflower1 = {
		pack = FOREST,
		name = "WildFlower01",
		minScale = 0.7,
		maxScale = 1.1,
		maxTilt = 10,
		near = true,
		wind = 0.5,
	},
	Wildflower3 = {
		pack = FOREST,
		name = "WildFlower03",
		minScale = 0.7,
		maxScale = 1.1,
		maxTilt = 10,
		near = true,
		wind = 0.5,
	},
	Rock = { pack = FOREST, name = "SmallRock01", minScale = 0.6, maxScale = 1.4, maxTilt = 25, near = true },
	Rocks = {
		pack = FOREST,
		name = "SmallRockGroupVar02",
		minScale = 0.6,
		maxScale = 1.2,
		maxTilt = 10,
		near = true,
	},
	Stick = { pack = FOREST, name = "StickVar01", minScale = 0.6, maxScale = 1.1, maxTilt = 5, near = true },
	-- pradera propia (no la quita el interruptor GRASS: es otra hierba)
	MeadowTall = {
		pack = MEADOW,
		name = "MeadowTall",
		minScale = 0.85,
		maxScale = 1.2,
		maxTilt = 4,
		near = true,
		wind = 0.5,
	},
	MeadowShort = {
		pack = MEADOW,
		name = "MeadowShort",
		minScale = 0.85,
		maxScale = 1.25,
		maxTilt = 4,
		near = true,
		wind = 0.4,
	},
	MeadowFlowers = {
		pack = MEADOW,
		name = "MeadowFlowers",
		minScale = 0.9,
		maxScale = 1.15,
		maxTilt = 6,
		near = true,
		wind = 0.6,
	},
}

local function u(species: string, weight: number): SpeciesUse
	return { species = species, weight = weight }
end

local Weeds = {
	u("Weed1", 1),
	u("Weed2", 1),
	u("Weed3", 1),
	u("Weed4", 1),
	u("Weed5", 1),
	u("Weed6", 1),
	u("Weed7", 1),
}

local function with(base: { SpeciesUse }, extra: { SpeciesUse }): { SpeciesUse }
	local out = table.clone(base)
	for _, e in extra do
		table.insert(out, e)
	end
	return out
end

local Biomes: { [string]: Biome } = {
	-- parques y césped urbano: hierba corta, trébol, alguna flor; matas más altas solo en los bordes
	park = {
		density = 0.22,
		patchScale = 40,
		patchFloor = 0.35,
		dryness = 0.25,
		species = {
			u("Clover", 3),
			u("GrassA", 2),
			u("GrassB", 2),
			u("GrassC", 1.5),
			u("Wildflower1", 0.3),
			u("Wildflower3", 0.3),
			u("Leaves", 0.4),
			u("Rock", 0.1),
			u("Oleander", 0.04),
			u("Olive", 0.015),
			u("Sycamore", 0.008),
		},
		dry = with(Weeds, { u("GrassB", 3), u("Dirt", 2), u("Clover", 1) }),
	},
	-- pradera (terreno LeafyGrass): hierba 3D propia hasta la rodilla y flores amarillas, como
	-- la referencia de Caleb (2026-12-27); cada muestra cubre su celda de 4x4 studs
	meadow = {
		density = 0.85,
		patchScale = 30,
		patchFloor = 0.55,
		dryness = 0.1,
		species = {
			u("MeadowTall", 3),
			u("MeadowShort", 2.5),
			u("MeadowFlowers", 0.8),
			u("Wildflower1", 0.15),
			u("Rock", 0.04),
			u("Oleander", 0.02),
			u("Olive", 0.008),
		},
		dry = { u("MeadowShort", 3), u("MeadowTall", 1), u("Dirt", 0.6), u("Rock", 0.1) },
	},
	-- franja de césped junto a la calle: hierba irregular, maleza y tierra
	roadside = {
		density = 0.3,
		patchScale = 18,
		patchFloor = 0.2,
		dryness = 0.55,
		species = with(
			Weeds,
			{ u("GrassA", 3), u("GrassC", 2), u("Dirt", 1.5), u("Rock", 0.3), u("Oleander", 0.08) }
		),
		dry = with(Weeds, { u("Weed3", 3), u("Dirt", 2), u("Stick", 0.3) }),
	},
	-- solares vacíos: maleza seca en matas y tierra
	lot = {
		density = 0.4,
		patchScale = 22,
		patchFloor = 0.1,
		dryness = 0.75,
		species = with(Weeds, { u("GrassA", 2), u("DirtLarge", 1), u("Rocks", 0.5), u("Stick", 0.5) }),
		dry = with(Weeds, {
			u("Weed3", 2),
			u("DryFern", 0.6),
			u("Dirt", 2),
			u("DirtLarge", 1),
			u("Rocks", 0.6),
			u("Stick", 0.6),
			u("DeadOleander", 0.08),
			u("DeadOlive", 0.03),
		}),
	},
	-- colinas de California: hierba dorada, matorral y piedras
	hills = {
		density = 0.28,
		patchScale = 60,
		patchFloor = 0.25,
		dryness = 0.85,
		species = with(Weeds, {
			u("Laurel", 0.8),
			u("Wildflower1", 0.4),
			u("Rocks", 0.6),
			u("Oleander", 0.15),
			u("Olive", 0.06),
		}),
		dry = with(Weeds, {
			u("Weed3", 3),
			u("DryFern", 1.2),
			u("Laurel", 0.5),
			u("Rocks", 0.8),
			u("Rock", 0.5),
			u("DeadOleander", 0.12),
			u("DeadOlive", 0.05),
		}),
	},
	-- jardines de las casas: flores, plantas ornamentales y helechos
	garden = {
		density = 0.12,
		patchScale = 14,
		patchFloor = 0.15,
		dryness = 0.1,
		species = {
			u("FlowerSmall", 2),
			u("FlowerMed", 1),
			u("MarigoldA", 1.5),
			u("MarigoldB", 1.5),
			u("Shrub1", 1),
			u("Shrub3", 1),
			u("Shrub5", 1),
			u("SnakePlant", 0.6),
			u("Banana", 0.5),
			u("Philodendron", 0.6),
			u("Fern", 0.8),
			u("Clover", 2),
			u("Oleander", 0.3),
			u("Cypress", 0.12),
			u("Fig", 0.06),
		},
	},
	-- playa: casi nada (palitos y piedras sueltas); la vegetación de dunas va aparte
	beach = {
		density = 0.015,
		patchScale = 50,
		patchFloor = 0.2,
		dryness = 0.6,
		species = { u("Stick", 2), u("Rock", 1) },
	},
}

-- POR AHORA SIN HIERBA (Caleb, 2026-12-11): fuera las matas de hierba, maleza y trébol, la hierba
-- interactiva y el pasto nativo del terreno. Quedan flores, arbustos, árboles, piedras y tierra.
-- Para volver a ponerla: GRASS = true (también enciende Terrain.Decoration en MapService).
local GRASS = false
local GRASS_SPECIES = { Clover = true, GrassA = true, GrassB = true, GrassC = true }
-- SIN ÁRBOLES SUELTOS (Caleb, 2026-12-27: "quita el montón de árboles random"): fuera olivos,
-- sicomoros, higueras, cipreses, laureles y adelfas repartidos al azar por parques, praderas, colinas
-- y solares. Las palmeras de las aceras y medianas no son de aquí y se quedan. Volver: TREES = true.
local TREES = false
local TREE_SPECIES = {
	Olive = true,
	DeadOlive = true,
	Sycamore = true,
	Fig = true,
	Cypress = true,
	Laurel = true,
	Oleander = true,
	OleanderBig = true,
	DeadOleander = true,
}
local function isGrass(name: string): boolean
	if not TREES and TREE_SPECIES[name] then
		return true -- se quita igual que la hierba
	end
	if GRASS then
		return false
	end
	return GRASS_SPECIES[name] == true or name:sub(1, 4) == "Weed"
end
if not GRASS or not TREES then
	local function strip(list: { SpeciesUse }?): { SpeciesUse }?
		if not list then
			return nil
		end
		local out = {}
		for _, e in list do
			if not isGrass(e.species) then
				table.insert(out, e)
			end
		end
		return out
	end
	local function weight(list: { SpeciesUse }): number
		local w = 0
		for _, e in list do
			w += e.weight
		end
		return w
	end
	for _, biome in Biomes do
		-- misma cantidad de lo que queda que antes: la densidad baja en proporción
		local before = weight(biome.species)
		biome.species = strip(biome.species) :: { SpeciesUse }
		if before > 0 then
			biome.density *= weight(biome.species) / before
		end
		biome.dry = strip(biome.dry)
	end
end

local Qualities: { [string]: Quality } = {
	Low = {
		radius = 96,
		nearRadius = 48,
		density = 0.35,
		wind = false,
		interaction = false,
		maxPlants = 500,
		budgetMs = 1,
	},
	Medium = {
		radius = 140,
		nearRadius = 64,
		density = 0.6,
		wind = true,
		interaction = false,
		maxPlants = 1200,
		budgetMs = 1.5,
	},
	High = {
		radius = 200,
		nearRadius = 90,
		density = 1,
		wind = true,
		interaction = true,
		maxPlants = 2500,
		budgetMs = 2,
	},
	Ultra = {
		radius = 300,
		nearRadius = 130,
		density = 1.4,
		wind = true,
		interaction = true,
		maxPlants = 5000,
		budgetMs = 3,
	},
}

if not GRASS then
	for _, q in Qualities do
		q.interaction = false
	end
end

return {
	Grass = GRASS,
	Seed = 20261211,
	ChunkSize = 64,
	SampleSpacing = 4, -- un punto candidato cada 4×4 studs (con desplazamiento aleatorio)
	HillHeight = 150, -- césped por encima de esta altura = colinas secas (la ciudad está entre 15 y 140)
	HillSlope = 0.88, -- o con más pendiente que esto (normal.Y): ladera
	Healthy = Color3.fromRGB(255, 255, 255), -- sin teñir
	Dry = Color3.fromRGB(226, 196, 132), -- hierba dorada de California
	Species = Species,
	Biomes = Biomes,
	Qualities = Qualities,
	-- calidad automática: baja la densidad si los FPS caen y la recupera si sobran
	AutoLowFps = 28,
	AutoHighFps = 50,
}
