local storage = game:GetService("ReplicatedStorage")
local players = game:GetService("Players")
local run = game:GetService("RunService")
local W = require(storage.Shared.Physics.WaterLab)
local Cars = require(storage.Shared.Config.Cars)
local vehicles = require(script.Parent.VehicleService)
local V = Vector3.new
local Y = W.level
local session
local function fill(material)
	for x = -640, 640, 256 do
		for z = -640, 640, 256 do
			workspace.Terrain:FillBlock(CFrame.new(x, Y - 40, z), V(256, 80, 256), material)
		end
	end
end
local function block(parent, size, x, y, z, mat, color, slope)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = CFrame.new(x, Y + y, z) * CFrame.Angles(slope or 0, 0, 0)
	p.Material = mat
	p.Color = Color3.fromHex(color)
	p.Parent = parent
	return p
end
local function build(folder)
	local m = Enum.Material
	fill(m.Water)
	block(folder, V(1536, 4, 1536), 0, -82, 0, m.Sand, "81765d")
	block(folder, V(1536, 14, 320), 0, -7, 200, m.Sand, "d8bf97", -0.1)
	-- Franja húmeda sobre la pendiente de arena.
	-- Desvanecer la humedad hacia tierra sin el borde recto de la placa anterior.
	for i = 0, 13 do
		local z = 197 + i * 1.5
		local wet = block(
			folder,
			V(1536, 0.04, 1.5 / math.cos(0.1)),
			0,
			(z - 200) * math.tan(0.1) + 0.032,
			z,
			m.Sand,
			"927e62",
			-0.1
		)
		wet.CanCollide = false
		wet.CanQuery = false
		wet.CanTouch = false
		wet.Transparency = 0.23 + 0.77 * math.clamp((i - 2) / 11, 0, 1)
		wet.Reflectance = 0.05
	end
	block(folder, V(1536, 90, 416), 0, -30, 560, m.Sand, "c4aa80")
	block(folder, V(1536, 1, 48), 0, 15, 420, m.Asphalt, "44464a")
	block(folder, V(30, 1, 190), 80, 15, 320, m.Asphalt, "494d51")
	block(folder, V(30, 1, 52), 80, 19, 200, m.Concrete, "92938f", 0.15)
	block(folder, V(22, 3, 178), -200, 3, 174, m.WoodPlanks, "81674c")
	block(folder, V(120, 3, 16), -200, 3, 100, m.WoodPlanks, "81674c")
	for i = 0, 12 do
		local rock = block(
			folder,
			V(55 + i * 2, 70, 60),
			320 + math.cos(i) * 58,
			-12 + i % 4 * 4,
			-340 + math.sin(i) * 56,
			m.Slate,
			"66655c"
		)
		rock.Shape = Enum.PartType.Ball
	end
	block(folder, V(90, 38, 90), 320, -4, -340, m.Sand, "c7af82")
	for i = 0, 7 do
		local x = -720 + i * 50
		local cliff = block(folder, V(68, 90 + i % 3 * 17, 108), x, 0, 166, m.Rock, "68645a")
		cliff.CFrame *= CFrame.Angles(0.17, 0.16 * math.sin(i * 3), 0.17 * math.cos(i))
		for j = 0, 4 do
			local index = i * 5 + j
			local layer = block(
				folder,
				V(24 + index % 4 * 4, 19 + index % 3 * 11, 28),
				x - 20 + j * 10,
				2,
				106 + 5 * math.sin(index * 0.8),
				m.Slate,
				if j % 2 == 0 then "55534d" else "68645b"
			)
			layer.CFrame *= CFrame.Angles(0.33, math.sin(index) * 0.5, index * 0.7)
		end
	end
end
local function move(s, x, y, z)
	local root = s.char.HumanoidRootPart
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	s.char:PivotTo(CFrame.new(x, Y + y, z))
end
local function clear(s)
	for _, p in s.items do
		p:Destroy()
	end
	table.clear(s.items)
	table.clear(s.contacts)
