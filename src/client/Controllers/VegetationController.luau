--!strict
-- Vegetación del cliente, en tres niveles:
--   1. Césped del terreno (Terrain.Decoration + texturas fotográficas): gratis, en todo el mapa.
--   2. Plantas 3D (matas, maleza, flores, arbustos, árboles mediterráneos) repartidas por
--      chunks alrededor de la cámara, siempre en el mismo sitio (Scatter es determinista).
--      Lo pequeño solo cerca; lo grande también lejos. Se reutilizan instancias (pool).
--      El viento las mece con WindShake (MIT, boatbomber) siguiendo workspace.GlobalWind,
--      que pone el sistema de cielo según el clima.
--   3. Hierba interactiva (malla con huesos de SkinnedGrass, de xander22) solo en las baldosas
--      más cercanas: se aparta al pasar caminando o en coche y vuelve con rebote.
-- La calidad sigue a la del cielo (Low/Medium/High/Ultra, panel de pruebas incluido) y además
-- baja sola la densidad si los FPS caen. Estadísticas en atributos de workspace.VegetationClient.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Vegetation)
local Scatter = require(Shared.Vegetation.Scatter)
local SamplerMod = require(Shared.Vegetation.Sampler)
local WindShake = require(Shared.Vendor.WindShake) :: any

local VegetationController = {}

local player = Players.LocalPlayer
local SkyController: any = nil
local templates: Folder
local root: Folder
local sampler: SamplerMod.Sampler

local PARK = CFrame.new(0, -5000, 0)

type Plant = { model: Model, species: string, shaking: { BasePart } }
type Chunk = {
	cx: number,
	cz: number,
	plan: { Scatter.Placement }?,
	far: { Plant },
	near: { Plant },
	nearOn: boolean,
	retryAt: number,
	fails: number?,
}

local chunks: { [number]: Chunk } = {}
local pool: { [string]: { Model } } = {}
local plantCount = 0
local quality: Config.Quality = Config.Qualities.High
local qualityName = "High"
local autoScale = 1
local planDensity = 1

local function key(cx: number, cz: number): number
	return cx * 65536 + cz
end

-- ===== pool de instancias =====
local function acquire(species: string): Model?
	local list = pool[species]
	if list and #list > 0 then
		return table.remove(list)
	end
	local t = templates:FindFirstChild(species)
	if not t then
		return nil
	end
	local m = (t :: Model):Clone()
	m.Parent = root
	return m
end

local function release(p: Plant)
	for _, part in p.shaking do
		WindShake:RemoveObjectShake(part)
	end
	table.clear(p.shaking)
	p.model:PivotTo(PARK)
	local list = pool[p.species]
	if not list then
		list = {}
		pool[p.species] = list
	end
	table.insert(list, p.model)
	plantCount -= 1
end

local function place(pl: Scatter.Placement, withWind: boolean): Plant?
	if plantCount >= quality.maxPlants then
		return nil
	end
	local m = acquire(pl.species)
	if not m then
		return nil
	end
	local scale = pl.scale
	if math.abs(m:GetScale() - scale) > 0.01 then
		m:ScaleTo(scale)
	end
	m:PivotTo(pl.cframe)
	if pl.tint then
		for _, d in m:GetDescendants() do
			if d:IsA("SurfaceAppearance") then
				pcall(function()
					(d :: any).Color = pl.tint
				end)
			end
		end
	end
	local p: Plant = { model = m, species = pl.species, shaking = {} }
	local spec = Config.Species[pl.species]
	if withWind and spec and spec.wind then
		for _, d in m:GetDescendants() do
			if d:IsA("BasePart") then
				-- fuerza propia de la especie (un árbol se mece menos que la hierba) por la del clima
				d:SetAttribute(
					"WindPower",
					spec.wind * math.clamp(workspace.GlobalWind.Magnitude / 8, 0.3, 3)
				)
				WindShake:AddObjectShake(d)
				table.insert(p.shaking, d)
			end
		end
	end
	plantCount += 1
	return p
end

-- ===== chunks =====
local function unloadNear(c: Chunk)
	for _, p in c.near do
		release(p)
	end
	table.clear(c.near)
	c.nearOn = false
end

local function unload(c: Chunk)
	unloadNear(c)
	for _, p in c.far do
		release(p)
	end
	table.clear(c.far)
	chunks[key(c.cx, c.cz)] = nil
end

