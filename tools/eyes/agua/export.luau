-- Fotos del agua en la nube: exporta la playa de la ciudad y la de Water Lab tal como
-- las calculan los módulos del juego (mallas, colores, transparencias, UV y texturas).
-- Lo ejecuta tools/eyes/agua/capture.py en una versión GUARDADA. Solo dibuja; no guarda nada.
local cfg = __CONFIG__
local storage = game:GetService("ReplicatedStorage")
local services = game.ServerScriptService.Server.Services
local controllers = game.StarterPlayer.StarterPlayerScripts.Client.Controllers
local http = game:GetService("HttpService")
local codec = game:GetService("EncodingService")
local lighting = game:GetService("Lighting")
local Physics = storage.Shared.Physics
local Surface = require(Physics.SeaSurface)
local W = require(Physics.WaterLab)
local Beach = require(Physics.BeachLook)
local Breakers = require(Physics.Breakers)
local Ripples = require(Physics.Ripples)
local Foam = require(Physics.SeaFoam)
local gridAxis = require(Physics.WaterGrid)

local function emit(key, value)
	local raw = buffer.fromstring(http:JSONEncode(value))
	local packed = codec:CompressBuffer(raw, Enum.CompressionAlgorithm.Zstd, 6)
	local data = buffer.tostring(codec:Base64Encode(packed))
	-- Roblox guarda solo los últimos ~500 mensajes de una ejecución: capture.py pide la
	-- ciudad y el resto en dos ejecuciones (cfg.part) y aquí se pausa cada 15 líneas.
	if cfg.part and cfg.part ~= (if key == "city" then "city" else "rest") then
		return
	end
	local size = 900
	local count = math.ceil(#data / size)
	for k = 0, count - 1 do
		if k % 15 == 14 then
			task.wait()
		end
		print(string.format("EYE:%s:%d:%d:%s", key, k, count, data:sub(k * size + 1, (k + 1) * size)))
	end
end
local function r2(x)
	return math.round(x * 100) / 100
end

-- Triángulos visibles de una EditableMesh en coordenadas del mundo.
local function triangles(mesh: EditableMesh, cf: CFrame)
	local pos, rgba, uv = {}, {}, {}
	for _, f in mesh:GetFaces() do
		local vs = mesh:GetFaceVertices(f)
		local cs = mesh:GetFaceColors(f)
		local us = mesh:GetFaceUVs(f)
		local alpha = 0
		for k = 1, 3 do
			alpha = math.max(alpha, mesh:GetColorAlpha(cs[k]))
		end
		if alpha < 0.01 then
			continue
		end
		for k = 1, 3 do
			local p = cf:PointToWorldSpace(mesh:GetPosition(vs[k]))
			local c = mesh:GetColor(cs[k])
			local u = mesh:GetUV(us[k])
			table.insert(pos, r2(p.X))
			table.insert(pos, r2(p.Y))
			table.insert(pos, r2(p.Z))
			table.insert(rgba, math.round(c.R * 255))
			table.insert(rgba, math.round(c.G * 255))
			table.insert(rgba, math.round(c.B * 255))
			table.insert(rgba, math.round(mesh:GetColorAlpha(cs[k]) * 255))
			table.insert(uv, math.round(u.X * 1000) / 1000)
			table.insert(uv, math.round(u.Y * 1000) / 1000)
		end
	end
	return { pos = pos, rgba = rgba, uv = uv }
end

local function pixels(buf: buffer)
	return buffer.tostring(codec:Base64Encode(buf))
end

local lightingInfo = function()
	local atmo = lighting:FindFirstChildOfClass("Atmosphere")
	local sun = lighting:GetSunDirection()
	return {
		sun = { sun.X, sun.Y, sun.Z },
		ambient = lighting.OutdoorAmbient:ToHex(),
		brightness = lighting.Brightness,
		clock = lighting.ClockTime,
		haze = if atmo then atmo.Haze else 0,
		density = if atmo then atmo.Density else 0.3,
		atmoColor = if atmo then atmo.Color:ToHex() else "c8d6e0",
		decay = if atmo then atmo.Decay:ToHex() else "6c7e8c",
	}
end

-- Arena y agua nativa en una rejilla de 2 studs (rayos contra Terrain).
local function ground(cx, cz, half)
	local sandRay = RaycastParams.new()
	sandRay.FilterType = Enum.RaycastFilterType.Include
	sandRay.FilterDescendantsInstances = { workspace.Terrain }
	sandRay.IgnoreWater = true
	local waterRay = RaycastParams.new()
	waterRay.FilterType = Enum.RaycastFilterType.Include
	waterRay.FilterDescendantsInstances = { workspace.Terrain }
	waterRay.IgnoreWater = false
	local heights, wet, mats, colors = {}, {}, {}, {}
	local n = half
	for j = -n, n do
		local hrow, wrow, mrow = {}, {}, {}
		for i = -n, n do
			local x, z = cx + i * 2, cz + j * 2
			local h = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), sandRay)
			local w = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), waterRay)
			table.insert(hrow, if h then r2(h.Position.Y) else -20)
			table.insert(wrow, if w and w.Material == Enum.Material.Water then r2(w.Position.Y) else false)
			local m = if h then h.Material.Name else "Sand"
			table.insert(mrow, m)
			if not colors[m] and h then
				colors[m] = workspace.Terrain:GetMaterialColor(h.Material):ToHex()
			end
		end
		table.insert(heights, hrow)
		table.insert(wet, wrow)
		table.insert(mats, mrow)
		if j % 20 == 0 then
			task.wait()
		end
	end
	return {
		cx = cx,
		cz = cz,
		step = 2,
		half = n,
		heights = heights,
		water = wet,
		mats = mats,
		colors = colors,
	}
