--!strict
-- Espuma de orilla de Water Lab llevada a la costa de vóxeles de la ciudad.
-- Water Lab dibuja una franja sobre una costa recta (Breakers.front, WaterFoam).
-- Aquí la franja sigue la distancia con signo a la orilla: positiva mar adentro,
-- negativa sobre la arena. El frente sube por la arena y vuelve, con la misma
-- textura de espuma (SeaFoam) y el mismo perfil de opacidad que el laboratorio.
local Assets = game:GetService("AssetService")
local Run = game:GetService("RunService")
local Physics = game:GetService("ReplicatedStorage").Shared.Physics
local Texture = require(Physics.SeaFoam)
local Surface = require(Physics.SeaSurface)
local Foam = {}

local STEP = 2 -- studs entre vértices de la franja
local OCEAN = 4 -- celdas de la consulta de costa (SeaSurface)

-- Ruido sobre una trayectoria cerrada, como Breakers: el reloj Unix pierde precisión en math.noise.
local function drift(x: number, z: number, t: number, scale: number, rate: number): number
	local a = t * rate
	return math.noise(x / scale + 2.7 * math.cos(a), z / scale, 2.7 * math.sin(a))
end

-- Hasta dónde sube el agua por la arena (studs) y la franja de espuma tras el frente.
-- Mismos números que Breakers.front/froth con la altura del preset Playa (3).
function Foam.front(x: number, z: number, t: number): (number, number, number)
	local bank = math.noise(x / 46, z / 46, 7.3) + 0.42 * math.noise(x / 13, z / 13, 5.1)
	local group = drift(x, z, t, 48, 0.055)
	local split = drift(x, z, t, 14, 0.14)
	local phase = t * 1.23 + (x + z) * 0.027 + bank * 2.1 + group * 1.9 + split * 0.7
	local incoming = (0.5 + 0.5 * math.sin(phase)) ^ 1.6
	local cross = (0.5 + 0.5 * math.sin(t * 0.847 - (x - z) * 0.061 + split * 2.8)) ^ 2
	local run = math.clamp(0.84 + group * 0.54 + bank * 0.16, 0.48, 1.16)
	local reach = 0.5 + 8.85 * run * (incoming * 0.82 + cross * 0.28)
	local eddy = drift(x, z, t, 10, 0.19)
	local spread = math.clamp(5 + group * 5 + eddy * 3, 1.4, 10)
	local strength = math.clamp(0.62 + eddy * 0.92 + group * 0.6, 0, 1)
	return -reach, spread, strength
end

-- Perfil de WaterFoam: casi nada en el borde, máximo a un cuarto, se apaga mar adentro.
function Foam.profile(u: number): number
	if u < 0 or u > 1 then
		return 0
	elseif u < 0.25 then
		return 0.08 + (1 - 0.08) * u / 0.25
	elseif u < 0.5 then
		return 1 - 0.35 * (u - 0.25) / 0.25
	elseif u < 0.75 then
		return 0.65 - 0.4 * (u - 0.5) / 0.25
	end
	return 0.25 * (1 - u) / 0.25
end

-- Rompientes: líneas blancas paralelas a la orilla que avanzan hacia la arena, como en la
-- referencia de GTA 6. Cada línea nace a ~34 studs, rompe entre 26 y 8 y se funde con la
-- espuma de la orilla. Se cortan a trozos a lo largo de la costa para que no sean reglas.
local SET = 18 -- studs entre líneas
local SPEED = 5.5 -- studs por segundo hacia la orilla
function Foam.breakers(x: number, z: number, signed: number, t: number): number
	if signed < 3 or signed > 38 then
		return 0
	end
	local travel = (signed + t * SPEED) / SET
	local line = math.floor(travel)
	local u = travel - line
	-- Frente nítido del lado de la orilla y estela de espuma detrás.
	-- (más ancho que la rejilla de 2 studs, si no la línea se pierde entre vértices)
	local crest = if u < 0.2 then u / 0.2 else math.exp(-(u - 0.2) * 3.2)
	local zone = math.clamp((38 - signed) / 12, 0, 1) * math.clamp((signed - 3) / 5, 0, 1)
	local patch = math.noise(x / 22, z / 22, (line % 97) * 0.61) + 0.45 * math.noise(x / 7, z / 7, line % 53)
	local broken = math.clamp(0.55 + patch * 1.5, 0, 1)
	return math.min(1, crest * zone * broken * 1.5)
end

