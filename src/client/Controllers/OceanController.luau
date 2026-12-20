--!strict
-- El mar nativo sigue visible entre las crestas y fuera de la zona próxima.
-- Sin colisión, consultas de rayos ni cambios en la ocupación de Terrain.
local Assets = game:GetService("AssetService")
local Run = game:GetService("RunService")
local touch = game:GetService("UserInputService").TouchEnabled
local Physics = game:GetService("ReplicatedStorage").Shared.Physics
local Beach = require(Physics.BeachLook)
local lighting = game:GetService("Lighting")
local Surface = require(Physics.SeaSurface)
local Ripples = require(Physics.Ripples)
local CoastFoam = require(script.Parent.CoastFoam)
local Controller = {}
local radius = if touch then 24 else 32
local count = 2 * radius + 1
local interval = if touch then 1 / 24 else 1 / 40
local step = 4

function Controller.build(mesh: EditableMesh)
	local points = {}
	local ids = {}
	local colors = {}
	local uvs = {}
	local deep = Beach.color
	local foam = Color3.fromRGB(236, 252, 248)
	for i = 1, count do
		for j = 1, count do
			local u, v = i - radius - 1, j - radius - 1
			-- Volumen inicial simétrico para centrar el MeshPart y su caja de visibilidad.
			local id = mesh:AddVertex(Vector3.new(u * step, if (i + j) % 2 == 0 then 4 else -4, v * step))
			local color = mesh:AddColor(deep, 0)
			local uv = mesh:AddUV(Vector2.zero)
			local fade = math.clamp((radius - math.sqrt(u * u + v * v)) / 6, 0, 1)
			table.insert(
				points,
				{ id = id, color = color, uv = uv, i = i, j = j, x = u * step, z = v * step, fade = fade }
			)
			table.insert(ids, id)
			table.insert(colors, color)
			table.insert(uvs, uv)
		end
	end
	local function face(a: number, b: number, c: number)
		local f = mesh:AddTriangle(ids[a], ids[b], ids[c])
		mesh:SetFaceColors(f, { colors[a], colors[b], colors[c] })
		mesh:SetFaceUVs(f, { uvs[a], uvs[b], uvs[c] })
	end
	for i = 1, count - 1 do
		for j = 1, count - 1 do
			local a = (i - 1) * count + j
			face(a, a + 1, a + count)
			face(a + count, a + 1, a + count + 1)
		end
	end
	-- Content.fromObject es parte de Roblox, aún ausente en Selene 0.27.1.
	-- selene: allow(undefined_variable)
	local part = Assets:CreateMeshPartAsync(Content.fromObject(mesh))
	part.Name = "ElGuestOcean"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.new(1, 1, 1)
	part.Reflectance = 0.06
	part.Transparency = 0.2
	local ripple = Controller.ripples(part, nil, not touch)
	local uvX, uvZ = math.huge, math.huge
	local function draw(cx: number, cz: number, mask: { { number } }, far: { { number } }, now: number)
		-- UV en coordenadas del mundo: las ondas finas no se deslizan al mover la malla.
		if cx ~= uvX or cz ~= uvZ then
			uvX, uvZ = cx, cz
			local tile = Ripples.TILE
			for _, p in points do
				local wx, wz = cx + p.x, cz + p.z
				local warp = math.noise(wx / 31, wz / 31, 7.4) * 0.21
				mesh:SetUV(
					p.uv,
					Vector2.new(wx / tile + wz * 0.006 + warp, wz / tile - wx * 0.004 - warp * 0.68)
				)
			end
		end
		ripple(now)
		local camera = workspace.CurrentCamera
		local eye = if camera then camera.CFrame.Position - Vector3.new(cx, 0, cz) else Vector3.new(0, 6, 0)
		local sun = lighting:GetSunDirection()
		for _, p in points do
			local strength = mask[p.i][p.j]
			if strength <= 0 or p.fade == 0 then
				mesh:SetPosition(p.id, Vector3.new(p.x, -0.35, p.z))
				mesh:SetColorAlpha(p.color, 0)
				continue
			end
			local dx, y, dz = Surface.displace(cx + p.x, cz + p.z, now, strength)
			mesh:SetPosition(p.id, Vector3.new(p.x + dx, y, p.z + dz))
			local wx, wz = cx + p.x, cz + p.z
			-- Igual que el banco de arena de Water Lab: aclara en 140 studs hasta la orilla.
			local shore = far[p.i][p.j]
			local shoal = math.clamp(1 - shore / 140, 0, 1)
			local view = eye - Vector3.new(p.x, y, p.z)
			local color, opacity = Beach.shade(deep, sun, view, wx, wz, y, now, shoal, 1)
			local patch = math.noise(wx / 8, wz / 8, now % 1024 * 0.24)
			local white = math.clamp((y - 0.72) * 0.8, 0, 0.58) * math.clamp(0.36 + patch * 1.6, 0, 1) * 0.54
			if shore < 80 then
				-- Rompientes paralelas a la costa que avanzan hacia la arena, como Breakers.front.
				local bank = math.noise(wx / 46, wz / 46, 7.3) + 0.42 * math.noise(wx / 13, wz / 13, 5.1)
				local phase = now * 1.23 + shore * 0.11 + bank * 2.1
				local line = (0.5 + 0.5 * math.sin(phase)) ^ 6
				local reach = math.clamp(1 - shore / 80, 0, 1) ^ 1.5
				local wash = math.clamp(1 - shore / 10, 0, 1) * (0.45 + 0.35 * math.sin(phase * 0.5))
				local froth = math.clamp(0.62 + patch * 0.92, 0, 1)
				white = math.max(white, math.clamp((line * reach * 1.4 + wash) * froth, 0, 0.92))
			end
			-- Junto a la arena la malla se funde con el agua nativa, salvo la espuma.
			local edge = math.clamp((shore - 4) / 12, 0, 1)
			mesh:SetColor(p.color, color:Lerp(foam, white))
			mesh:SetColorAlpha(p.color, p.fade * math.max(opacity * edge, white))
		end
		part.CFrame = CFrame.new(cx, 0, cz)
		if part.Parent ~= workspace then
			part.Parent = workspace
		end
	end
	return part, draw