local function plan(c: Chunk): boolean
	local list, missing = Scatter.chunk(c.cx, c.cz, planDensity, sampler.sample)
	local total = (Config.ChunkSize / Config.SampleSpacing) ^ 2
	if missing > total * 0.3 then
		-- el terreno de esta zona aún no ha llegado (streaming): se reintenta luego
		c.fails = (c.fails or 0) + 1
		c.retryAt = os.clock() + math.min(2, 0.25 * c.fails)
		return false
	end
	c.plan = list
	return true
end

local function buildFar(c: Chunk)
	for _, pl in c.plan :: { Scatter.Placement } do
		if not pl.near then
			local p = place(pl, quality.wind)
			if p then
				table.insert(c.far, p)
			end
		end
	end
end

local function buildNear(c: Chunk)
	for _, pl in c.plan :: { Scatter.Placement } do
		if pl.near then
			local p = place(pl, quality.wind)
			if p then
				table.insert(c.near, p)
			end
		end
	end
	c.nearOn = true
end

-- ===== hierba interactiva (SkinnedGrass) =====
local TILE = 100
type Tile = {
	model: Model,
	bones: { Bone },
	base: { CFrame },
	push: { number },
	dir: { Vector3 },
	ti: number,
	tk: number,
}
local tiles: { [number]: Tile } = {}
local tilePool: { Model } = {}
local GOOD = { park = true, roadside = true, lot = true, hills = true }

local function releaseTile(t: Tile)
	t.model:PivotTo(PARK)
	table.insert(tilePool, t.model)
end