end
local function close(s, restore)
	if s ~= session then
		return
	end
	if s.config.Engine == 4 then
		W.infinite().stop()
	end
	s.tick:Disconnect()
	s.removing:Disconnect()
	clear(s)
	s.folder:Destroy()
	fill(Enum.Material.Air)
	s.player:SetAttribute("InPhysicsLab", false)
	session = nil
	if restore and s.char.Parent then
		s.char:PivotTo(s.home)
		s.char.HumanoidRootPart.AssemblyLinearVelocity = Vector3.zero
	end
end
local function float(s, boat)
	local p = block(
		s.folder,
		if boat then V(8, 2, 17) else V(4, 4, 4),
		if boat then -200 else -185,
		if boat then 2 else 14,
		72,
		Enum.Material.WoodPlanks,
		"975f38"
	)
	local seat
	if boat then
		seat = Instance.new("VehicleSeat")
		seat.Size = V(3, 1, 3)
		seat.CFrame = p.CFrame * CFrame.new(0, 1.5, 2)
		seat.HeadsUpDisplay = false
		seat:SetAttribute("WaterLabBoat", true)
		seat.Parent = p
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = p
		weld.Part1 = seat
		weld.Parent = p
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			if seat.Occupant and seat.Occupant.Parent ~= s.char then
				seat.Occupant.Sit = false
			end
		end)
	end
	p.CustomPhysicalProperties = PhysicalProperties.new(5, 0.4, 0)
	p.Anchored = false
	p:SetNetworkOwner(nil)
	s.items[if boat then "Boat" else "Box"] = p
	if seat then
		s.throttle, s.steer = 0, 0
		move(s, -200, 6, 74)
		seat:Sit(s.char.Humanoid)
	end
end
local Splash = require(storage.Shared.Physics.Splash)
local function contact(s, name, p, t)
	if not p or not p.Parent or p.Anchored then
		return
	end
	local pos = p.Position
	local h = Y + W.height(s.config, pos.X, pos.Z, t)
	local gap = pos.Y - h - p.Size.Y * 0.5
	local state = s.contacts[name]
	local v = p.AssemblyLinearVelocity
	if not state or state.part ~= p then
		state = { part = p, gap = if gap <= 0 then 0.1 else gap, velocity = v, last = 0 }
		s.contacts[name] = state
	end
	if Splash.crossed(state.gap, gap) and t - state.last > 0.75 then
		local impact = if state.velocity.Magnitude > v.Magnitude then state.velocity else v
		if impact.Magnitude > 3 or name == "Box" then
			s.remote:FireClient(s.player, "Splash", V(pos.X, h, pos.Z), p.AssemblyMass, impact, name)
			state.last = t
		end
	elseif name == "Boat" and math.abs(gap) < 3 and v.Magnitude > 8 and t - state.last > 0.13 then
		local stern = pos - p.CFrame.LookVector * 7
		s.remote:FireClient(
			s.player,
			"Splash",
			V(stern.X, Y + W.height(s.config, stern.X, stern.Z, t), stern.Z),
			p.AssemblyMass,
			v,
			"wake"
		)
		state.last = t
	end
	state.velocity = v
	state.gap = gap
end
local function step(s, dt)
	local t = workspace:GetServerTimeNow()
	for name, p in s.items do
		contact(s, name, if name == "Car" then p.PrimaryPart else p, t)
		if name == "Car" then
			continue
		end
		local seat = p:FindFirstChildOfClass("VehicleSeat")
		if seat and not seat.Occupant then
			s.throttle, s.steer = 0, 0
		end
		local vel = p.AssemblyLinearVelocity
		local pos = p.Position
		local mass = p.AssemblyMass
		local function water(x, z)
			return Y + W.height(s.config, pos.X + x, pos.Z + z, t)
		end
		local h = water(0, 0)
		if pos.Y > h + 3 then
			continue
		end
		local current = if s.config.Preset == 6 then V(12, 0, 0) else V(s.config.Wind * 0.45, 0, 0)
		local target = current + p.CFrame.LookVector * (if seat then (s.throttle or 0) * 48 else 0)
		local lift = workspace.Gravity * 0.90 + 42 * (h - pos.Y) - 10 * vel.Y
		local force = V((target.X - vel.X) * 2, lift, (target.Z - vel.Z) * 2)
		p:ApplyImpulse(force * mass * math.min(dt, 0.05))
		local normal = V(water(-4, 0) - water(4, 0), 8, water(0, -4) - water(0, 4)).Unit
		p.AssemblyAngularVelocity = p.CFrame.UpVector:Cross(normal) * 4
			- Vector3.yAxis * (if seat then (s.steer or 0) * 1.5 else 0)
	end
	local root = s.char:FindFirstChild("HumanoidRootPart")
	if root and ((root.Position - V(0, Y, 0)).Magnitude > 740) then
		s.char.Humanoid.Sit = false
		if not s.char.Humanoid.SeatPart then
			move(s, 0, 9, 230)
		end
	end