end

-- Ondas finas: normal map animado y superficie brillante (capa 2 de la receta
-- de Sea of Thieves y Uncharted). Los colores por vértice se ignoran con
-- SurfaceAppearance salvo en AlphaMode Overlay con ColorMap transparente, así
-- que el color sigue saliendo de la malla. Si Roblox no deja crear imágenes,
-- queda el plástico de antes.
function Controller.ripples(part: MeshPart, active: (() -> boolean)?, smooth: boolean?): (number) -> ()
	local frames: { buffer } = {}
	local image: EditableImage? = nil
	local shown = -1
	local halves: { buffer } = {}
	local size = Vector2.new(Ripples.SIZE, Ripples.SIZE)
	local function solid(r: number, g: number, b: number, a: number): EditableImage?
		local img = Assets:CreateEditableImage({ Size = size })
		if img then
			img:DrawRectangle(
				Vector2.zero,
				size,
				Color3.fromRGB(r, g, b),
				1 - a / 255,
				Enum.ImageCombineType.Overwrite
			)
		end
		return img
	end
	task.spawn(function()
		local ok, err = pcall(function()
			local tables = Ripples.tables()
			for i = 0, Ripples.FRAMES - 1 do
				-- Unos 8 ms por fotograma en PC: repartir para no dar tirones.
				if active and not active() then
					return
				end
				frames[i + 1] = Ripples.frame(tables, i, function()
					Run.Heartbeat:Wait()
				end)
				Run.Heartbeat:Wait()
			end
			local normal = Assets:CreateEditableImage({ Size = size })
			local color = solid(255, 255, 255, 0)
			-- Rugosidad baja: brillo del sol y reflejo del cielo. Sin metal.
			local rough = solid(22, 22, 22, 255)
			local metal = solid(0, 0, 0, 255)
			if not (normal and color and rough and metal) then
				error("Sin memoria para las imágenes")
			end
			normal:WritePixelsBuffer(Vector2.zero, size, frames[1])
			-- Content.fromObject es parte de Roblox, aún ausente en Selene 0.27.1.
			-- selene: allow(undefined_variable)
			local appearance = Assets:CreateSurfaceAppearanceAsync({
				ColorMap = Content.fromObject(color),
				NormalMap = Content.fromObject(normal),
				RoughnessMap = Content.fromObject(rough),
				MetalnessMap = Content.fromObject(metal),
			})
			appearance.AlphaMode = Enum.AlphaMode.Overlay
			appearance.Parent = part
			image = normal
			-- El laboratorio puede completar los medios pasos sin retrasar el primer bucle.
			if smooth then
				for i = 0, Ripples.FRAMES - 1 do
					if active and not active() then
						return
					end
					halves[i + 1] = Ripples.frame(tables, i + 0.5, function()
						Run.Heartbeat:Wait()
					end)
				end
			end
		end)
		if not ok then
			warn("[El Guest] Sin ondas finas, queda el plástico: " .. tostring(err))
		end
	end)
	return function(now: number)
		local img = image
		if not img then
			return
		end
		local index = Ripples.index(now)
		local half = halves[index + 1]
			and ((now % Ripples.PERIOD) * Ripples.FRAMES / Ripples.PERIOD) % 1 >= 0.5
		local key = if half then index + 0.5 else index
		if key ~= shown then
			shown = key
			img:WritePixelsBuffer(Vector2.zero, size, if half then halves[index + 1] else frames[index + 1])
		end
	end