local function buildTile(ti: number, tk: number): Tile?
	local tpl = templates:FindFirstChild("InteractiveGrass") :: Model?
	if not tpl then
		return nil
	end
	local m = table.remove(tilePool) or tpl:Clone()
	local part = m.PrimaryPart :: MeshPart
	local center = Vector3.new((ti + 0.5) * TILE, 0, (tk + 0.5) * TILE)
	local s = sampler.sample(center.X, center.Z)
	if not s then
		table.insert(tilePool, m)
		return nil
	end
	m:PivotTo(CFrame.new(center.X, s.position.Y, center.Z))
	m.Parent = root
	local bones: { Bone } = {}
	local base: { CFrame } = {}
	local tint = Config.Healthy
	local dryAcc, n = 0, 0
	-- cada hueso (mata) se pega al suelo; donde no hay césped se esconde bajo tierra
	for _, b in part:GetDescendants() do
		if b:IsA("Bone") then
			b.Transform = CFrame.identity
			local wp = b.WorldPosition
			local g = sampler.sample(wp.X, wp.Z)
			if g and g.biome and GOOD[g.biome] then
				b.WorldPosition = g.position
				dryAcc += Config.Biomes[g.biome].dryness
				n += 1
			else
				b.WorldPosition = Vector3.new(wp.X, (g and g.position.Y or s.position.Y) - 8, wp.Z)
			end
			table.insert(bones, b)
			table.insert(base, b.WorldCFrame)
		end
	end
	if n > 0 then
		tint = Color3.fromRGB(150, 165, 95):Lerp(Color3.fromRGB(190, 170, 110), dryAcc / n)
	end
	local sa = part:FindFirstChildWhichIsA("SurfaceAppearance")
	if sa then
		pcall(function()
			(sa :: any).Color = tint
		end)
	end
	local push = table.create(#bones, 0)
	local dir = table.create(#bones, Vector3.zAxis)
	return { model = m, bones = bones, base = base, push = push, dir = dir, ti = ti, tk = tk }
end

local windClock = 0
local function stepTiles(dt: number, focus: Vector3)
	local want: { [number]: boolean } = {}
	if quality.interaction then
		local fi, fk = math.floor(focus.X / TILE), math.floor(focus.Z / TILE)
		for i = fi - 1, fi + 1 do
			for k = fk - 1, fk + 1 do
				local c = Vector3.new((i + 0.5) * TILE, focus.Y, (k + 0.5) * TILE)
				if (c - focus).Magnitude < TILE * 1.3 then
					want[key(i, k)] = true
					if not tiles[key(i, k)] then
						local t = buildTile(i, k)
						if t then
							tiles[key(i, k)] = t
						end
						break -- una baldosa nueva por frame como mucho
					end
				end
			end
		end
	end
	for k, t in tiles do
		if not want[k] then
			releaseTile(t)
			tiles[k] = nil
		end
	end
	-- quién empuja la hierba: personajes y vehículos cercanos
	local pushers: { { pos: Vector3, r: number } } = {}
	for _, plr in Players:GetPlayers() do
		local char = plr.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp and (hrp.Position - focus).Magnitude < 150 then
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local seat = hum and hum.SeatPart
			local speed = hrp.AssemblyLinearVelocity.Magnitude
			table.insert(
				pushers,
				{ pos = hrp.Position, r = if seat then 9 else 3.5 + math.min(speed, 24) / 12 }
			)
		end
	end
	windClock += dt
	local wind = workspace.GlobalWind
	local windDir = if wind.Magnitude > 0.01 then wind.Unit else Vector3.xAxis
	local windAmp = math.rad(4 + math.min(wind.Magnitude, 30) * 0.8)
	for _, t in tiles do
		for i, b in t.bones do
			local cf = t.base[i]
			local p = cf.Position
			if (p - focus).Magnitude > 60 then
				continue
			end
			-- empuje: sube rápido, vuelve despacio con un pequeño rebote
			local target = 0
			for _, q in pushers do
				local d = Vector3.new(p.X - q.pos.X, 0, p.Z - q.pos.Z)
				local dist = d.Magnitude
				if dist < q.r + 2 and math.abs(p.Y - q.pos.Y) < 8 then
					local f = 1 - math.clamp((dist - q.r) / 2, 0, 1)
					if f > target then
						target = f
						t.dir[i] = if dist > 0.01 then d.Unit else Vector3.xAxis
					end
				end
			end
			local cur = t.push[i]
			if target > cur then
				cur = cur + (target - cur) * math.min(1, dt * 18)
			else
				cur = math.max(0, cur - dt * 0.9)
			end
			t.push[i] = cur
			local back = TweenService:GetValue(1 - cur, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out)
			local bend = (1 - back) * math.rad(70)
			-- viento: onda que recorre el campo (no se mueven todas a la vez)
			local phase = windClock * (1.2 + wind.Magnitude / 20) + math.noise(p.X / 18, p.Z / 18) * 3
			local sway = math.sin(phase) * windAmp
			local axisW = windDir:Cross(Vector3.yAxis)
			local axisP = t.dir[i]:Cross(Vector3.yAxis)
			local rot = CFrame.fromAxisAngle(axisW.Magnitude > 0 and axisW.Unit or Vector3.xAxis, -sway)
			if bend > 0.001 and axisP.Magnitude > 0 then
				rot = CFrame.fromAxisAngle(axisP.Unit, -bend) * rot
			end
			b.WorldCFrame = CFrame.new(p) * rot * (cf - cf.Position)
		end
	end
end

-- ===== bucle principal =====
local function focusPoint(): (Vector3, Vector3)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		-- mira un poco hacia delante cuando va rápido (en coche se genera antes de llegar)
		local v = hrp.AssemblyLinearVelocity
		local delta = Vector3.new(v.X, 0, v.Z) * 1.2
		-- No separar la zona prevista del radio que rodea al jugador.
		local limit = quality.radius * 0.85
		if delta.Magnitude > limit then
			delta = delta.Unit * limit
		end
		return hrp.Position, hrp.Position + delta
	end
	local cam = workspace.CurrentCamera
	return cam.Focus.Position, cam.Focus.Position
end

local fpsAcc, fpsFrames, lowStreak, highStreak = 0, 0, 0, 0
local function updateQuality(dt: number)
	fpsAcc += dt
	fpsFrames += 1
	if fpsAcc < 4 then
		return
	end
	local fps = fpsFrames / fpsAcc
	fpsAcc, fpsFrames = 0, 0
	root:SetAttribute("FPS", math.floor(fps))
	-- calidad automática con margen para no cambiar a cada rato
	if fps < Config.AutoLowFps then
		lowStreak += 1
		highStreak = 0
	elseif fps > Config.AutoHighFps then
		highStreak += 1
		lowStreak = 0
	else
		lowStreak, highStreak = 0, 0
	end
	local newScale = autoScale
	if lowStreak >= 2 and autoScale > 0.4 then
		newScale = math.max(0.4, autoScale - 0.2)
		lowStreak = 0
	elseif highStreak >= 4 and autoScale < 1 then
		newScale = math.min(1, autoScale + 0.2)
		highStreak = 0
	end
	local name = if SkyController then SkyController.quality() else "High"
	if name ~= qualityName or newScale ~= autoScale then
		qualityName = name
		autoScale = newScale
		quality = Config.Qualities[name] or Config.Qualities.High
		planDensity = quality.density * autoScale
		WindShake.RenderDistance = quality.nearRadius
		-- Conservar los árboles visibles. La nueva densidad se aplica al entrar en otras zonas.
	end
end

local function step(dt: number)
	updateQuality(dt)
	local pos, ahead = focusPoint()
	local budget = quality.budgetMs / 1000
	local t0 = os.clock()
	local size = Config.ChunkSize
	local r = quality.radius
	-- descargar lo lejano
	for _, c in chunks do
		local center = Vector3.new((c.cx + 0.5) * size, pos.Y, (c.cz + 0.5) * size)
		local d = math.min((center - pos).Magnitude, (center - ahead).Magnitude)
		if d > r + size then
			unload(c)
		elseif c.nearOn and d > quality.nearRadius + size then
			unloadNear(c)
		end
	end
	-- cargar lo cercano, del más cercano al más lejano, con un tiempo máximo por frame
	local todo: { { c: Chunk?, cx: number, cz: number, d: number } } = {}
	local ci, ck = math.floor(pos.X / size), math.floor(pos.Z / size)
	local ai, ak = math.floor(ahead.X / size), math.floor(ahead.Z / size)
	local span = math.ceil(r / size) + 1
	for i = math.min(ci, ai) - span, math.max(ci, ai) + span do
		for k = math.min(ck, ak) - span, math.max(ck, ak) + span do
			local center = Vector3.new((i + 0.5) * size, pos.Y, (k + 0.5) * size)
			local d = math.min((center - pos).Magnitude, (center - ahead).Magnitude)
			if d <= r then
				local c = chunks[key(i, k)]
				if not c or not c.plan or (not c.nearOn and d <= quality.nearRadius) then
					table.insert(todo, { c = c, cx = i, cz = k, d = d })
				end
			end
		end
	end
	table.sort(todo, function(a, b)
		return a.d < b.d
	end)
	local pending = 0
	local planned = 0
	for _, job in todo do
		-- como mucho un plan (256 rayos) por frame: al conducir rápido, varios seguidos daban tirones
		if os.clock() - t0 > budget or (planned >= 1 and not (job.c and job.c.plan)) then
			pending += 1
			continue
		end
		local c = job.c
		if not c then
			c = { cx = job.cx, cz = job.cz, far = {}, near = {}, nearOn = false, retryAt = 0 }
			chunks[key(job.cx, job.cz)] = c
		end
		local chunk = c :: Chunk
		if not chunk.plan then
			if os.clock() < chunk.retryAt then
				continue
			end
			planned += 1
			if not plan(chunk) then
				continue
			end
			buildFar(chunk)
		end
		if not chunk.nearOn and job.d <= quality.nearRadius then
			buildNear(chunk)
		end
	end
	stepTiles(dt, pos)
	local n = 0
	for _ in chunks do
		n += 1
	end
	root:SetAttribute("Chunks", n)
	root:SetAttribute("Plants", plantCount)
	root:SetAttribute("Pending", pending)
	root:SetAttribute("Quality", qualityName)
	root:SetAttribute("AutoScale", autoScale)
	local nt = 0
	for _ in tiles do
		nt += 1
	end
	root:SetAttribute("Tiles", nt)
	root:SetAttribute("BuildMs", math.floor((os.clock() - t0) * 10000) / 10)
end

function VegetationController.start(sky: any?)
	SkyController = sky
	task.spawn(function()
		templates = ReplicatedStorage:WaitForChild("Vegetation") :: Folder
		root = Instance.new("Folder")
		root.Name = "VegetationClient"
		root.Parent = workspace
		sampler = SamplerMod.new()
		local function ignore()
			local list: { Instance } = { root }
			for _, plr in Players:GetPlayers() do
				if plr.Character then
					table.insert(list, plr.Character)
				end
			end
			sampler.setIgnore(list)
		end
		ignore()
		Players.PlayerAdded:Connect(function(plr)
			plr.CharacterAdded:Connect(ignore)
		end)
		for _, plr in Players:GetPlayers() do
			plr.CharacterAdded:Connect(ignore)
		end
		qualityName = if SkyController then SkyController.quality() else "High"
		quality = Config.Qualities[qualityName] or Config.Qualities.High
		planDensity = quality.density
		WindShake.RenderDistance = quality.nearRadius
		WindShake:Init({ MatchWorkspaceWind = true })
		RunService.Heartbeat:Connect(step)
	end)
end

return VegetationController
