local storage = game:GetService("ReplicatedStorage")
local W = require(storage.Shared.Physics.WaterLab)
local player = game:GetService("Players").LocalPlayer
local run = game:GetService("RunService")
local assets = game:GetService("AssetService")
local levels = { "Baja", "Media", "Alta", "Ultra" }
local sizes = { 12, 18, 24, 32 }
local colors = { Color3.fromRGB(15, 75, 92), Color3.fromRGB(21, 109, 112), Color3.fromRGB(28, 56, 81) }
local quality, foam, tint, alpha = 2, true, 1, 2
local config, part, mesh
local points = {}
local infinite
local generation = 0
local fallback = false
local function release()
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
	fallback = false
end
local function rebuild()
	release()
	if not config or config.Engine == 1 then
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
				m:SetFaceColors(face, { vertices[a].color, vertices[b].color, vertices[c].color })
			end
			for i = -n, n do
				for j = -n, n do
					local x, z = i * 4, j * 4
					local vertex = m:AddVertex(Vector3.new(x, if (i + j) % 2 == 0 then 9 else -9, z))
					table.insert(vertices, {
						id = vertex,
						x = x,
						z = z,
						color = m:AddColor(colors[1], 0),
						fade = math.min(1, (n - math.max(math.abs(i), math.abs(j))) / 4),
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
local function draw(root)
	local x, z = math.round(root.Position.X / 4) * 4, math.round(root.Position.Z / 4) * 4
	local time = workspace:GetServerTimeNow()
	for _, p in points do
		local dx, h, dz = W.sample(config, x + p.x, z + p.z, time)
		mesh:SetPosition(p.id, Vector3.new(p.x + dx, h, p.z + dz))
		local white = if foam
			then math.clamp(
				(h - config.Height * 0.36 + math.noise((x + p.x) / 9, (z + p.z) / 9, time % 1024 * 0.3) * 1.1)
					* 2,
				0,
				1
			)
			else 0
		mesh:SetColor(
			p.color,
			colors[tint]
				:Lerp(Color3.fromRGB(44, 117, 123), math.clamp(h * 0.42, 0, 1))
				:Lerp(Color3.fromRGB(227, 244, 241), white)
		)
		mesh:SetColorAlpha(p.color, p.fade * math.clamp(h * 3, 0, 1))
	end
	part.Transparency = alpha * 0.1
	part.CFrame = CFrame.new(x, W.level, z)
	part.Parent = workspace
end
local function mount(remote)
	local contact = require(script.Parent.WaterContact).new()
	local gui = Instance.new("ScreenGui")
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 15
	gui.Name = "LaCityWaterLab"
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
		if not config then
			return
		end
		if infinite then
			infinite.look(quality, foam, colors[tint], alpha)
		end
		labels.Engine.Text = "Motor · " .. W.engines[config.Engine]
		labels.Preset.Text = "Preset · " .. W.presets[config.Preset]
		labels.Quality.Text = "Calidad · " .. levels[quality]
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
					quality, foam, tint, alpha = 2, true, 1, 2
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
		show(false)
		config = nil
		release()
		top.Text = "Water Lab"
		panel.Visible = false
	end
	player.CharacterRemoving:Connect(leave)
	remote.OnClientEvent:Connect(function(data, message)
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
	run.Heartbeat:Connect(function(dt)
		if not config or not player.Character then
			return
		end
		local root = player.Character:FindFirstChild("HumanoidRootPart")
		if not root then
			return
		end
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
		delayDraw += dt
		if part and delayDraw >= 1 / ({ 12, 20, 30, 40 })[quality] then
			delayDraw = 0
			local start = os.clock()
			draw(root)
			cost += os.clock() - start
			updates += 1
		end
		if elapsed >= 1 then
			local metrics = if infinite then infinite.stats() else nil
			stats.Text = string.format(
				"%d FPS · %.1f MB global\n%.2f ms/malla · %d vértices\n%d objetos · %s",
				math.round(frames / elapsed),
				game:GetService("Stats"):GetTotalMemoryUsageMb(),
				if metrics then metrics.UpdateMs else 1000 * cost / math.max(1, updates),
				if metrics then metrics.Active else #points,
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
