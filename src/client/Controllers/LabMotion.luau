-- Después de PlayerModule. Conserva el joystick, la cámara y WalkSpeed de SprintService.
local run = game:GetService("RunService")
local materials = require(game:GetService("ReplicatedStorage").Shared.Physics.Materials)
local function bind(player)
	local key = "LabMotion"
	local restore
	local function refresh()
		if restore and restore.Parent and restore:GetState() == Enum.HumanoidStateType.Physics then
			restore:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
		restore = nil
		run:UnbindFromRenderStep(key)
		if not player:GetAttribute("InPhysicsLab") or not player:GetAttribute("LabMotion") then
			return
		end
		local velocity = Vector3.zero
		local params = RaycastParams.new()
		params.RespectCanCollide = true
		local fallen = false
		run:BindToRenderStep(key, Enum.RenderPriority.Input.Value + 1, function(dt)
			local character = player.Character
			local h = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not root or not h or h.Health <= 0 or h.SeatPart then
				velocity = Vector3.zero
				return
			end
			if character:GetAttribute("LabFallen") then
				if not fallen then
					h:ChangeState(Enum.HumanoidStateType.Physics)
				end
				restore = h
				fallen = true
				velocity = Vector3.zero
				return
			elseif fallen then
				restore = nil
				fallen = false
				h:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
			local direction = h.MoveDirection
			params.FilterDescendantsInstances = { character }
			local hit = workspace:Raycast(root.Position, -Vector3.yAxis * 4.6, params)
			local traction = 0.18
			if hit then
				local surface = materials.resolve(hit.Material.Name)
				traction = if surface then surface.grip else 1
				local uphill = math.max(0, -direction:Dot(hit.Normal))
				direction *= 1 - 0.55 * uphill
			end
			local rate = if direction.Magnitude < 0.01 then 9 elseif velocity:Dot(direction) < 0 then 5 else 7
			velocity = velocity:Lerp(direction, 1 - math.exp(-rate * traction * dt))
			if velocity.Magnitude < 0.01 then
				velocity = Vector3.zero
			end
			h:Move(velocity, false)
		end)
	end
	player:GetAttributeChangedSignal("InPhysicsLab"):Connect(refresh)
	player:GetAttributeChangedSignal("LabMotion"):Connect(refresh)
	refresh()
end
return { bind = bind }
