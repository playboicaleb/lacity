--!strict
local players = game:GetService("Players")
local run = game:GetService("RunService")
local damage = require(game:GetService("ReplicatedStorage").Shared.VehicleDamage)
local workshop = require(script.Parent.WorkshopBody)
local CityRagdoll = require(script.Parent.CityRagdoll)
local Impact = {}

function Impact.attach(model: Model, chassis: BasePart, seat: VehicleSeat, top: number)
	model:SetAttribute("Integrity", 100)
	local vent = Instance.new("Attachment")
	vent.Name = "DamageVent"
	vent.Position = Vector3.new(0, chassis.Size.Y / 2, -chassis.Size.Z * 0.35)
	vent.Parent = chassis
	local smoke = Instance.new("Smoke")
	smoke.Enabled = false
	smoke.Size = 1.2
	smoke.Opacity = 0.22
	smoke.RiseVelocity = 4
	smoke.Parent = vent

	local params = RaycastParams.new()
	params.RespectCanCollide = true
	local connection: RBXScriptConnection? = nil
	local cooldown = 0
	local previous = Vector3.zero
	chassis.Touched:Connect(function(part)
		if
			seat.Occupant
			and not model:GetAttribute("LabVehicle")
			and part.Parent
			and part.Parent:IsA("Model")
			and part.Parent:FindFirstChildOfClass("Humanoid")
		then
			CityRagdoll.hit(
				players:GetPlayerFromCharacter(part.Parent),
				chassis,
				seat.Occupant,
				previous,
				top
			)
		end
	end)
	local function stop()
		if connection then
			connection:Disconnect()
			connection = nil
		end
	end
	model.Destroying:Connect(stop)
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		stop()
		local driver = seat.Occupant
		if not driver or not driver.Parent then
			return
		end
		params.FilterDescendantsInstances = { model, driver.Parent }
		previous = Vector3.zero
		local lastPose = chassis.CFrame
		local lastTime = os.clock()
		connection = run.Heartbeat:Connect(function()
			local now = os.clock()
			local v = chassis.AssemblyLinearVelocity
			local pose = chassis.CFrame
			local before, origin, elapsed = previous, lastPose, now - lastTime
			previous, lastPose, lastTime = v, pose, now
			local delta = before - v
			local health = model:GetAttribute("Integrity") :: number
			if
				health <= 0
				or now < cooldown
				or elapsed > 0.25
				or before.Magnitude > top * 1.6
				or delta.Magnitude < 48
				or before.Magnitude < 48
			then
				return
			end
			-- Solo consultar geometría al perder velocidad. Recortar el fondo para excluir el pavimento.
			local size = chassis.Size - Vector3.new(0.4, 0.8, 0.4)
			local reach = math.min(18, (origin.Position - pose.Position).Magnitude + 1.5)
			local hit = workspace:Blockcast(origin, size, before.Unit * reach, params)
			if not hit or math.abs(hit.Normal.Y) > 0.55 then
				return
			end
			local other = hit.Instance
			local parent = other:FindFirstAncestorOfClass("Model")
			if parent and parent:FindFirstChildOfClass("Humanoid") then
				return
			end
			local relative = before - other.AssemblyLinearVelocity
			local loss = damage.loss(-relative:Dot(hit.Normal), -delta:Dot(hit.Normal))
			if loss == 0 then
				return
			end
			cooldown = now + 0.75
			local n = origin:VectorToObjectSpace(hit.Normal)
			local zone = if math.abs(n.Z) > math.abs(n.X)
				then (if n.Z > 0 then "Front" else "Rear")
				else (if n.X > 0 then "Left" else "Right")
			local key = "Damage" .. zone
			model:SetAttribute(key, math.min(100, (model:GetAttribute(key) or 0) + loss))
			health = math.max(0, health - loss)
			model:SetAttribute("Integrity", health)
			smoke.Enabled = health < 40
			workshop.shed(model, chassis, zone, model:GetAttribute(key))
		end)
	end)
end
return Impact
