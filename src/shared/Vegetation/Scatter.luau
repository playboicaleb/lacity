--!strict
-- Reparto determinista de vegetación por chunks (sin APIs de mundo: el que llama da el muestreo).
-- La misma semilla da siempre las mismas plantas en el mismo sitio: al volver a una zona,
-- la hierba no cambia de posición. Separado de la definición de biomas y especies para poder
-- cambiar el motor de reparto (p. ej. por el scattering oficial de Roblox) sin rehacer el mapa.

local Config = require(script.Parent.Parent.Config.Vegetation)

export type Sample = {
	position: Vector3,
	normal: Vector3,
	biome: string?, -- nil = aquí no crece nada (calle, acera, edificio, agua...)
}

export type Placement = {
	species: string,
	cframe: CFrame,
	scale: number,
	tint: Color3?,
	near: boolean, -- solo se muestra cerca (LOD 0-1)
}

local Scatter = {}

-- hash entero estable de un chunk
local function hash(cx: number, cz: number, salt: number): number
	local h =
		bit32.bxor((cx * 73856093) % 4294967296, (cz * 19349663) % 4294967296, (salt * 83492791) % 4294967296)
	return h % 2147483647
end

-- Mancha natural 0..1: ruido de dos escalas (zonas densas, claros y matas)
local function patch(x: number, z: number, scale: number, seed: number): number
	local n = math.noise(x / scale, z / scale, seed)
		+ 0.5 * math.noise(x / (scale * 0.3), z / (scale * 0.3), seed + 3.3)
	return math.clamp(0.5 + n * 0.75, 0, 1)
end
Scatter.patch = patch

local function pickWeighted(list: { Config.SpeciesUse }, r: number): Config.SpeciesUse?
	local total = 0
	for _, u in list do
		total += u.weight
	end
	local acc = r * total
	for _, u in list do
		acc -= u.weight
		if acc <= 0 then
			return u
		end
	end
	return list[#list]
end

--[[
	Planta un chunk. sample(x, z) devuelve el suelo en esa columna (o nil si no hay suelo).
	density: multiplicador de calidad (1 = High).
	Devuelve las plantas y cuántas columnas no tenían suelo (terreno aún sin cargar).
]]
function Scatter.chunk(
	cx: number,
	cz: number,
	density: number,
	sample: (x: number, z: number) -> Sample?
): ({ Placement }, number)
	local size = Config.ChunkSize
	local rng = Random.new(hash(cx, cz, Config.Seed))
	local out: { Placement } = {}
	local missing = 0
	-- rejilla con desplazamiento aleatorio dentro de cada celda (no se ven filas)
	local cell = Config.SampleSpacing
	local n = math.floor(size / cell)
	for i = 0, n - 1 do
		for k = 0, n - 1 do
			local x = cx * size + (i + rng:NextNumber()) * cell
			local z = cz * size + (k + rng:NextNumber()) * cell
			local roll, pick, yaw, tilt, sc, tintR =
				rng:NextNumber(),
				rng:NextNumber(),
				rng:NextNumber(),
				rng:NextNumber(),
				rng:NextNumber(),
				rng:NextNumber()
			local s = sample(x, z)
			if not s then
				missing += 1
				continue
			end
			local biome = s.biome and Config.Biomes[s.biome]
			if not biome then
				continue
			end
			-- densidad local: matas, claros y zonas más secas
			local p = patch(x, z, biome.patchScale, Config.Seed)
			local chance = biome.density * density * (biome.patchFloor + (1 - biome.patchFloor) * p)
			if roll > chance then
				continue
			end
			local dryness = math.clamp(biome.dryness + (patch(x, z, 90, Config.Seed + 11) - 0.5) * 0.6, 0, 1)
			local list = if dryness > 0.55 and biome.dry then biome.dry else biome.species
			local use = pickWeighted(list, pick)
			if not use then
				continue
			end
			local spec = Config.Species[use.species]
			if not spec then
				continue
			end
			local scale = spec.minScale + (spec.maxScale - spec.minScale) * sc
			-- se inclina un poco con la pendiente y un poco al azar (no todas rectas)
			local up = s.normal:Lerp(Vector3.yAxis, 0.6).Unit
			local base = CFrame.lookAlong(
				s.position,
				up:Cross(Vector3.xAxis).Magnitude > 0.01 and up:Cross(Vector3.xAxis) or Vector3.zAxis,
				up
			)
			local cf = CFrame.new(s.position)
				* CFrame.fromMatrix(Vector3.zero, base.XVector, base.YVector, base.ZVector)
				* CFrame.Angles((tilt - 0.5) * math.rad(spec.maxTilt), yaw * math.pi * 2, 0)
			local tint: Color3? = nil
			if spec.tint then
				-- de sano a seco según la zona, con algo de variación por planta
				local t = math.clamp(dryness + (tintR - 0.5) * 0.3, 0, 1)
				tint = Config.Healthy:Lerp(Config.Dry, t)
			end
			table.insert(out, {
				species = use.species,
				cframe = cf,
				scale = scale,
				tint = tint,
				near = spec.near,
			})
		end
	end
	return out, missing
end

return Scatter
