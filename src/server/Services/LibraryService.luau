--!strict
-- Modelos de la tienda (ver shared/Config/Models): los carga, les quita los scripts, los ancla
-- y los deja como plantillas para el mapa. También monta una GALERÍA en el cielo para verlos
-- todos a tamaño original, con su número y cuántas piezas tienen: pisa el letrero "GALERÍA"
-- junto al punto de aparición para ir, y el de "VOLVER" para regresar.

local CollectionService = game:GetService("CollectionService")
local InsertService = game:GetService("InsertService")
local Models = require(game:GetService("ReplicatedStorage").Shared.Config.Models)

local LibraryService = {}

export type Template = {
	model: Model,
	label: string,
	kind: string,
	area: string?,
	chance: number,
	size: Vector3,
	parts: number,
	native: boolean?, -- se usa a su tamaño real (props que vienen dentro del juego)
}

local templates: { Template } = {}
local loaded = false

local GALLERY_HEIGHT = 900

-- Quita scripts (posibles virus), ancla todo y pone el pivote en el centro de la base.
local function sanitize(model: Model): number
	local parts = 0
	for _, d in model:GetDescendants() do
		if
			d:IsA("LuaSourceContainer")
			or d:IsA("ScreenGui")
			or d:IsA("Sound")
			or d:IsA("Camera")
			or d:IsA("Humanoid")
			or d:IsA("ProximityPrompt")
			or d:IsA("Light")
			or d:IsA("Beam")
		then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			parts += 1
		end
	end
	model.PrimaryPart = nil
	local cf, size = model:GetBoundingBox()
	model.WorldPivot = CFrame.new(cf.Position - Vector3.new(0, size.Y / 2, 0))
	return parts
end

-- Un paquete puede traer un solo edificio o varios: cada Model (o pieza suelta) es una plantilla.
local function unpack(container: Instance): { Model }
	local out = {}
	local children = container:GetChildren()
	if #children == 1 and children[1]:IsA("Model") then
		local inner = children[1]
		local sub = 0
		for _, c in inner:GetChildren() do
			if c:IsA("Model") then
				sub += 1
			end
		end
		if sub >= 2 and sub >= #inner:GetChildren() / 2 then
			children = inner:GetChildren() -- es un pack: cada hijo es un modelo
		end
	end
	for _, c in children do
		if c:IsA("Model") then
			table.insert(out, c)
		elseif c:IsA("BasePart") then
			local m = Instance.new("Model")
			m.Name = c.Name
			c.Parent = m
			table.insert(out, m)
		end
	end
	return out
end