end
local function start()
	local remote = Instance.new("RemoteEvent")
	remote.Name = "WaterLab"
	local last = {}
	players.PlayerRemoving:Connect(function(player)
		last[player] = nil
		if session and session.player == player then
			close(session, false)
		end
	end)
	remote.OnServerEvent:Connect(function(player, key, gas, turn)
		if key == "Drive" then
			local current = session
			if
				current
				and current.player == player
				and type(gas) == "number"
				and type(turn) == "number"
				and math.abs(gas) <= 1
				and math.abs(turn) <= 1
			then
				local boat = current.items.Boat
				if boat and boat.VehicleSeat.Occupant == current.char:FindFirstChildOfClass("Humanoid") then
					current.throttle, current.steer = gas, turn
				end
			end
			return
		end
		if
			player:GetAttribute("SkyDev") ~= true
			or type(key) ~= "string"
			or os.clock() - (last[player] or -1) < 0.16
		then
			return
		end
		last[player] = os.clock()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hum or hum.Health <= 0 or not char:FindFirstChild("HumanoidRootPart") then
			return
		end
		local s = session
		if key == "Entrar" and not s and not hum.Sit then
			local folder = Instance.new("Folder")
			folder.Name = "WaterLab"
			folder.Parent = workspace
			s = {
				player = player,
				char = char,
				home = char:GetPivot(),
				folder = folder,
				items = {},
				contacts = {},
				remote = remote,
				config = W.preset(2),
			}
			session = s
			s.tick = run.PreSimulation:Connect(function(dt)
				step(s, dt)
			end)
			s.removing = player.CharacterRemoving:Once(function()
				close(s, false)
			end)
			build(folder)
			player:SetAttribute("InPhysicsLab", true)
			move(s, 0, 9, 230)
		elseif not s or s.player ~= player or s.char ~= char then
			remote:FireClient(player, nil, "Ocupado o sentado")
			return
		elseif W.limits[key] then
			s.config[key] = s.config[key] % W.limits[key] + 1
		elseif key == "Preset" then
			s.config = W.preset(s.config.Preset % #W.presets + 1)
		elseif key == "Default" then
			s.config = W.preset(2)
		elseif hum.Sit or hum.SeatPart then
			hum.Sit = false
			remote:FireClient(player, s.config, "Baja y repite")
			return
		elseif key == "Ciudad" then
			close(s, true)
			remote:FireClient(player, nil)
			return
		elseif key == "Reset" then
			clear(s)
			move(s, 0, 9, 230)
		elseif W.zones[key] then
			local zone = W.zones[key]
			move(s, zone[1], if key == "Isla" or key == "Rampa" then 22 else 8, zone[2])
		elseif key == "Car" or key == "Boat" or key == "Box" then
			if s.items[key] then
				s.items[key]:Destroy()
				s.items[key] = nil
			end
			if key == "Car" then
				if not Cars.MENU[1] then
					remote:FireClient(player, s.config, "Cargando catálogo")
					return
				end
				move(s, 90, 20, 390)
				local car = vehicles.makeCar(Cars.MENU[1], CFrame.new(80, Y + 20, 390), player, "open-tire")
				car:SetAttribute("LabVehicle", true)
				s.items.Car = car
			else
				if key == "Box" then
					move(s, -190, 8, 100)
				end
				float(s, key == "Boat")
			end
		else
			return
		end
		if s.config.Engine == 4 or s.infinite then
			W.infinite().configure(s.config, W.level)
		end
		s.infinite = s.config.Engine == 4
		local count = 0
		for _ in s.items do
			count += 1
		end
		s.config.Objects = count
		remote:FireClient(player, s.config)
	end)
	remote.Parent = storage
end
return { start = start }