end

-- ===== Ciudad =====
require(services.LibraryService).load()
require(services.MapService).build()
task.wait(1)
local t = cfg.t
-- Orilla: primera celda de agua junto a la arena en el perfil de playa de Westside (como analyze_models).
local half = 32
local sx, sz, nx, nz
for cross = 0, 1500, 48 do
	local cx = math.floor((-3800 + 2200 * 0.63 - cross * 0.7766) / 4) * 4 + 2
	local cz = math.floor((-2800 + 2200 * 0.7766 + cross * 0.63) / 4) * 4 + 2
	local field, far = Surface.read(cx - half * 4, cz - half * 4, 2 * half + 1, 35)
	if field[half + 1][half + 1] == 1 then
		for i = 1, 2 * half + 1 do
			for j = 1, 2 * half + 1 do
				if not sx and far[i][j] > 0 and far[i][j] <= 4 then
					sx, sz = cx + (i - half - 1) * 4, cz + (j - half - 1) * 4
					-- Normal hacia el mar: gradiente de la distancia a la orilla.
					local i2, j2 = math.clamp(i, 3, 2 * half - 1), math.clamp(j, 3, 2 * half - 1)
					nx = far[i2 + 2][j2] - far[i2 - 2][j2]
					nz = far[i2][j2 + 2] - far[i2][j2 - 2]
				end
			end
		end
		if sx then
			break
		end
	end
end
assert(sx, "Sin orilla")
local nlen = math.max(0.001, math.sqrt(nx * nx + nz * nz))
nx, nz = nx / nlen, nz / nlen
print("[Fotos] orilla de la ciudad", sx, sz, "mar hacia", nx, nz)