function LibraryService.load()
	if loaded then
		return
	end
	loaded = true
	for i, entry in Models do
		local ok, result = pcall(InsertService.LoadAsset, InsertService, entry.id)
		if not ok then
			warn(("[Library] #%d (%d) no se pudo cargar: %s"):format(i, entry.id, tostring(result)))
			continue
		end
		if entry.kind == "lighting" then
			-- cielo de la tienda: solo se usa su Sky (fondo, sol, luna). La atmósfera y los efectos
			-- los controla el sistema de cielo (SkyController), que los calcula según la hora y el clima.
			local Lighting = game:GetService("Lighting")
			for _, d in (result :: Instance):GetDescendants() do
				if d:IsA("Sky") then
					for _, old in Lighting:GetChildren() do
						if old.ClassName == d.ClassName then
							old:Destroy()
						end
					end
					d.Parent = Lighting
					print(("[Library] #%d efecto %s aplicado"):format(i, d.ClassName))
				end
			end
			continue
		end
		if entry.kind == "materials" then
			-- materiales PBR: van a MaterialService y sustituyen a los de Roblox en todo el mapa
			local MaterialService = game:GetService("MaterialService")
			local n = 0
			for _, d in (result :: Instance):GetDescendants() do
				if d:IsA("MaterialVariant") then
					d.Parent = MaterialService
					n += 1
				end
			end
			for material, variant in entry.overrides or {} do
				local ok2, err = pcall(function()
					MaterialService:SetBaseMaterialOverride((Enum.Material :: any)[material], variant)
				end)
				if not ok2 then
					warn(("[Library] material %s: %s"):format(material, tostring(err)))
				end
			end
			print(("[Library] #%d: %d materiales PBR"):format(i, n))
			continue
		end
		local root: Instance = result :: Instance
		if entry.path then
			for _, name in string.split(entry.path, "/") do
				local nextInst = root:FindFirstChild(name, true)
				if not nextInst then
					warn(("[Library] #%d: no encuentro '%s'"):format(i, name))
					break
				end
				root = nextInst
			end
		end
		local list = if entry.path
			then (function()
				local out = {}
				for _, c in root:GetChildren() do
					if c:IsA("Model") then
						table.insert(out, c)
					end
				end
				return out
			end)()
			elseif entry.whole then (function()
				-- el paquete entero es un solo objeto (banco, gasolinera...)
				local kids = root:GetChildren()
				if #kids == 1 and kids[1]:IsA("Model") then
					return { kids[1] :: Model }
				end
				local m = Instance.new("Model")
				m.Name = "Whole"
				for _, c in kids do
					c.Parent = m
				end
				return { m }
			end)()
			else unpack(root)
		for j, model in list do
			local parts = sanitize(model)
			local _, size = model:GetBoundingBox()
			model.Parent = nil
			table.insert(templates, {
				model = model,
				label = ("%d.%d %s"):format(i, j, model.Name),
				kind = entry.kind,
				area = entry.area,
				chance = entry.chance or 0.7,
				size = size,
				parts = parts,
			})
			print(
				("[Library] %d.%d %s: %d piezas, %.0fx%.0fx%.0f"):format(
					i,
					j,
					model.Name,
					parts,
					size.X,
					size.Y,
					size.Z
				)
			)
		end
	end
	-- Modelos que vienen dentro del juego (assets/Props.rbxm, sacados de los mapas que mandó
	-- Caleb): cada hijo lleva su tipo en el atributo Kind.
	local bundled = game:GetService("ServerStorage"):FindFirstChild("Props")
	for j, model in if bundled then bundled:GetChildren() else {} do
		local kind = model:GetAttribute("Kind")
		if not model:IsA("Model") or type(kind) ~= "string" then
			continue
		end
		local parts = sanitize(model)
		local _, size = model:GetBoundingBox()
		model.Parent = nil
		table.insert(templates, {
			model = model,
			label = ("P.%d %s"):format(j, model.Name),
			kind = kind,
			area = nil,
			chance = 0.7,
			size = size,
			parts = parts,
			native = true,
		})
		print(("[Library] P.%d %s (%s): %d piezas"):format(j, model.Name, kind, parts))
	end
end

-- Devuelve un clon escalado para un solar de sx x sz con altura h (o nil para usar el
-- edificio por código). Elige la plantilla que mejor encaja en forma y altura, girándola
-- 90° si así cabe mejor.
function LibraryService.pick(
	kind: string,
	area: string,
	sx: number,
	sz: number,
	rng: Random,
	h: number?
): Model?
	local best, bestScore, bestScale, bestTurn = nil, math.huge, 1, false
	for _, t in templates do
		if not table.find(string.split(t.kind, ","), kind) or (t.area ~= nil and t.area ~= area) then
			continue
		end
		for _, turn in { false, true } do
			local w, d = if turn then t.size.Z else t.size.X, if turn then t.size.X else t.size.Z
			local scale = math.min(sx / w, sz / d)
			if scale < 0.7 or scale > 1.5 then -- más fuera de esto, puertas y ventanas se ven de juguete
				continue
			end
			local fill = (w * scale * d * scale) / (sx * sz) -- cuánto del solar ocupa
			local score = (1 - fill) * 2 + rng:NextNumber() * 0.6
			if h then
				score += math.abs(math.log((t.size.Y * scale) / math.max(h, 10)))
			end
			if score < bestScore then
				best, bestScore, bestScale, bestTurn = t, score, scale, turn
			end
		end
	end
	if not best or rng:NextNumber() > best.chance then
		return nil
	end
	local clone = best.model:Clone()
	clone:ScaleTo(clone:GetScale() * bestScale)
	if bestTurn then
		clone.WorldPivot = clone.WorldPivot * CFrame.Angles(0, math.pi / 2, 0)
	end
	return clone
end

