local storage = game:GetService("ReplicatedStorage")
local W = require(storage.Shared.Physics.WaterLab)
local beach = require(storage.Shared.Physics.Breakers)
local player = game:GetService("Players").LocalPlayer
local run = game:GetService("RunService")
local assets = game:GetService("AssetService")
local levels = { "Baja", "Media", "Alta", "Ultra" }
local sizes = { 12, 18, 24, 32 }
local colors = { Color3.fromRGB(15, 75, 92), Color3.fromRGB(21, 109, 112), Color3.fromRGB(28, 56, 81) }
local quality, foam, tint, alpha = 3, true, 1, 2
local config, part, mesh
local lighting = game:GetService("Lighting")
local sheets = require(script.Parent.WaterFoam).new()
local terrain = workspace.Terrain
local original = {}
local function restore()
	for key, value in original do
		terrain[key] = value
	end
	table.clear(original)
end
local function coast()
	restore()
	if not config or config.Engine ~= 2 then
		return
	end
	for key, value in
		{
			WaterWaveSize = 0,
			WaterReflectance = if quality >= 3 then 0.48 else 0.26,
			WaterTransparency = 0.62,
			WaterColor = if tint == 1 then Color3.fromRGB(23, 101, 99) else colors[tint],
		}
	do
		original[key] = terrain[key]
		terrain[key] = value
	end
end
local points = {}
local gridAxis = require(storage.Shared.Physics.WaterGrid)
local rows, columns = {}, {}
local ripple, uvX, uvZ
local tile = require(storage.Shared.Physics.Ripples).TILE
local function tone()
	return if tint == 1 then workspace.Terrain.WaterColor else colors[tint]
end
local infinite
local generation = 0
local fallback = false
local function release()
	sheets.clear()
	if infinite then
		infinite.stop()
		infinite = nil
	end
	generation += 1
	if part then
		part:Destroy()
		part = nil
	end
	if mesh then
		mesh:Destroy()
		mesh = nil
	end
	points = {}
	ripple, uvX, uvZ = nil, nil, nil
	fallback = false
end
local function rebuild()
	release()
	if not config then
		return
	end
	sheets.start(quality)
	if config.Engine == 1 then
		return
	end
	if config.Engine == 4 then
		infinite = W.infinite()
		infinite.configure(config, W.level)
		return
	end
	local id = generation
	local n = sizes[quality]
	task.spawn(function()
		local m
		local ok, result = pcall(function()
			m = assert(assets:CreateEditableMesh())
			local vertices = {}
			local function triangle(a, b, c)
				local face = m:AddTriangle(vertices[a].id, vertices[b].id, vertices[c].id)
				m:SetFaceUVs(face, { vertices[a].uv, vertices[b].uv, vertices[c].uv })
				m:SetFaceColors(face, { vertices[a].color, vertices[b].color, vertices[c].color })
			end
			for i = -n, n do
				for j = -n, n do
					local x, z = gridAxis(i, n, 0), gridAxis(j, n, 0)
					local vertex = m:AddVertex(Vector3.new(x, if (i + j) % 2 == 0 then 9 else -9, z))
					table.insert(vertices, {
						id = vertex,
						uv = m:AddUV(Vector2.new(x / tile, z / tile)),
						i = i,
						j = j,
						color = m:AddColor(colors[1], 0),
					})
					local k = #vertices
					if i > -n and j > -n then
						triangle(k - 2 * n - 2, k - 2 * n - 1, k - 1)
						triangle(k - 1, k - 2 * n - 1, k)
					end
				end
			end
			-- selene: allow(undefined_variable)
			local surface = assets:CreateMeshPartAsync(Content.fromObject(m))
			if generation ~= id then
				surface:Destroy()
				m:Destroy()
				return
			end
			surface.Anchored = true
			surface.CanCollide = false
			surface.CanTouch = false
			surface.CanQuery = false
			surface.CastShadow = false
			surface.Color = Color3.new(1, 1, 1)
			surface.Reflectance = 0.06
			surface.Name = "LaCityWater"
			part, mesh, points = surface, m, vertices
			ripple = require(script.Parent.OceanController).ripples(surface, function()
				return generation == id
			end, quality >= 2)
		end)
		if not ok then
			if m then
				m:Destroy()
			end
			if generation == id then
				fallback = true
				warn("WaterLab", result)
			end
		end
	end)
end