local Ocean = require(controllers.OceanController)
local Coast = require(controllers.CoastFoam)
local WaterFoamMod = require(controllers.WaterFoam)
-- El centro del mar como en el juego: primer agua frente a la cámara + 48 studs.
local eye = Vector3.new(sx - nx * 14, 7, sz - nz * 14)
local look = Vector3.new(nx, 0, nz)
local focus = Ocean.focus(eye, look)
local ocx, ocz = math.floor(focus.X / 4) * 4 + 2, math.floor(focus.Z / 4) * 4 + 2
local oceanMesh = assert(game:GetService("AssetService"):CreateEditableMesh())
local oceanPart, oceanDraw = Ocean.build(oceanMesh)
local radius = math.round((math.sqrt(#oceanMesh:GetVertices()) - 1) / 2)
local field, far, land = Surface.read(ocx - radius * 4, ocz - radius * 4, 2 * radius + 1, 35)
oceanDraw(ocx, ocz, field, far, land, t)
local coast = Coast.new(40)
coast.draw(sx, sz, t)
-- Un nadador entra al agua junto a la orilla: corona y gotas como en el lab.
local cityFoam = WaterFoamMod.new({
	level = 0,
	height = function(x, z, tt)
		return math.max(0, Surface.height(x, z, tt) or 0)
	end,
})
cityFoam.start(3)
local splashAt = Vector3.new(sx + nx * 10, 0, sz + nz * 10)
for _ = 1, 200 do
	if cityFoam.count() > 0 then
		break
	end
	task.wait(0.1)
end
cityFoam.draw(
	{ Position = splashAt },
	W.preset(2),
	t,
	{},
	{ { pos = splashAt, t = t - 0.25, power = 1.6, seed = 2, life = 1.7 } },
	true
)
local cm, cp = cityFoam.handles()
-- Diagnóstico: perfil de la orilla (mar adentro positivo) con lo que dibuja cada malla.
do
	local function nearest(mesh: EditableMesh, cf: CFrame, x: number, z: number)
		local best, by, ba = math.huge, nil, nil
		for _, v in mesh:GetVertices() do
			local p = cf:PointToWorldSpace(mesh:GetPosition(v))
			local dd = (p.X - x) ^ 2 + (p.Z - z) ^ 2
			if dd < best then
				local cs = mesh:GetVertexColors(v)
				best, by, ba = dd, p.Y, if cs[1] then mesh:GetColorAlpha(cs[1]) else -1
			end
		end
		return by, ba, math.sqrt(best)
	end
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = { workspace.Terrain }
	ray.IgnoreWater = true
	for d = -14, 18, 2 do
		local x, z = sx + nx * d, sz + nz * d
		local hit = workspace:Raycast(Vector3.new(x, 200, z), Vector3.new(0, -400, 0), ray)
		local edge, spread, strength = Coast.front(x, z, t)
		local oy, oa = nearest(oceanMesh, oceanPart.CFrame, x, z)
		local fy, fa, fd = nearest(coast.mesh, coast.part.CFrame, x, z)
		print(
			string.format(
				"[Perfil] d=%3d arena=%6.2f sup=%s frente=%5.1f anch=%4.1f fuerza=%.2f mar y=%.2f a=%.2f espuma y=%.2f a=%.2f (%.1f)",
				d,
				if hit then hit.Position.Y else -99,
				tostring(Surface.height(x, z, t)),
				edge,
				spread,
				strength,
				oy or -99,
				oa or -1,
				fy or -99,
				fa or -1,
				fd or -1
			)
		)
	end
end
local city = {
	shore = { sx, sz },
	normal = { nx, nz },
	ground = ground(sx + nx * 30, sz + nz * 30, 90),
	ocean = triangles(oceanMesh, oceanPart.CFrame),
	coast = triangles(coast.mesh, coast.part.CFrame),
	splash = if cm and cp then triangles(cm, cp.CFrame) else nil,
	native = {
		color = workspace.Terrain.WaterColor:ToHex(),
		transparency = workspace.Terrain.WaterTransparency,
	},
}
emit("city", city)
print("[Fotos] ciudad", #city.ocean.pos // 9, "triángulos de mar", #city.coast.pos // 9, "de espuma")

-- ===== Water Lab (preset Playa, calidad Alta), mismas cuentas que WaterLabController.draw =====
local config = W.preset(2)
local lab = {}
do
	local mesh = assert(game:GetService("AssetService"):CreateEditableMesh())
	local n = 24
	local rx, rz = 0, 200 - 14 -- jugador a 14 studs de la orilla (Z = 199,65), mirando al mar (-Z)
	local x, z = math.round(rx / 3) * 3, math.round(rz / 3) * 3
	local base = Beach.color
	local sun = lighting:GetSunDirection()
	local camera = Vector3.new(rx, W.level + 7, rz + 14)
	local eyeLab = camera - Vector3.new(x, W.level, z)
	local cols, rows = {}, {}
	for k = -n, n do
		local cpos, cfade, cdet = gridAxis(k, n, rx - x)
		local rpos, rfade, rdet = gridAxis(k, n, rz - z)
		cols[k] = { pos = cpos, fade = cfade, detail = cdet }
		rows[k] = { pos = rpos, fade = rfade, detail = rdet }
	end
	local ids = {}
	local column, front
	for i = -n, n do
		for j = -n, n do
			local col, row = cols[i], rows[j]
			local wx, wz = x + col.pos, z + row.pos
			if wz >= 155 and column ~= col.pos then
				column = col.pos
				front = Breakers.front(x + column, t * config.Speed / 3, config.Height)
			end
			local dx, h, dz = W.sample(config, wx, wz, t, front, 1)
			local v = mesh:AddVertex(Vector3.new(col.pos + dx, h, row.pos + dz))
			local patch = math.noise(wx / 8, wz / 8, t % 1024 * 0.24)
			local white = 0
			if h > config.Height * 0.24 then
				white = math.clamp((h / config.Height - 0.24) * 2.4, 0, 0.58)
					* math.clamp(0.36 + patch * 1.6, 0, 1)
			end
			local shoal = math.clamp((wz - 60) / 138, 0, 1)
			local color, opacity =
				Beach.shade(base, sun, eyeLab - Vector3.new(col.pos, h, row.pos), wx, wz, h, t, shoal, 1)
			white *= 0.54
			local c =
				mesh:AddColor(color:Lerp(Color3.fromRGB(216, 236, 235), white), col.fade * row.fade * opacity)
			local warp = math.noise(wx / 31, wz / 31, 7.4) * 0.21
			local u = mesh:AddUV(
				Vector2.new(
					wx / Ripples.TILE + wz * 0.006 + warp,
					wz / Ripples.TILE - wx * 0.004 - warp * 0.68
				)
			)
			ids[i * 1000 + j] = { v, c, u }
		end
	end
	for i = -n + 1, n do
		for j = -n + 1, n do
			local a, b, c, d =
				ids[(i - 1) * 1000 + j - 1], ids[(i - 1) * 1000 + j], ids[i * 1000 + j - 1], ids[i * 1000 + j]
			for _, tri in { { a, b, c }, { c, b, d } } do
				local f = mesh:AddTriangle(tri[1][1], tri[2][1], tri[3][1])
				mesh:SetFaceColors(f, { tri[1][2], tri[2][2], tri[3][2] })
				mesh:SetFaceUVs(f, { tri[1][3], tri[2][3], tri[3][3] })
			end
		end
	end
	local labCF = CFrame.new(x, W.level, z)
	local sheets = WaterFoamMod.new()
	sheets.start(3)
	for _ = 1, 200 do
		if sheets.count() > 0 then
			break
		end
		task.wait(0.1)
	end
	local labSplash = Vector3.new(rx, W.level, rz - 10)
	sheets.draw(
		{ Position = Vector3.new(rx, W.level, rz) },
		config,
		t,
		{},
		{ { pos = labSplash, t = t - 0.25, power = 1.6, seed = 2, life = 1.7 } },
		true
	)
	local lm, lp = sheets.handles()
	lab = {
		shore = { rx, 199.65 },
		normal = { 0, -1 },
		level = W.level,
		ocean = triangles(mesh, labCF),
		coast = if lm and lp then triangles(lm, lp.CFrame) else nil,
		-- Banco de arena del laboratorio (WaterLab.build): plano con pendiente 0,1 rad hacia +Z y franja húmeda.
		sand = { slope = 0.1, cross = 199.65 },
	}
	emit("lab", lab)
	print("[Fotos] lab", #lab.ocean.pos // 9, "triángulos de mar")
end

-- Texturas reales del juego: espuma (SeaFoam) y un fotograma de ondas finas (Ripples).
emit("textures", {
	foam = pixels(Foam.bake()),
	foamSize = Foam.size,
	ripple = pixels(Ripples.frame(Ripples.tables(), Ripples.index(t))),
	rippleSize = Ripples.SIZE,
	tile = Ripples.TILE,
})
emit("lighting", lightingInfo())
print("[Fotos] listo")
