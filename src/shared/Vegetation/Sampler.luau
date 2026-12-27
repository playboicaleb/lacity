--!strict
-- Qué hay en el suelo en una columna (x, z): un rayo hacia abajo decide el bioma.
-- Lo usan el cliente (para plantar) y las pruebas del servidor (para medir), así que el
-- reparto sale igual en los dos.
--   Terreno: césped → parque (o colinas si está alto), tierra → solar o colinas si hay
--   pendiente, roca → colinas, arena → playa, agua → nada.
--   Piezas: franja "Verge" junto a la calle → borde de carretera; jardín de una casa
--   ("Foundation" de césped) → jardín. Cualquier otra pieza (calle, acera, edificio) → nada.
--   Dentro de un solar vacío (etiqueta "Plot") → solar abandonado.
--   Zonas manuales: piezas con la etiqueta "VegetationZone" y el atributo Biome (o "none").

local CollectionService = game:GetService("CollectionService")

local Config = require(script.Parent.Parent.Config.Vegetation)
local Scatter = require(script.Parent.Scatter)

export type Sampler = {
	sample: (x: number, z: number) -> Scatter.Sample?,
	setIgnore: (list: { Instance }) -> (),
}

type Rect = { cf: CFrame, half: Vector3, biome: string }

local Sampler = {}

local function rectsFor(tag: string, biomeOf: (Instance) -> string?): { Rect }
	local out: { Rect } = {}
	for _, inst in CollectionService:GetTagged(tag) do
		local biome = biomeOf(inst)
		if not biome then
			continue
		end
		if inst:IsA("Model") then
			local size = inst:GetAttribute("Size")
			local cf, box = inst:GetBoundingBox()
			local rot = inst:GetAttribute("Rot")
			if typeof(size) == "Vector3" and type(rot) == "number" then
				cf = CFrame.new(cf.Position) * CFrame.Angles(0, math.rad(-rot), 0)
				box = Vector3.new(size.X, 400, size.Z)
			end
			table.insert(out, { cf = cf, half = box / 2, biome = biome })
		elseif inst:IsA("BasePart") then
			table.insert(out, { cf = inst.CFrame, half = inst.Size / 2, biome = biome })
		end
	end
	return out
end

-- rejilla de búsqueda: cada rectángulo se apunta en las celdas que toca (miles de solares)
local CELL = 64
local function bucket(list: { Rect }): { [number]: { Rect } }
	local grid: { [number]: { Rect } } = {}
	for _, r in list do
		local ext = math.max(r.half.X, r.half.Z) * 1.42
		local p = r.cf.Position
		for i = math.floor((p.X - ext) / CELL), math.floor((p.X + ext) / CELL) do
			for k = math.floor((p.Z - ext) / CELL), math.floor((p.Z + ext) / CELL) do
				local key = i * 65536 + k
				local cell = grid[key]
				if not cell then
					cell = {}
					grid[key] = cell
				end
				table.insert(cell, r)
			end
		end
	end
	return grid
end

local function inside(r: Rect, p: Vector3): boolean
	local l = r.cf:PointToObjectSpace(p)
	return math.abs(l.X) <= r.half.X and math.abs(l.Z) <= r.half.Z
end

function Sampler.new(): Sampler
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = false
	local zones: { [number]: { Rect } } = {}
	local plots: { [number]: { Rect } } = {}
	local dirty = true
	local function refresh()
		zones = bucket(rectsFor("VegetationZone", function(inst)
			local b = inst:GetAttribute("Biome")
			return if type(b) == "string" then b else "none"
		end))
		plots = bucket(rectsFor("Plot", function()
			return "lot"
		end))
		dirty = false
	end
	-- las parcelas y zonas llegan poco a poco con el streaming
	for _, tag in { "Plot", "VegetationZone" } do
		CollectionService:GetInstanceAddedSignal(tag):Connect(function()
			dirty = true
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function()
			dirty = true
		end)
	end

	local function biomeFor(hit: RaycastResult): string?
		local inst = hit.Instance
		local m = hit.Material
		if inst:IsA("Terrain") then
			if m == Enum.Material.Water then
				return nil
			elseif m == Enum.Material.Sand or m == Enum.Material.Mud then
				return "beach"
			elseif m == Enum.Material.Rock or m == Enum.Material.Basalt then
				return "hills"
			elseif m == Enum.Material.Ground then
				return if hit.Normal.Y < Config.HillSlope or hit.Position.Y > Config.HillHeight
					then "hills"
					else "lot"
			elseif m == Enum.Material.LeafyGrass then
				-- pradera con hierba 3D propia; solo las laderas muy empinadas pasan a colina
				return if hit.Normal.Y < Config.HillSlope then "hills" else "meadow"
			elseif m == Enum.Material.Grass then
				return if hit.Normal.Y < Config.HillSlope or hit.Position.Y > Config.HillHeight
					then "hills"
					else "park"
			end
			return nil
		end
		if inst.Name == "Verge" then
			return "roadside"
		elseif
			inst.Name == "Foundation"
			and inst:IsA("BasePart")
			and inst.Material == Enum.Material.Grass
		then
			return "garden"
		end
		return nil
	end

	local self = {}
	function self.setIgnore(list: { Instance })
		params.FilterDescendantsInstances = list
	end
	function self.sample(x: number, z: number): Scatter.Sample?
		if dirty then
			refresh()
		end
		local hit = workspace:Raycast(Vector3.new(x, 2000, z), Vector3.new(0, -4000, 0), params)
		if not hit then
			return nil
		end
		local biome = biomeFor(hit)
		local p = hit.Position
		local key = math.floor(p.X / CELL) * 65536 + math.floor(p.Z / CELL)
		if biome then
			for _, r in plots[key] or {} do
				if inside(r, p) then
					biome = if hit.Instance:IsA("Terrain") then "lot" else nil
					break
				end
			end
		end
		for _, r in zones[key] or {} do
			if inside(r, p) then
				biome = if r.biome == "none" then nil else r.biome
				break
			end
		end
		return { position = p, normal = hit.Normal, biome = biome }
	end
	return self :: Sampler
end

return Sampler
