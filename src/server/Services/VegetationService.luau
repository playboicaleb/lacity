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
			or (d:IsA("Part") and d.Transparency >= 0.95) -- cajas de colisión invisibles de algunos árboles
		then
			d:Destroy()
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

-- PRUEBA TEMPORAL: 5 parcelas numeradas junto a la aparición, cada una con un método distinto
-- para dibujar el césped del terreno (para ver en el iPhone cuál muestra la textura).
--   1 terreno con ranura nueva → "LaCity Grass"   2 ranura nueva → "Grass 1" (pack)
--   3 ranura nueva sin variante                     4 terreno Grass normal (sustitución)
--   5 pieza con MaterialVariant "LaCity Grass"
local function testPads()
	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if not spawn then
		return
	end
	local T = workspace.Terrain
	local ok, err = pcall(function()
		T:SetMaterialSlot(60, Enum.Material.Grass, "LaCity Grass", Color3.new(1, 1, 1))
		T:SetMaterialSlot(61, Enum.Material.Grass, "Grass 1", Color3.new(1, 1, 1))
		T:SetMaterialSlot(62, Enum.Material.Grass, "", Color3.fromRGB(120, 140, 80))
	end)
	if not ok then
		warn("[Vegetation] ranuras: " .. tostring(err))
	end
	local base = spawn.Position + Vector3.new(24, 0, 0)
	for i = 1, 5 do
		local c = base + Vector3.new(0, 0, (i - 3) * 20)
		local y0 = math.floor(c.Y / 4) * 4
		local corner = Vector3.new(math.floor(c.X / 4) * 4, y0, math.floor(c.Z / 4) * 4)
		if i == 5 then
			local p = Instance.new("Part")
			p.Anchored = true
			p.Size = Vector3.new(16, 2, 16)
			p.Position = corner + Vector3.new(8, 3, 8)
			p.Material = Enum.Material.Grass
			p.MaterialVariant = "LaCity Grass"
			p.Color = Color3.new(1, 1, 1)
			p.Parent = workspace
		else
			local idx = ({ 60, 61, 62, 0 })[i] -- ranuras libres (2-22 son los materiales de siempre)
			local region = Region3.new(corner, corner + Vector3.new(16, 4, 16))
			local function arr(v: any)
				local a = {}
				for x = 1, 4 do
					a[x] = {}
					for y = 1, 1 do
						a[x][y] = {}
						for z = 1, 4 do
							a[x][y][z] = v
						end
					end
				end
				return a
			end
			pcall(function()
				if idx == 0 then
					T:FillBlock(
						CFrame.new(corner + Vector3.new(8, 2, 8)),
						Vector3.new(16, 4, 16),
						Enum.Material.Grass
					)
				else
					T:WriteVoxelChannels(region, 4, {
						SolidMaterialIndex = arr(idx),
						SolidOccupancy = arr(1),
						LiquidOccupancy = arr(0),
					})
				end
			end)
		end
		local label = Instance.new("Part")
		label.Anchored = true
		label.CanCollide = false
		label.Transparency = 1
		label.Size = Vector3.one
		label.Position = corner + Vector3.new(8, 9, 8)
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(60, 60)
		gui.AlwaysOnTop = true
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundColor3 = Color3.new(0, 0, 0)
		t.TextColor3 = Color3.new(1, 1, 1)
		t.TextScaled = true
		t.Text = tostring(i)
		t.Parent = gui
		gui.Parent = label
		label.Parent = workspace
	end
end

function VegetationService.start()
	task.spawn(function()
		for _ = 1, 120 do
			if workspace:FindFirstChildWhichIsA("SpawnLocation", true) then
				break
			end
			task.wait(1)
		end
		task.wait(2)
		testPads()
	end)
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