-- Bilineal sobre la rejilla de 4 studs (índices 1..n, reales).
local function bilinear(grid: { { number } }, a: number, b: number): number
	local n = #grid
	a, b = math.clamp(a, 1, n), math.clamp(b, 1, n)
	local a0, b0 = math.floor(a), math.floor(b)
	local a1, b1 = math.min(a0 + 1, n), math.min(b0 + 1, n)
	local fa, fb = a - a0, b - b0
	local top = grid[a0][b0] * (1 - fb) + grid[a0][b1] * fb
	local bottom = grid[a1][b0] * (1 - fb) + grid[a1][b1] * fb
	return top * (1 - fa) + bottom * fa
end
Foam.bilinear = bilinear

local sandParams = RaycastParams.new()
sandParams.FilterType = Enum.RaycastFilterType.Include
sandParams.FilterDescendantsInstances = { workspace.Terrain }
sandParams.IgnoreWater = true

-- Altura de la arena por rayo, guardada en caché (la arena no cambia).
local sandCache: { [number]: number } = {}
local cached = 0
function Foam.sand(x: number, z: number): number
	local key = x * 65536 + z
	local h = sandCache[key]
	if h then
		return h
	end
	local hit = workspace:Raycast(Vector3.new(x, 40, z), Vector3.new(0, -80, 0), sandParams)
	h = if hit then hit.Position.Y else -40
	if cached > 40000 then
		table.clear(sandCache)
		cached = 0
	end
	sandCache[key] = h
	cached += 1
	return h
end

-- Distancia a la orilla medida por la altura de la arena, como en Water Lab, donde la playa
-- sube un 10 % (Breakers.sand): -altura / 0,1. Las celdas de agua de Terrain terminan donde
-- la arena está a ~2 studs bajo el mar, unos 9 studs antes de la línea real de la arena;
-- con la altura, la franja cae justo donde la arena corta el agua.
-- `cell` es la distancia con signo por celdas (SeaSurface): solo se corrige cerca de la costa.
local SLOPE = 0.1
function Foam.shore(cell: number, x: number, z: number): number
	if cell < -30 or cell > 40 then
		return cell
	end
	local byHeight = -Foam.sand(x, z) / SLOPE
	if cell > 0 then
		return math.max(byHeight, cell)
	end
	return byHeight
end

