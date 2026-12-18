--!strict
-- El mar nativo sigue visible entre las crestas y fuera de la zona próxima.
-- Sin colisión, consultas de rayos ni cambios en la ocupación de Terrain.
local Assets = game:GetService("AssetService")
local Run = game:GetService("RunService")
local touch = game:GetService("UserInputService").TouchEnabled
local Physics = game:GetService("ReplicatedStorage").Shared.Physics
local Ocean = require(Physics.Ocean)
local Surface = require(Physics.SeaSurface)
local Controller = {}
local radius = if touch then 20 else 30
local count = 2 * radius + 1
local interval = if touch then 1 / 24 else 1 / 40
local step = 4

local function build(mesh: EditableMesh)
	local points = {}
	local ids = {}
	local colors = {}
	local deep = Color3.fromRGB(23, 93, 117)
	local crest = Color3.fromRGB(75, 161, 166)
	local foam = Color3.fromRGB(208, 235, 232)
	for i = 1, count do
		for j = 1, count do
			local u, v = i - radius - 1, j - radius - 1
			-- Volumen inicial simétrico para centrar el MeshPart y su caja de visibilidad.
			local id = mesh:AddVertex(Vector3.new(u * step, if (i + j) % 2 == 0 then 4 else -4, v * step))
			local color = mesh:AddColor(deep, 0)
			local fade = math.clamp((radius - math.sqrt(u * u + v * v)) / 6, 0, 1)
			table.insert(
				points,
				{ id = id, color = color, i = i, j = j, x = u * step, z = v * step, fade = fade }
			)
			table.insert(ids, id)
			table.insert(colors, color)
		end
	end
	local function face(a: number, b: number, c: number)
		local f = mesh:AddTriangle(ids[a], ids[b], ids[c])
		mesh:SetFaceColors(f, { colors[a], colors[b], colors[c] })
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
	part.Reflectance = 0.08
	part.Transparency = 0.22
	local function draw(cx: number, cz: number, mask: { { number } }, now: number)
		for _, p in points do
			local strength = mask[p.i][p.j]
			if strength <= 0 or p.fade == 0 then
				mesh:SetPosition(p.id, Vector3.new(p.x, -0.35, p.z))
				mesh:SetColorAlpha(p.color, 0)
				continue
			end
			local dx, y, dz = Ocean.displace(cx + p.x, cz + p.z, now, strength)
			mesh:SetPosition(p.id, Vector3.new(p.x + dx, y, p.z + dz))
			local light = math.clamp(y * 0.85, 0, 1)
			local white = math.clamp((y - 1.12) * 1.9, 0, 1)
			mesh:SetColor(p.color, deep:Lerp(crest, light):Lerp(foam, white))
			mesh:SetColorAlpha(p.color, p.fade * math.clamp(y * 2, 0, 1))
		end
		part.CFrame = CFrame.new(cx, 0, cz)
		if part.Parent ~= workspace then
			part.Parent = workspace
		end
	end
	return part, draw
end

local function run()
	local mesh: EditableMesh? = nil
	local part: MeshPart? = nil
	local draw: ((number, number, { { number } }, number) -> ())? = nil
	local cx, cz = math.huge, math.huge
	local nextRead = 0
	local mask: { { number } }? = nil
	local visible = false
	local function update()
		local camera = workspace.CurrentCamera
		if not camera or not workspace:GetAttribute("MapBuilt") then
			if part then
				part.Parent = nil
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
			return
		end
		-- Mover por celdas enteras conserva la fase y los vértices que se solapan.
		local x, z = math.floor(pos.X / step) * step + 2, math.floor(pos.Z / step) * step + 2
		local now = workspace:GetServerTimeNow()
		if math.abs(x - cx) >= 16 or math.abs(z - cz) >= 16 or now >= nextRead then
			cx, cz = x, z
			nextRead = now + 1
			local field = Surface.read(cx - radius * step, cz - radius * step, count)
			mask = field
			visible = false
			for _, row in field do
				if table.find(row, 1) then
					visible = true
					break
				end
			end
		end
		if not visible then
			if part then
				part.Parent = nil
			end
			return
		end
		if not draw then
			local editable = Assets:CreateEditableMesh()
			if not editable then
				error("Sin memoria para la malla del mar")
			end
			mesh = editable
			part, draw = build(editable)
			return
		end
		if mask then
			draw(cx, cz, mask, now)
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
		warn("[El Guest] Se conserva el agua nativa: " .. tostring(err))
	end
end

function Controller.start()
	task.spawn(run)
end
return Controller
