--!strict
local collection = game:GetService("CollectionService")
local run = game:GetService("RunService")
local WheelView = {}
function WheelView.start()
	local angles: { [Motor6D]: number } = {}
	local function add(item: Instance)
		if item:IsA("Motor6D") then
			angles[item] = 0
		end
	end
	collection:GetInstanceAddedSignal("LaCityWheel"):Connect(add)
	collection:GetInstanceRemovedSignal("LaCityWheel"):Connect(function(item)
		if item:IsA("Motor6D") then
			angles[item] = nil
		end
	end)
	for _, item in collection:GetTagged("LaCityWheel") do
		add(item)
	end
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	run.PreSimulation:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		for joint, angle in angles do
			local chassis = joint.Part0
			if not chassis or not chassis.Parent or not joint.Part1 then
				continue
			end
			local pose = chassis.CFrame
			local distance = (pose.Position - camera.CFrame.Position).Magnitude
			if distance > 200 then
				continue
			end
			local radius = math.max(0.1, joint:GetAttribute("Radius") or 1)
			local speed = chassis.AssemblyLinearVelocity:Dot(pose.LookVector)
			angle = (angle - speed * math.min(dt, 0.075) / radius) % (2 * math.pi)
			angles[joint] = angle
			local steering = 0
			if joint.Name == "WheelFL" or joint.Name == "WheelFR" then
				steering = math.clamp(
					chassis.AssemblyAngularVelocity:Dot(pose.UpVector) * 8 / math.max(8, math.abs(speed)),
					-0.55,
					0.55
				) * math.sign(speed)
			end
			local offset = 0
			local travel = joint:GetAttribute("LabTravel")
			if travel then
				offset = travel
			elseif distance < 65 then
				params.FilterDescendantsInstances = { chassis.Parent }
				local center = pose:PointToWorldSpace(joint.C0.Position)
				local hit =
					workspace:Raycast(center + pose.UpVector * 0.4, -pose.UpVector * (radius + 0.75), params)
				if hit then
					offset = math.clamp(radius + 0.4 - hit.Distance, -0.24, 0.24)
				end
			end
			joint.Transform = CFrame.new(0, offset, 0)
				* CFrame.Angles(0, steering, 0)
				* CFrame.Angles(angle, 0, 0)
		end
	end)
end
return WheelView