function Foam.new(radius: number)
	local count = 2 * radius + 1
	local mesh = assert(Assets:CreateEditableMesh(), "Sin memoria para la espuma de orilla")
	local points = {}
	local ids, colors, uvs = {}, {}, {}
	for i = 1, count do
		for j = 1, count do
			local x, z = (i - radius - 1) * STEP, (j - radius - 1) * STEP
			local id = mesh:AddVertex(Vector3.new(x, if (i + j) % 2 == 0 then 6 else -6, z))
			local color = mesh:AddColor(Color3.fromRGB(222, 241, 232), 0)
			local uv = mesh:AddUV(Vector2.zero)
			local fade =
				math.clamp((radius - math.sqrt((i - radius - 1) ^ 2 + (j - radius - 1) ^ 2)) / 4, 0, 1)
			table.insert(
				points,
				{ id = id, color = color, uv = uv, x = x, z = z, fade = fade, signed = 0, ground = 0 }
			)
			table.insert(ids, id)
			table.insert(colors, color)
			table.insert(uvs, uv)
		end
	end
	for i = 1, count - 1 do
		for j = 1, count - 1 do
			local a = (i - 1) * count + j
			for _, tri in { { a, a + 1, a + count }, { a + count, a + 1, a + count + 1 } } do
				local f = mesh:AddTriangle(ids[tri[1]], ids[tri[2]], ids[tri[3]])
				mesh:SetFaceColors(f, { colors[tri[1]], colors[tri[2]], colors[tri[3]] })
				mesh:SetFaceUVs(f, { uvs[tri[1]], uvs[tri[2]], uvs[tri[3]] })
			end
		end
	end
	-- Content.fromObject es parte de Roblox, aún ausente en Selene 0.27.1.
	-- selene: allow(undefined_variable)
	local part = Assets:CreateMeshPartAsync(Content.fromObject(mesh))
	part.Name = "CoastFoam"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	pcall(function()
		part.DoubleSided = true
	end)
	part.Color = Color3.new(1, 1, 1)
	part.Transparency = 0.08
	-- Agua blanca del tutorial de Roblox mientras se hornea la textura propia (igual que WaterFoam).
	part.TextureID = "rbxassetid://16808075391"
	task.spawn(function()
		local ok, err = pcall(function()
			local pixels = Texture.bake(function()
				Run.Heartbeat:Wait()
			end)
			local size = Vector2.one * Texture.size
			local image = Assets:CreateEditableImage({ Size = size })
			if image then
				image:WritePixelsBuffer(Vector2.zero, size, pixels)
				-- selene: allow(undefined_variable)
				part.TextureContent = Content.fromObject(image)
			end
		end)
		if not ok then
			warn("[Costa] Espuma con la textura de reserva: " .. tostring(err))
		end
	end)

	-- Centrada en el jugador, como la franja de Water Lab. Lee su propia costa una vez por segundo.
	local cells = math.ceil(radius * STEP / OCEAN) + 1
	local oceanCount = 2 * cells + 1
	local band: { any } = {}
	local lastX, lastZ, nextRead = math.huge, math.huge, 0
	local function locate(
		cx: number,
		cz: number,
		field: { { number } },
		far: { { number } },
		land: { { number } },
		oceanRadius: number
	)
		for _, p in band do
			mesh:SetColorAlpha(p.color, 0)
		end
		table.clear(band)
		for _, p in points do
			local a, b = p.x / OCEAN + oceanRadius + 1, p.z / OCEAN + oceanRadius + 1
			-- La orilla queda entre la última celda de agua y la primera de arena.
			local wx, wz = cx + p.x, cz + p.z
			local cell = bilinear(far, a, b) - bilinear(land, a, b)
			local signed = if cell < 30 and cell > -30 then Foam.shore(cell, wx, wz) else cell
			-- Las rompientes van por distancia horizontal: la arena bajo el agua cae tan rápido
			-- que, medida por altura, la zona de olas quedaría en 2 studs. Las celdas de agua
			-- empiezan ~8 studs mar adentro de la línea de la arena.
			local surf = if signed > 0 then cell + 8 else signed
			if (signed < 40 or surf < 40) and signed > -18 and p.fade > 0 then
				p.signed = signed
				p.surf = surf
				p.strength = math.max(0, bilinear(field, a, b))
				-- Los vértices ocultos de la franja siguen la arena para que los triángulos no se doblen.
				p.ground = math.max(0, Foam.sand(wx, wz))
				mesh:SetPosition(p.id, Vector3.new(p.x, p.ground + 0.08, p.z))
				table.insert(band, p)
			else
				mesh:SetPosition(p.id, Vector3.new(p.x, 0.08, p.z))
			end
		end
	end
	local function draw(x: number, z: number, now: number)
		local cx, cz = math.floor(x / OCEAN) * OCEAN + 2, math.floor(z / OCEAN) * OCEAN + 2
		if math.abs(cx - lastX) >= 8 or math.abs(cz - lastZ) >= 8 or now >= nextRead then
			lastX, lastZ, nextRead = cx, cz, now + 1
			local field, far, land = Surface.read(cx - cells * OCEAN, cz - cells * OCEAN, oceanCount, 5)
			locate(cx, cz, field, far, land, cells)
		end
		cx, cz = lastX, lastZ
		local any = false
		for _, p in band do
			local wx, wz = cx + p.x, cz + p.z
			local edge, spread, strength = Foam.front(wx, wz, now)
			local shore = Foam.profile((p.signed - edge) / spread) * math.min(1, strength * 1.25)
			local alpha = math.max(shore, Foam.breakers(wx, wz, p.surf, now)) * p.fade
			mesh:SetUV(p.uv, Vector2.new(Texture.uv(wx, wz, now)))
			if alpha <= 0.01 then
				mesh:SetColorAlpha(p.color, 0)
				continue
			end
			any = true
			-- Película de agua sobre la arena, como Breakers.runup.
			local film = 0.08 + math.min(0.42, (p.signed - edge) * 0.065)
			local y, dx, dz = p.ground + film, 0, 0
			if p.signed > 0 and p.strength > 0 then
				-- Sobre el agua: la misma superficie que dibuja OceanController.
				local sx, sy, sz = Surface.displace(wx, wz, now, p.strength)
				local mix = math.clamp((45 - p.signed) / 39, 0, 1)
				y = math.max(y, sy * (1 - mix) + film * mix)
				dx, dz = sx * (1 - mix), sz * (1 - mix)
			end
			mesh:SetPosition(p.id, Vector3.new(p.x + dx, y + 0.12, p.z + dz))
			mesh:SetColorAlpha(p.color, math.clamp(alpha, 0, 1))
		end
		if any then
			part.CFrame = CFrame.new(cx, 0, cz)
			if part.Parent ~= workspace then
				part.Parent = workspace
			end
		elseif part.Parent then
			part.Parent = nil
		end
	end
	local function hide()
		part.Parent = nil
	end
	local function destroy()
		part:Destroy()
		mesh:Destroy()
	end
	-- `mesh` y `part` se exponen para las fotos de la nube (tools/eyes/agua).
	return { draw = draw, hide = hide, destroy = destroy, mesh = mesh, part = part }
end

return Foam
