--!strict
-- Prepara las plantillas de vegetación para los clientes. La vegetación es decorativa y se
-- genera en cada cliente (no viaja por la red): aquí solo se cargan los packs de la tienda
-- (Config/Vegetation), se les quitan scripts, partículas y piezas de colisión, y se dejan
-- en ReplicatedStorage.Vegetation listas para clonar, con el pivote en la base.
-- También prepara la malla de hierba interactiva de SkinnedGrass (de xander22, rigged con
-- huesos: se dobla al pasar), que el cliente usa solo cerca del jugador.

local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.Vegetation)

local SKINNED_GRASS = 87377915371959

local VegetationService = {}

local packs: { [number]: Instance | false } = {}

local function pack(id: number): Instance?
	if packs[id] == nil then
		local ok, result = pcall(InsertService.LoadAsset, InsertService, id)
		if ok then
			packs[id] = result
		else
			warn(("[Vegetation] pack %d no carga: %s"):format(id, tostring(result)))
			packs[id] = false
		end
	end
	return packs[id] or nil
end

-- deja solo lo que se ve; todo anclado, sin colisión ni consultas (no estorba al conducir)
local function clean(root: Instance, shadow: boolean)
	for _, d in root:GetDescendants() do
		if
			d:IsA("LuaSourceContainer")
			or d:IsA("ParticleEmitter")
			or d:IsA("Sound")
			or d:IsA("Light")
			or d:IsA("JointInstance")
			or d:IsA("Constraint")
			or (d:IsA("Attachment") and not d:IsA("Bone"))
		then
			d:Destroy()
		elseif d:IsA("Part") and d.Transparency >= 0.95 then
			d:Destroy() -- cajas de colisión invisibles de algunos árboles
		end
	end
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = shadow
			d.Massless = true
		end
	end
end

local function template(key: string, spec: Config.Species): Model?
	local source = pack(spec.pack)
	local found = source and source:FindFirstChild(spec.name, true)
	if not found or not (found:IsA("Model") or found:IsA("BasePart")) then
		warn(("[Vegetation] %s: no está %s en el pack %d"):format(key, spec.name, spec.pack))
		return nil
	end
	local model = Instance.new("Model")
	model.Name = key
	local copy = found:Clone()
	copy.Parent = model
	clean(model, spec.shadow == true)
	local parts = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	if parts == 0 then
		return nil
	end
	-- pivote en el centro de la base, sin giro
	local cf, size = model:GetBoundingBox()
	local pivot = CFrame.new(cf.Position - Vector3.new(0, size.Y / 2, 0))
	model.WorldPivot = pivot
	model:PivotTo(CFrame.new())
	-- cada pieza se mece desde la base de la planta (WindShake usa PivotOffset)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.PivotOffset = d.CFrame:ToObjectSpace(CFrame.new())
		end
	end
	model:SetAttribute("Height", size.Y)
	model:SetAttribute("Parts", parts)
	return model
end

function VegetationService.start()
	local folder = Instance.new("Folder")
	folder.Name = "Vegetation"
	local t0 = os.clock()
	local made = 0
	for key, spec in Config.Species do
		local m = template(key, spec)
		if m then
			m.Parent = folder
			made += 1
		end
	end
	-- hierba interactiva: el modelo de la tarjeta de hierba con huesos
	local sg = pack(SKINNED_GRASS)
	local card = sg and sg:FindFirstChild("GrassCard", true)
	local models = card and card:FindFirstChild("Models")
	local mesh = models and models:FindFirstChildWhichIsA("Model")
	if mesh then
		local m = mesh:Clone()
		m.Name = "InteractiveGrass"
		clean(m, false)
		local part = m:FindFirstChildWhichIsA("MeshPart")
		if part then
			part.CastShadow = false
			m.PrimaryPart = part
		end
		m.Parent = folder
	end
	folder.Parent = ReplicatedStorage
	print(("[Vegetation] %d especies listas en %.2f s"):format(made, os.clock() - t0))
	packs = {}
end

return VegetationService
