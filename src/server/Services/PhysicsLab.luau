-- Activar únicamente en una compilación privada autorizada.
local ENABLED = false
local Players = game:GetService("Players")
local storage = game:GetService("ReplicatedStorage")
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
	end
	block(Vector3.new(120, 2, 1600), 0, -1, 0)
	for _, sign in { -1, 1 } do
		block(Vector3.new(2, 18, 1600), sign * 59, 9, 0)
		block(Vector3.new(120, 18, 2), 0, 9, sign * 799)
	end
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

local function close(player, restore)
	if not session or session.player ~= player then
		return
	end
	local old = session
	session = nil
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
		current.player:SetAttribute("LabCar", "Reiniciar")
	end
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if other ~= current.player and character and not outside(character:GetPivot().Position) then
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid and not humanoid.SeatPart then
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

local function start()
	if not ENABLED then
		return
	end
	local Cars = require(storage.Shared.Config.Cars)
	local Materials = require(storage.Shared.Physics.Materials)
	local service = require(script.Parent.VehicleService)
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

	remote.OnServerEvent:Connect(function(player, action)
		if player:GetAttribute("SkyDev") ~= true then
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
		if humanoid.SeatPart or humanoid.Sit then
			remote:FireClient(player, "Baja del coche")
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
				reduced = false,
			}
			player:SetAttribute("InPhysicsLab", true)
			task.delay(0.25, guard, session)
		elseif not session or session.player ~= player or character ~= session.character then
			return
		elseif action == "Ciudad" then
			close(player, true)
			return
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
		move(character, origin * CFrame.new(10, 5, 730))
		if session.index > #Cars.MENU then
			session.index = 1
		end
		local id = Cars.MENU[session.index]
		if not id then
			player:SetAttribute("LabCar", "Cargando · Reiniciar")
			return
		end
		local car = service.makeCar(id, origin * CFrame.new(0, 4, 730), player, "arcade-v1")
		session.car = car
		car:SetAttribute("LabReducedPower", session.reduced)
		player:SetAttribute("LabCar", id .. (if session.reduced then " · 80%" else " · 100%"))
	end)
	remote.Parent = storage
end
return { start = start }
