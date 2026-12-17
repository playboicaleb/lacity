-- Acceso por SkyDev resuelto por SkyService en el servidor.
local ENABLED = true
local Engines = require(script.Parent.VehicleEngines)
local LabCharacter = require(script.Parent.LabCharacter)
local Core = require(game:GetService("ReplicatedStorage").Shared.Physics.Core)
local Players = game:GetService("Players")
local storage = game:GetService("ReplicatedStorage")
local Landing = require(storage.Shared.Physics.Landing)
local origin = CFrame.new(0, 2200, 0)
local session
local function build(material)
	local track = Instance.new("Model")
	track.Name = "PhysicsLab"
	track.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local function block(size, x, y, z)
		local part = Instance.new("Part")
		part.Anchored = true
		part.Size = size
		part.CFrame = origin * CFrame.new(x, y, z)
		part.Material = material
		part.Parent = track
		return part
	end
	block(Vector3.new(120, 2, 1600), 0, -1, 0)
	for _, sign in { -1, 1 } do
		block(Vector3.new(2, 18, 1600), sign * 59, 9, 0)
		block(Vector3.new(120, 18, 2), 0, 9, sign * 799)
	end
	-- Dejar libre la recta central. Pista de baches y rampa a la derecha.
	for i = 1, 5 do
		local bump = block(Vector3.new(24, 0.55, 3), 32, 0, 600 - i * 16)
		bump.Material = Enum.Material.Concrete
	end
	local ramp = block(Vector3.new(28, 1, 60), 32, 4.65, 425)
	ramp.CFrame *= CFrame.Angles(math.rad(10), 0, 0)
	block(Vector3.new(26, 0.3, 110), -32, 0, 540).Material = Enum.Material.Sand
	block(Vector3.new(26, 0.3, 110), -32, 0, 425).Material = Enum.Material.Grass
	-- Bordillo transversal idéntico al de la ciudad, fuera de la recta central.
	local curb = require(storage.Shared.Physics.Curb).height
	local sidewalk = block(Vector3.new(24, curb, 8), -32, curb / 2, 670)
	sidewalk.Material = Enum.Material.Concrete
	sidewalk.Name = "Sidewalk"
	track.Parent = workspace
	return track
end

local function move(character, cf)
	local root = character:FindFirstChild("HumanoidRootPart")
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		character:PivotTo(cf)
	end
end

local function resetTargets(current)
	if current.box then
		current.box:Destroy()
	end
	if current.dummy then
		current.target.recover()
		move(current.dummy, origin * CFrame.new(0, 4, 640))
	end
	local box = Instance.new("Part")
	box.Name = "LabBox"
	box.Size = Vector3.new(3, 3, 3)
	box.Material = Enum.Material.Wood
	box.CFrame = origin * CFrame.new(23, 2, 714)
	box.Parent = current.track
	box:SetNetworkOwner(nil)
	current.box = box
	current.boxVelocity = Vector3.zero
	box.Touched:Connect(function(part)
		if current.motion and part:IsDescendantOf(current.character) then
			current.body.impact(box, current.boxVelocity)
		end
	end)
end

-- El conductor autorizado simula el muñeco y su coche en el mismo equipo.
local function syncDummy(current)
	if current ~= session or not current.dummy then
		return
	end
	local seat = current.car and current.car:FindFirstChild("DriveSeat")
	local driving = seat
		and seat.Occupant
		and seat.Occupant.Parent == current.character
		and current.player:GetAttribute("SkyDev") == true
	local root = current.dummy:FindFirstChild("HumanoidRootPart")
	if root and root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(if driving then current.player else nil)
	end
end

local function addDummy(current)
	local ok, rig = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(
			Instance.new("HumanoidDescription"),
			Enum.HumanoidRigType.R15
		)
	end)
	if not ok then
		warn("Physics Lab R15", rig)
		return
	end
	if current ~= session then
		rig:Destroy()
		return
	end
	rig.Name = "LabR15"
	rig:PivotTo(origin * CFrame.new(0, 4, 640))
	rig.Parent = current.track
	current.dummy = rig
	current.target = LabCharacter.new(rig, true)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { rig }
	current.targetParams = params
	syncDummy(current)
end