local function draw(root, time, shade)
	local x, z = math.round(root.Position.X / 3) * 3, math.round(root.Position.Z / 3) * 3
	local base = tone()
	local crest = base:Lerp(Color3.fromRGB(145, 191, 194), 0.28)
	local gerstner = config.Engine == 2
	local sun = lighting:GetSunDirection()
	local eye = workspace.CurrentCamera.CFrame.Position - Vector3.new(x, W.level, z)
	local cool = Color3.fromRGB(141, 193, 178)
	local sky = Color3.fromRGB(185, 206, 214)
	local gold = Color3.fromRGB(255, 240, 209)
	local shift = x ~= uvX or z ~= uvZ
	uvX, uvZ = x, z

	local n = sizes[quality]
	for k = -n, n do
		local col, row = columns[k] or {}, rows[k] or {}
		col.pos, col.fade, col.detail = gridAxis(k, n, root.Position.X - x)
		row.pos, row.fade, row.detail = gridAxis(k, n, root.Position.Z - z)
		columns[k], rows[k] = col, row
	end
	local column, front
	for _, p in points do
		local col, row = columns[p.i], rows[p.j]
		local wx, wz = x + col.pos, z + row.pos
		local detail = if quality >= 3 then 1 else math.min(col.detail, row.detail)
		if wx ~= p.wx or wz ~= p.wz then
			p.wx, p.wz = wx, wz
			local warp = math.noise(wx / 31, wz / 31, 7.4) * 0.21
			local cross = if quality >= 3 then -warp * 0.68 else math.noise(wx / 54, wz / 54, 1.3) * 0.18
			mesh:SetUV(p.uv, Vector2.new(wx / tile + wz * 0.006 + warp, wz / tile - wx * 0.004 + cross))
		end
		if gerstner and wz >= 155 and column ~= col.pos then
			column = col.pos
			front = beach.front(x + column, time * config.Speed / 3, config.Height)
		end
		local dx, h, dz = W.sample(config, wx, wz, time, front, detail)
		mesh:SetPosition(p.id, Vector3.new(col.pos + dx, h, row.pos + dz))
		if gerstner and not shift and not shade and wz < 155 then
			continue
		end
		local white = 0
		if foam and h > config.Height * 0.24 then
			local patch = math.noise(wx / 8, wz / 8, time % 1024 * 0.24)
			white = math.clamp((h / config.Height - 0.24) * 2.4, 0, 0.58)
				* math.clamp(0.36 + patch * 1.6, 0, 1)
		end
		local color = base:Lerp(crest, math.clamp(h * 0.5, 0, 1))
		local opacity = math.clamp(h * 1.25, 0, 0.76)
		if gerstner then
			local north = wz
			local shoal = math.clamp((north - 60) / 138, 0, 1)
			local view = eye - Vector3.new(col.pos, h, row.pos)
			local grazing = (1 - math.clamp(view.Y / math.max(0.1, view.Magnitude), 0, 1)) ^ 4
			local sheen = 0
			if sun.Y > 0 and view.Y > 0 then
				local half = sun + view.Unit
				local slope = math.noise(wx / 12, north / 12, time % 1024 * 0.5) * 0.18 * detail
				local alignment = (half.Y + half.X * slope - half.Z * slope * 0.65)
					/ math.max(0.001, half.Magnitude)
				sheen = math.clamp(alignment, 0, 1) ^ 90
			end
			color = base:Lerp(cool, 0.13 + 0.48 * shoal + 0.10 * math.min(1, h))
				:Lerp(sky, grazing * 0.46)
				:Lerp(gold, sheen * 0.58)
			opacity = if h <= 0
				then 0
				else math.clamp(0.5 + grazing * 0.35 + sheen * 0.23 - 0.2 * shoal, 0.24, 0.94)
			white *= 0.54 * detail
		end
		mesh:SetColor(p.color, color:Lerp(Color3.fromRGB(216, 236, 235), white))
		mesh:SetColorAlpha(p.color, col.fade * row.fade * opacity)
	end
	part.Transparency = alpha * 0.1
	part.CFrame = CFrame.new(x, W.level, z)
	part.Parent = workspace
end
-- En fotogramas intermedios solo se mueve la superficie cercana al casco.
local function nearHull(time)
	local n = sizes[quality]
	local stride = 2 * n + 1
	for i = -6, 6 do
		for j = -6, 6 do
			local p = points[(n + i) * stride + n + j + 1]
			local dx, h, dz = W.sample(config, p.wx, p.wz, time)
			mesh:SetPosition(p.id, Vector3.new(i * 3 + dx, h, j * 3 + dz))
		end
	end
