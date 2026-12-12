--!strict
-- Superficies realistas al estilo de la guía "The Mystery of Duvall Drive" de Roblox:
-- en vez de un solo material repetido, cada tipo de superficie usa su propia variante PBR
-- (MaterialVariant del "Realistic city pack", ya cargadas por LibraryService), con mezcla
-- de variantes para romper la repetición y dar desgaste (parches, cunetas sucias, paredes
-- envejecidas). No añade piezas ni texturas nuevas: no cuesta rendimiento en el móvil.

local MaterialService = game:GetService("MaterialService")

local Surfaces = {}

local function has(name: string): boolean
	return MaterialService:FindFirstChild(name) ~= nil
end

-- primera variante disponible de la lista
local function first(list: { string }): string?
	for _, n in list do
		if has(n) then
			return n
		end
	end
	return nil
end

function Surfaces.apply(root: Instance)
	local t0 = os.clock()
	local rng = Random.new(31)
	local sidewalk = first({ "LaCity Sidewalk", "Concrete 1", "Concrete 2" })
	local gutter = first({ "LaCity Gutter", "Old Concrete", "Concrete 3" })
	local patch = first({ "Asphalt 2", "Asphalt 4" })
	local plasters = {}
	-- estuco CC0 propio (beige y blanco); si no está, el del pack
	for _, n in { "LaCity Stucco Beige", "LaCity Stucco White" } do
		if has(n) then
			table.insert(plasters, n)
		end
	end
	if #plasters == 0 then
		for _, n in { "Plaster 1", "Plaster 2" } do
			if has(n) then
				table.insert(plasters, n)
			end
		end
	end
	local pavers = has("LaCity Pavers") and "LaCity Pavers" or nil
	local oldBrick = has("Old Brick")
	-- la calzada y las aceras son muchas piezas en ángulos distintos: con el patrón normal
	-- la textura cambia de dirección en cada una (mosaico). "Organic" la reparte según la
	-- posición en el mundo y oculta las uniones.
	for _, name in { "Asphalt 1", "Asphalt 2", sidewalk or "", gutter or "" } do
		local v = MaterialService:FindFirstChild(name)
		if v and v:IsA("MaterialVariant") then
			local ok, err = pcall(function()
				v.MaterialPattern = Enum.MaterialPattern.Organic
			end)
			if not ok then
				warn(("[Surfaces] patrón de %s: %s"):format(name, tostring(err)))
			end
		end
	end
	local n = 0
	for _, d in root:GetDescendants() do
		if not d:IsA("BasePart") or d.MaterialVariant ~= "" then
			continue -- los modelos de la tienda ya traen sus propias texturas
		end
		local m = d.Material
		if d.Name == "Sidewalk" and m == Enum.Material.Concrete and sidewalk then
			d.MaterialVariant = sidewalk
		elseif d.Name == "Plaza" and m == Enum.Material.Pavement and pavers then
			d.MaterialVariant = pavers -- plazas de adoquín (el resto de Pavement usa la acera)
		elseif d.Name == "PlotEdge" and m == Enum.Material.Concrete and gutter then
			d.MaterialVariant = gutter -- bordillos de las parcelas (~45 000 piezas)
		elseif d.Name == "Detail" and m == Enum.Material.Concrete and gutter then
			d.MaterialVariant = gutter -- cunetas: hormigón sucio
		elseif d.Name == "Detail" and m == Enum.Material.Asphalt and patch then
			d.MaterialVariant = patch -- parches de asfalto con otra textura
		elseif m == Enum.Material.Plaster and #plasters > 0 then
			-- estuco de casas: Plaster no admite variantes de Concrete, se cambia la base
			d.Material = Enum.Material.Concrete
			d.MaterialVariant = plasters[rng:NextInteger(1, #plasters)]
		elseif m == Enum.Material.Brick and oldBrick and rng:NextNumber() < 0.35 then
			d.MaterialVariant = "Old Brick" -- algunas paredes de ladrillo envejecidas
		else
			continue
		end
		n += 1
	end
	print(("[Surfaces] %d piezas con textura realista en %.1f s"):format(n, os.clock() - t0))
end

return Surfaces