local function watch(current)
	local root = current.character.HumanoidRootPart
	local h = current.character:FindFirstChildOfClass("Humanoid")
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { current.character }
	params.RespectCanCollide = true
	local peak, previousDown = root.Position.Y, 0
	current.monitor = game:GetService("RunService").PreSimulation:Connect(function(dt)
		if current ~= session or not root.Parent then
			return
		end
		if current.box then
			current.boxVelocity = current.box.AssemblyLinearVelocity - root.AssemblyLinearVelocity
		end
		if
			current.car
			and current.car.PrimaryPart
			and current.dummy
			and current.dummy:FindFirstChild("HumanoidRootPart")
		then
			local chassis = current.car.PrimaryPart
			local target = current.dummy.HumanoidRootPart
			current.hitVelocity = chassis.AssemblyLinearVelocity - target.AssemblyLinearVelocity
			-- Barrer solo el próximo paso contra el R15. Touched cubre contactos ya iniciados.
			local sweep = current.hitVelocity * math.min(dt, 1 / 30)
			if
				not current.dummy:GetAttribute("LabFallen")
				and current.hitVelocity.Magnitude > 16
				and sweep.Magnitude > 0
				and sweep.Magnitude < 100
				and (target.Position - chassis.Position).Magnitude < chassis.Size.Magnitude / 2 + sweep.Magnitude + 5
				and workspace:Blockcast(chassis.CFrame, chassis.Size, sweep, current.targetParams)
			then
				current.target.impact(chassis, current.hitVelocity)
			end
		end
		local y = root.Position.Y
		local down = -root.AssemblyLinearVelocity.Y
		if
			not current.motion
			or h.SeatPart
			or current.character:GetAttribute("LabFallen")
			or down <= 0 and previousDown < 75
		then
			peak = y
			previousDown = 0
			return
		end
		peak = math.max(peak, y)
		local height = h.HipHeight + root.Size.Y / 2
		local ground = workspace:Raycast(root.Position, -Vector3.yAxis * (height + 1.5), params)
		if ground and ground.Normal.Y > 0.45 then
			local gap = ground.Distance - height
			if Landing.hard(peak - y + gap, math.max(down, previousDown), gap) then
				current.body.fall(1.35)
			end
			if gap <= 0.35 then
				peak = y
			end
		end
		previousDown = down
	end)
end

local function close(player, restore)
	if not session or session.player ~= player then
		return
	end
	local old = session
	session = nil
	old.monitor:Disconnect()
	old.body.destroy()
	if old.target then
		old.target.destroy()
	end
	player:SetAttribute("LabMotion", nil)
	player:SetAttribute("LabEngine", nil)
	if old.car then
		old.car:Destroy()
	end
	if restore and player.Character == old.character then
		move(old.character, old.home)
	end
	old.track:Destroy()
	player:SetAttribute("InPhysicsLab", nil)
	player:SetAttribute("LabCar", nil)
end

-- Solo hay vigilancia mientras existe la pista. Evita que el coche caiga a la ciudad.
local function guard(current)
	if session ~= current then
		return
	end
	local car = current.car
	for _, obj in { current.box, current.dummy } do
		if
			obj and (obj:GetPivot().Position - origin.Position).Magnitude > 1000
			or obj and obj:GetPivot().Position.Y < origin.Y - 10
		then
			resetTargets(current)
			break
		end
	end
	local function outside(position)
		local p = origin:PointToObjectSpace(position)
		return math.abs(p.X) > 65 or math.abs(p.Z) > 810 or math.abs(p.Y) > 50
	end
	if current.player:GetAttribute("SkyDev") ~= true or outside(current.character:GetPivot().Position) then
		close(current.player, true)
		return
	end
	if car and outside(car:GetPivot().Position) then
		car:Destroy()
		current.car = nil
		syncDummy(current)
		current.player:SetAttribute("LabCar", "Reiniciar")
	end
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if other ~= current.player and character and not outside(character:GetPivot().Position) then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				if humanoid.SeatPart then
					humanoid.Sit = false
					continue
				end
				local spawnPoint = other.RespawnLocation
					or workspace:FindFirstChildWhichIsA("SpawnLocation", true)
				if spawnPoint then
					move(character, spawnPoint.CFrame + Vector3.yAxis * 5)
				end
			end
		end
	end
	task.delay(0.25, guard, current)
end