end
local function mount(remote)
	local gui = Instance.new("ScreenGui")
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 15
	gui.Name = "LaCityWaterLab"
	local sync = true
	local function hull()
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local seat = hum and hum.SeatPart
		if sync and seat and seat:GetAttribute("WaterLabBoat") then
			return seat.Parent
		end
		return nil
	end
	local spray = require(script.Parent.WaterSpray).new()
	local function emit(origin, mass, velocity, kind)
		spray.emit(origin, mass, velocity, kind, quality)
	end
	local contact = require(script.Parent.WaterContact).new(emit)
	local panel = Instance.new("ScrollingFrame")
	panel.Size = UDim2.new(0, 226, 0.68, 0)
	panel.Position = UDim2.fromOffset(6, 52)
	panel.BackgroundColor3 = Color3.fromRGB(13, 29, 39)
	panel.CanvasSize = UDim2.new()
	panel.AutomaticCanvasSize = Enum.AutomaticSize.Y
	panel.ScrollBarThickness = 5
	panel.Visible = false
	panel.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 3)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
	local function button(parent, label, callback)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(218, 44)
		b.Text = label
		b.BackgroundColor3 = Color3.fromRGB(24, 59, 72)
		b.TextColor3 = Color3.fromRGB(220, 248, 246)
		b.TextSize = 15
		b.Font = Enum.Font.GothamMedium
		b.LayoutOrder = #parent:GetChildren()
		local corner = Instance.new("UICorner")
		corner.Parent = b
		b.Parent = parent
		if callback then
			b.Activated:Connect(callback)
		end
		return b
	end
	local top
	top = button(gui, "Water Lab", function()
		if config then
			panel.Visible = not panel.Visible
		else
			remote:FireServer("Entrar")
		end
	end)
	top.Position = UDim2.fromOffset(6, 4)
	local stats = button(panel, "Midiendo…")
	stats.Size = UDim2.fromOffset(218, 76)
	stats.TextSize = 13
	local labels = {}
	local function refresh()
		coast()
		if not config then
			return
		end
		if infinite then
			infinite.look(quality, foam, tone(), alpha)
		end
		labels.Engine.Text = "Motor · " .. W.engines[config.Engine]
		labels.Preset.Text = "Preset · " .. W.presets[config.Preset]
		labels.Quality.Text = "Calidad · " .. levels[quality]
		labels.Sync.Text = if sync then "Estela · Local" else "Estela · Servidor"
		labels.Foam.Text = if foam then "Espuma · Sí" else "Espuma · No"
		labels.Color.Text = "Tono · " .. tint
		labels.Alpha.Text = "Transparencia · " .. alpha * 10 .. "%"
		for k, v in { Height = "Altura", Speed = "Velocidad", Direction = "Dirección", Wind = "Viento" } do
			labels[k].Text = v
				.. " · "
				.. (if k == "Direction" then (config[k] - 1) * 45 .. "°" else tostring(config[k]))
		end
	end
	for _, entry in
		{
			{ "Engine" },
			{ "Preset" },
			{ "Quality" },
			{ "Sync" },
			{ "Car", "Coche · Open-Tire" },
			{ "Boat", "Pilotar lancha" },
			{ "Box", "Caja flotante" },
			{ "Exit", "Salir del asiento" },
			{ "Reset", "Reiniciar prueba" },
			{ "Ciudad", "Volver a la ciudad" },
			{ "Height" },
			{ "Speed" },
			{ "Direction" },
			{ "Wind" },
			{ "Foam" },
			{ "Alpha" },
			{ "Color" },
			{ "Default", "Restaurar ajustes" },
		}
	do
		local k = entry[1]
		labels[k] = button(panel, entry[2] or k, function()
			if k == "Quality" then
				quality = quality % 4 + 1
				rebuild()
			elseif k == "Sync" then
				sync = not sync
				table.clear(spray.trail)
			elseif k == "Foam" then
				foam = not foam
			elseif k == "Alpha" then
				alpha = alpha % 6 + 1
			elseif k == "Color" then
				tint = tint % 3 + 1
			elseif k == "Exit" then
				player.Character.Humanoid.Sit = false
			else
				if k == "Default" then
					quality, foam, tint, alpha = 3, true, 1, 2
					sync = true
					table.clear(spray.trail)
					rebuild()
				end
				remote:FireServer(k)
				if k == "Boat" or k == "Car" then
					panel.Visible = false
				end
			end
			refresh()
		end)
	end
	for k in W.zones do
		button(panel, "Ir · " .. k, function()
			remote:FireServer(k)
			panel.Visible = false
		end)
	end
	local axis = 0
	local vertical = {}
	for i, label in { "Bucear", "Subir" } do
		local control = button(gui, label)
		control.Size = UDim2.fromOffset(78, 42)
		control.Position = UDim2.new(1, -92, 0.32, (i - 1) * 46)
		control.Visible = false
		local direction = if i == 1 then -1 else 1
		control.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				axis = direction
				input.Changed:Connect(function()
					if
						input.UserInputState == Enum.UserInputState.End
						or input.UserInputState == Enum.UserInputState.Cancel
					then
						if axis == direction then
							axis = 0
						end
					end
				end)
			end
		end)
		table.insert(vertical, control)
	end
	local function show(active)
		if not active then
			axis = 0
		end
		for _, b in vertical do
			b.Visible = active
		end
	end
	run.PreSimulation:Connect(function(dt)
		if config then
			show(contact.update(player.Character, config, dt, axis))
		end
	end)
	local function leave()
		contact.clear()
		spray.clear()
		restore()
		show(false)
		config = nil
		release()
		top.Text = "Water Lab"
		panel.Visible = false
	end
	player.CharacterRemoving:Connect(leave)
	remote.OnClientEvent:Connect(function(data, message, mass, velocity, kind)
		if data == "Splash" then
			if kind == "wake" and hull() then
				return
			end
			if config and (workspace.CurrentCamera.CFrame.Position - message).Magnitude < 200 then
				emit(message, mass, velocity, kind)
			end
			return
		end
		local old = config
		config = data
		if not data then
			leave()
		else
			if not old then
				panel.Visible = true
			end
			if not old or old.Engine ~= data.Engine then
				rebuild()
			elseif infinite then
				infinite.configure(config, W.level)
			end
			refresh()
			top.Text = "Agua · " .. W.engines[data.Engine]
		end
		if message then
			top.Text = message
		end
	end)
	local elapsed, frames, cost, updates, delayDraw, drive = 0, 0, 0, 0, 0, 0
	local rates = { 24, 30, 40, 60 }
	local shade = true
	run.Heartbeat:Connect(function(dt)
		if not config or not player.Character then
			return
		end
		local root = player.Character:FindFirstChild("HumanoidRootPart")
		if not root then
			return
		end
		spray.step()
		drive += dt
		if drive > 0.08 then
			drive = 0
			local seat = player.Character.Humanoid.SeatPart
			if seat and seat:IsA("VehicleSeat") and seat.Name == "VehicleSeat" then
				remote:FireServer("Drive", seat.ThrottleFloat, seat.SteerFloat)
			end
		end
		frames += 1
		elapsed += dt
		local time = workspace:GetServerTimeNow()
		local start = os.clock()
		if ripple then
			ripple(time)
		end
		local boat = hull()
		local interval = 1 / rates[quality]
		delayDraw += dt
		if delayDraw + 1e-5 >= interval then
			delayDraw = math.max(0, delayDraw - interval) % interval
			if part then
				draw(root, time, shade)
			end
			shade = not shade
			if boat and foam then
				local pos = boat.Position
				local gap = pos.Y - W.level - W.height(config, pos.X, pos.Z, time) - boat.Size.Y * 0.5
				local velocity = boat.AssemblyLinearVelocity
				if math.abs(gap) < 3 and velocity.Magnitude > 8 then
					spray.follow(pos - boat.CFrame.LookVector * 7, boat.CFrame.RightVector, time)
				end
			end
			sheets.draw(root, config, time, spray.trail, spray.events, foam)
			updates += 1
		elseif part and uvX and config.Engine == 2 and quality >= 3 then
			nearHull(time)
		end
		cost += os.clock() - start
		if elapsed >= 1 then
			local metrics = if infinite then infinite.stats() else nil
			stats.Text = string.format(
				"%d FPS · %.1f MB global\n%.2f ms/malla · %d vértices\n%d objetos · %s",
				math.round(frames / elapsed),
				game:GetService("Stats"):GetTotalMemoryUsageMb(),
				if metrics then metrics.UpdateMs else 1000 * cost / math.max(1, updates),
				(if metrics then metrics.Active else #points) + (if foam then sheets.count() else 0),
				config.Objects,
				if fallback then "Sin malla" else levels[quality]
			)
			elapsed, frames, cost, updates = 0, 0, 0, 0
		end
	end)
	gui.Parent = player:WaitForChild("PlayerGui")
end
local function start()
	task.spawn(function()
		while not player:GetAttribute("SkyDev") do
			player:GetAttributeChangedSignal("SkyDev"):Wait()
		end
		mount(storage:WaitForChild("WaterLab"))
	end)
end
return { start = start }