end

-- Buscar la primera franja de agua que mira el jugador. Mantener el muestreo
-- en coordenadas del mundo evita que el oleaje gire con la cámara.
local waterParams = RaycastParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Include
waterParams.FilterDescendantsInstances = { workspace.Terrain }
waterParams.IgnoreWater = false

function Controller.focus(pos: Vector3, look: Vector3): Vector3
	local forward = Vector3.new(look.X, 0, look.Z)
	local origin = Vector3.new(pos.X, 8, pos.Z)
	for d = 0, 480, 32 do
		local point = origin + forward * d
		local hit = workspace:Raycast(point, Vector3.new(0, -16, 0), waterParams)
		if hit and hit.Material == Enum.Material.Water then
			return point + forward * 48
		end
		if forward.Magnitude < 0.15 then
			break
		end
	end
	return pos
end

local function report(message: string)
	local player = game:GetService("Players").LocalPlayer
	if player and player:GetAttribute("SkyDev") then
		pcall(function()
			game:GetService("StarterGui"):SetCore("SendNotification", {
				Title = "El Guest · Mar",
				Text = message,
				Duration = 5,
			})
		end)
	end
end

local function run()
	local mesh: EditableMesh? = nil
	local part: MeshPart? = nil
	local draw: ((number, number, { { number } }, { { number } }, number) -> ())? = nil
	local cx, cz = math.huge, math.huge
	local nextRead = 0
	local mask: { { number } }? = nil
	local far: { { number } }? = nil
	local land: { { number } }? = nil
	local foam: any = nil
	local foamFailed = false
	local visible = false
	local announced = false
	local nextFocus = 0
	local focus = Vector3.zero
	local function update()
		local camera = workspace.CurrentCamera
		if not camera or not workspace:GetAttribute("MapBuilt") then
			if part then
				part.Parent = nil
			end
			if foam then
				foam.hide()
			end
			visible = false
			return
		end
		local pos = camera.CFrame.Position
		if pos.Y < 0 or pos.Y > 250 then
			visible = false
			nextRead = 0
			if part then
				part.Parent = nil
			end
			if foam then
				foam.hide()
			end
			return
		end
		-- Mover por celdas enteras conserva la fase y los vértices que se solapan.
		local now = workspace:GetServerTimeNow()
		if now >= nextFocus then
			focus = Controller.focus(pos, camera.CFrame.LookVector)
			nextFocus = now + 0.15
		end
		local x, z = math.floor(focus.X / step) * step + 2, math.floor(focus.Z / step) * step + 2
		if math.abs(x - cx) >= 16 or math.abs(z - cz) >= 16 or now >= nextRead then
			cx, cz = x, z
			nextRead = now + 1
			-- 35 celdas de margen: distancia a la orilla hasta 140 studs.
			local field, distance, inland = Surface.read(cx - radius * step, cz - radius * step, count, 35)
			mask, far, land = field, distance, inland
			visible = false
			for _, row in field do
				for _, v in row do
					if v > 0 then
						visible = true
						break
					end
				end
				if visible then
					break
				end
			end
		end
		if not visible then
			if part then
				part.Parent = nil
			end
			if foam then
				foam.hide()
			end
			return
		end
		if not draw then
			local editable = Assets:CreateEditableMesh()
			if not editable then
				error("Sin memoria para la malla del mar")
			end
			mesh = editable
			part, draw = Controller.build(editable)
			return
		end
		if mask and far then
			draw(cx, cz, mask, far, now)
			-- Espuma de orilla de Water Lab. Si falla, el mar sigue sin ella.
			if not foam and not foamFailed then
				local ok, result = pcall(CoastFoam.new, if touch then 28 else 40)
				if ok then
					foam = result
				else
					foamFailed = true
					warn("[Costa] Sin espuma de orilla: " .. tostring(result))
				end
			elseif foam and land then
				foam.draw(cx, cz, far, land, radius, now)
			end
			if not announced then
				announced = true
				report("Malla de oleaje activa")
			end
		end
	end
	-- Un solo hilo, incluso mientras CreateMeshPartAsync cede el control.
	local ok, err = pcall(function()
		while true do
			update()
			local elapsed = 0
			repeat
				elapsed += Run.Heartbeat:Wait()
			until elapsed >= (if visible then interval else 0.25)
		end
	end)
	if not ok then
		if part then
			part:Destroy()
		end
		if mesh then
			mesh:Destroy()
		end
		if foam then
			foam.destroy()
		end
		report("Solo agua nativa. Falló la malla.")
		warn("[El Guest] Se conserva el agua nativa: " .. tostring(err))
	end
end

function Controller.start()
	task.spawn(run)
end
return Controller