local function makeHandler(remote, last)
	local Cars = require(storage.Shared.Config.Cars)
	local Materials = require(storage.Shared.Physics.Materials)
	local service = require(script.Parent.VehicleService)
	return function(player, action)
		if not ENABLED or player:GetAttribute("SkyDev") ~= true then
			return
		end
		local now = os.clock()
		if last[player] and now - last[player] < 0.75 then
			return
		end
		last[player] = now
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 or not character:FindFirstChild("HumanoidRootPart") then
			return
		end
		if
			session
			and session.player == player
			and action == "Ciudad"
			and humanoid.SeatPart
			and session.car
			and humanoid.SeatPart:IsDescendantOf(session.car)
		then
			humanoid.Sit = false
			close(player, true)
			return
		end
		if humanoid.SeatPart or humanoid.Sit then
			remote:FireClient(player, "Baja del coche")
			return
		end
		if action == "MotorCiudad" and not player:GetAttribute("InPhysicsLab") then
			local message = service.cycleStreet(player)
			if message then
				remote:FireClient(player, message)
			end
			return
		end
		if action == "Entrar" then
			if session then
				remote:FireClient(player, "Pista ocupada")
				return
			end
			session = {
				player = player,
				character = character,
				home = character:GetPivot(),
				track = build(Enum.Material[Materials.profiles.Asphalt.native]),
				index = 1,
				motion = false,
				engine = Cars.ENGINES.physics,
				body = LabCharacter.new(character),
				reduced = false,
			}
			watch(session)
			task.spawn(addDummy, session)
			player:SetAttribute("InPhysicsLab", true)
			task.delay(0.25, guard, session)
		elseif not session or session.player ~= player or character ~= session.character then
			return
		elseif action == "Ciudad" then
			close(player, true)
			return
		elseif action == "Personaje" then
			session.body.recover()
			session.motion = not session.motion
			player:SetAttribute("LabMotion", session.motion)
			return
		elseif action == "Caída" then
			session.body.recover()
			session.high = not session.high
			move(character, origin * CFrame.new(15, if session.high then 15 else 32, 730))
			return
		elseif action == "Impacto" then
			session.body.recover()
			move(character, origin * CFrame.new(23, 4, 730))
			local box = session.box
			box.CFrame = origin * CFrame.new(23, 1.55, 714)
			box.AssemblyLinearVelocity = Vector3.zero
			box.AssemblyAngularVelocity = Vector3.zero
			box:ApplyImpulse(Vector3.zAxis * Core.impulse(box.AssemblyMass, 64))
			return
		elseif action == "Motor" then
			session.engine = Engines.nextId(session.engine)
		elseif action == "Otro" then
			session.index += 1
		elseif action == "Potencia" then
			session.reduced = not session.reduced
		elseif action ~= "Reiniciar" then
			return
		end

		if session.car then
			session.car:Destroy()
			session.car = nil
		end
		session.body.recover()
		resetTargets(session)
		player:SetAttribute("LabEngine", session.engine)
		move(character, origin * CFrame.new(10, 5, 730))
		if session.index > #Cars.MENU then
			session.index = 1
		end
		local id = Cars.MENU[session.index]
		if not id then
			player:SetAttribute("LabCar", "Cargando · Reiniciar")
			return
		end
		local car = service.makeCar(id, origin * CFrame.new(0, 4, 730), player, session.engine)
		session.car = car
		local ownerSession = session
		car.DriveSeat:GetPropertyChangedSignal("Occupant"):Connect(function()
			syncDummy(ownerSession)
		end)
		syncDummy(session)
		session.hitVelocity = nil
		car:SetAttribute("LabVehicle", true)
		for _, seat in car:GetDescendants() do
			if seat:IsA("Seat") or seat:IsA("VehicleSeat") then
				seat:GetPropertyChangedSignal("Occupant"):Connect(function()
					local passenger = seat.Occupant
					if passenger and passenger.Parent ~= character then
						passenger.Sit = false
					end
				end)
			end
		end
		local current = session
		local chassis = car.PrimaryPart
		chassis.Touched:Connect(function(part)
			if session ~= current or current.car ~= car then
				return
			end
			if current.dummy and part:IsDescendantOf(current.dummy) then
				current.target.impact(chassis, current.hitVelocity)
			elseif current.motion and part:IsDescendantOf(character) then
				current.body.impact(chassis)
			end
		end)
		car:SetAttribute("LabReducedPower", session.reduced)
		player:SetAttribute("LabCar", id .. (if session.reduced then " · 80%" else " · 100%"))
	end
end

local function start()
	if not ENABLED then
		return
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = "PhysicsLab"
	local last = {}
	local function trackPlayer(player)
		player.CharacterRemoving:Connect(function(character)
			if session and session.character == character then
				close(player, false)
			end
		end)
	end
	Players.PlayerAdded:Connect(trackPlayer)
	for _, player in Players:GetPlayers() do
		trackPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		close(player, false)
		last[player] = nil
	end)

	remote.OnServerEvent:Connect(makeHandler(remote, last))
	remote.Parent = storage
end
return { start = start, build = build, makeHandler = makeHandler }