-- Una copia de un objeto de la tienda (farol, palmera...) escalada a una altura (nil si no hay)
function LibraryService.prop(kind: string, height: number, rng: Random): Model?
	local options = {}
	for _, t in templates do
		if t.kind == kind then
			table.insert(options, t)
		end
	end
	if #options == 0 then
		return nil
	end
	local t = options[rng:NextInteger(1, #options)]
	local clone = t.model:Clone()
	if not t.native then
		clone:ScaleTo(clone:GetScale() * height / math.max(t.size.Y, 1))
	end
	if kind == "lamp" then
		-- StreetLightController enciende de noche las farolas cercanas
		CollectionService:AddTag(clone, "StreetLamp")
	end
	return clone
end

local function label(part: BasePart, text: string, offset: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(260, 50)
	gui.StudsOffset = Vector3.new(0, offset, 0)
	gui.MaxDistance = 400
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 0.3
	t.BackgroundColor3 = Color3.new(0, 0, 0)
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.Text = text
	t.Parent = gui
	gui.Parent = part
end

local function pad(position: Vector3, text: string, color: Color3, target: () -> Vector3, parent: Instance)
	local p = Instance.new("Part")
	p.Name = "Pad_" .. text
	p.Anchored = true
	p.Size = Vector3.new(10, 1, 10)
	p.Position = position
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Parent = parent
	label(p, text, 6)
	local busy: { [Model]: boolean } = {}
	p.Touched:Connect(function(hit)
		local char = hit.Parent
		if not char or not char:IsA("Model") or busy[char] then
			return
		end
		local root = char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and char:FindFirstChildOfClass("Humanoid") then
			busy[char] = true
			char:PivotTo(CFrame.new(target() + Vector3.new(0, 5, 0)))
			task.delay(2, function()
				busy[char] = nil
			end)
		end
	end)
end

-- Galería en el cielo sobre el punto de aparición: todos los modelos en fila, a tamaño original.
function LibraryService.buildGallery(spawnAt: Vector3)
	if #templates == 0 then
		return
	end
	local folder = Instance.new("Model")
	folder.Name = "Gallery"
	folder.Parent = workspace
	local base = Vector3.new(spawnAt.X, GALLERY_HEIGHT, spawnAt.Z)
	local x, rowZ, rowDepth, totalW = 0, 0, 0, 0
	local ROW_WIDTH = 1200
	for _, t in templates do
		if x > 0 and x + t.size.X > ROW_WIDTH then
			x, rowZ, rowDepth = 0, rowZ + rowDepth + 40, 0
		end
		local clone = t.model:Clone()
		local at = base + Vector3.new(x + t.size.X / 2, 0, rowZ + t.size.Z / 2)
		clone:PivotTo(CFrame.new(at))
		clone.Parent = folder
		local marker = Instance.new("Part")
		marker.Anchored = true
		marker.Transparency = 1
		marker.CanCollide = false
		marker.Size = Vector3.one
		marker.Position = at + Vector3.new(0, 2, -t.size.Z / 2 - 6)
		marker.Parent = folder
		label(marker, ("%s · %d piezas"):format(t.label, t.parts), 4)
		x += t.size.X + 30
		totalW = math.max(totalW, x)
		rowDepth = math.max(rowDepth, t.size.Z)
	end
	local floor = Instance.new("Part")
	floor.Name = "GalleryFloor"
	floor.Anchored = true
	floor.Size = Vector3.new(totalW + 80, 2, rowZ + rowDepth + 100)
	floor.Position = base + Vector3.new(totalW / 2, -1, (rowZ + rowDepth) / 2 - 20)
	floor.Color = Color3.fromRGB(200, 200, 205)
	floor.Material = Enum.Material.Concrete
	floor.Parent = folder
	local entry = base + Vector3.new(-20, 1, -40)
	pad(spawnAt + Vector3.new(14, 1, 0), "GALERÍA", Color3.fromRGB(255, 170, 40), function()
		return entry
	end, workspace)
	pad(base + Vector3.new(-20, 0.5, -55), "VOLVER", Color3.fromRGB(60, 160, 255), function()
		return spawnAt
	end, folder)
end

function LibraryService.palm(height: number, rng: Random): Model?
	return LibraryService.prop("palm", height, rng)
end

-- Copia a tamaño original (edificios especiales). nil si no hay.
function LibraryService.get(kind: string): Model?
	for _, t in templates do
		if t.kind == kind then
			return t.model:Clone()
		end
	end
	return nil
end

-- Tamaño original de una plantilla
function LibraryService.size(kind: string): Vector3?
	for _, t in templates do
		if t.kind == kind then
			return t.size
		end
	end
	return nil
end

function LibraryService.count(): number
	return #templates
end

return LibraryService
