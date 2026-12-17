-- Solo el servidor decide qué coche puede volver a colocarse y dónde.
local Players = game:GetService("Players")
local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
local Recovery = {}
local sessions = {}
local last = {}

local function slow(p)
	return p.AssemblyLinearVelocity.Magnitude < 2 and p.AssemblyAngularVelocity.Magnitude < 0.6
end

local function query(car, character)
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = { car, character }
	return params
end

-- Un acelerador mantenido por sí solo no demuestra que el coche esté atrapado.
local function obstructed(car, character)
	local p = car.PrimaryPart
	local params = query(car, character)
	local half = p.Size / 2
	local missing = 0
	for _, sign in { -1, 1 } do
		local reach = p.CFrame.LookVector * (half.Z + 0.8) * sign
		for _, side in { -1, 1 } do
			local from = p.CFrame * Vector3.new(side * half.X * 0.87, 0, 0)
			local hit = workspace:Raycast(from, reach, params)
			if hit and math.abs(hit.Normal.Y) < 0.65 then
				return true
			end
			local mount = from + p.CFrame.LookVector * (half.Z * 0.66 * sign)
			if not workspace:Raycast(mount, -Vector3.yAxis * (half.Y + 2.25), params) then
				missing += 1
			end
		end
	end
	return missing >= 2
end

local function eligible(player, state)
	local car = state.car
	local p = car.PrimaryPart
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local h = character and character:FindFirstChildOfClass("Humanoid")
	if
		not p
		or not car:IsDescendantOf(workspace)
		or car:GetAttribute("Flooded")
		or not root
		or not h
		or h.Health <= 0
		or h.Sit
		or h.SeatPart
		or car:GetAttribute("OwnerUserId") ~= player.UserId
		or (car:GetAttribute("LabVehicle") == true) ~= (player:GetAttribute("InPhysicsLab") == true)
		or (root.Position - p.Position).Magnitude > 30
		or not slow(p)
	then
		return false
	end
	if p.CFrame.UpVector.Y > 0.4 and not (state.stuck and obstructed(car, character)) then
		return false
	end
	for _, seat in car:GetDescendants() do
		if (seat:IsA("Seat") or seat:IsA("VehicleSeat")) and seat.Occupant then
			return false
		end
	end
	return true
end

local function destination(car, character)
	local p = car.PrimaryPart
	local look = p.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.1 then
		look = Vector3.zAxis
	end
	local base = CFrame.lookAt(p.Position, p.Position + look)
	local params = query(car, character)
	local overlap = OverlapParams.new()
	overlap.FilterDescendantsInstances = { car }
	local half = p.Size / 2
	local function candidate(center)
		local low, high = math.huge, -math.huge
		for _, v in
			{
				Vector3.zero,
				Vector3.new(-1, 0, -1),
				Vector3.new(1, 0, -1),
				Vector3.new(-1, 0, 1),
				Vector3.new(1, 0, 1),
			}
		do
			local hit =
				workspace:Raycast(center * (v * half * 0.87) + Vector3.yAxis * 3, -Vector3.yAxis * 11, params)
			if
				not hit
				or not hit.Instance.Anchored
				or hit.Normal.Y < 0.88
				or hit.Material == Enum.Material.Water
			then
				return nil
			end
			low = math.min(low, hit.Position.Y)
			high = math.max(high, hit.Position.Y)
		end
		if high - low > 2 or high > p.Position.Y + 0.8 then
			return nil
		end
		local cf = center
			+ Vector3.yAxis
				* (high + half.Y + (p:GetAttribute("RideClearance") or 0) + 0.3 - center.Position.Y)
		local volume = cf + Vector3.yAxis * 2
		local size = p.Size + Vector3.new(1, 4, 1)
		for _, part in workspace:GetPartBoundsInBox(volume, size, overlap) do
			if
				part.CanCollide
				or part:IsDescendantOf(character)
				or (part.Parent and part.Parent:FindFirstChildOfClass("Humanoid"))
			then
				return nil
			end
		end
		return cf
	end
	for _, offset in
		{
			Vector3.zero,
			Vector3.zAxis * 5,
			-Vector3.zAxis * 5,
			Vector3.xAxis * (p.Size.X + 2),
			-Vector3.xAxis * (p.Size.X + 2),
		}
	do
		local cf = candidate(base * CFrame.new(offset))
		if cf then
			return cf
		end
	end
	return nil
end

local function clear(player)
	sessions[player] = nil
	player:SetAttribute("CanRecoverCar", nil)
end

function Recovery.watch(car, seat)
	local driver
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local old = driver
		local occupant = seat.Occupant
		driver = occupant and Players:GetPlayerFromCharacter(occupant.Parent)
		if old then
			local state = sessions[old]
			if state and state.car == car then
				state.exited = true
				state.stuck = os.clock() - state.lastStall < 3
				task.spawn(function()
					local timeout = os.clock() + 5
					while sessions[old] == state and car.Parent and old.Parent do
						task.wait(0.5)
						if sessions[old] ~= state then
							return
						end
						local allowed = eligible(old, state)
						if not allowed and (state.shown or os.clock() > timeout) then
							break
						end
						if allowed and not state.shown then
							state.shown = true
							old:SetAttribute("CanRecoverCar", true)
						end
					end
					if sessions[old] == state then
						clear(old)
					end
				end)
			end
		end
		if driver and car:GetAttribute("OwnerUserId") == driver.UserId then
			clear(driver)
			sessions[driver] = { car = car, lastStall = -math.huge }
		end
	end)
end

function Recovery.start()
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
		last[player] = nil
	end)
	Net.get("CarRecover").OnServerEvent:Connect(function(player, action)
		local state = sessions[player]
		local now = os.clock()
		if not state or now - (last[player] or -math.huge) < 0.4 then
			return
		end
		last[player] = now
		local car = state.car
		if action == "stall" and not state.exited and car.PrimaryPart and slow(car.PrimaryPart) then
			state.lastStall = now
		elseif action == "recover" and state.shown and eligible(player, state) then
			local cf = destination(car, player.Character)
			if not cf then
				Net.get("Notify"):FireClient(player, "Deja espacio libre junto al coche")
				return
			end
			clear(player)
			local chassis = car.PrimaryPart
			chassis.AssemblyLinearVelocity = Vector3.zero
			chassis.AssemblyAngularVelocity = Vector3.zero
			car:PivotTo(cf * chassis.CFrame:ToObjectSpace(car:GetPivot()))
		end
	end)
end
Recovery.eligible = eligible
Recovery.destination = destination
return Recovery
