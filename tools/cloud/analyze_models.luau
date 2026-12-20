-- Coche de morro (se vuelca solo) y animación de levantarse del ragdoll (R15).
local RS = game:GetService("ReplicatedStorage")
local services = game:GetService("ServerScriptService").Server.Services
local base = Vector3.new(6000, 1500, 6000)
local plate = Instance.new("Part")
plate.Anchored = true
plate.Size = Vector3.new(400, 2, 400)
plate.Position = base
plate.Material = Enum.Material.Concrete
plate.Parent = workspace
task.wait(0.5)
do
	local probe = Instance.new("Part")
	probe.Position = base + Vector3.new(0, 50, 150)
	probe.Parent = workspace
	local y = probe.Position.Y
	task.wait(1)
	print("[Física] caída libre en 1 s:", y - probe.Position.Y, "studs")
end

do
	local VehicleService = require(services.VehicleService)
	local Cars = require(RS.Shared.Config.Cars)
	local Raycer = require(RS.Shared.Physics.Raycer)
	local ok, err = pcall(function()
		require(services.CarSkins).load()
		require(services.CarSkins).wait("V001", 40)
	end)
	print("[Coche] skins", ok, err)
	for _, run in
		{ { name = "sin conductor", drive = false }, { name = "con conductor y acelerando", drive = true } }
	do
		local ok2, car = pcall(
			VehicleService.makeCar,
			"V001",
			CFrame.new(base + Vector3.new(run.drive and 60 or -60, 30, 0))
		)
		if not ok2 then
			print("[Coche] makeCar falla", car)
			break
		end
		car.Parent = workspace
		local chassis = car.PrimaryPart
		-- de morro, apoyado sobre la placa y con algo de avance
		local h = chassis.Size.Z / 2
		car:PivotTo(
			CFrame.lookAt(chassis.Position, chassis.Position - Vector3.yAxis, Vector3.zAxis)
				+ Vector3.yAxis * (base.Y + 1 + h + 0.1 - chassis.Position.Y)
		)
		chassis.AssemblyLinearVelocity = Vector3.new(0, 0, -15)
		local spec = Cars.MODELS[car:GetAttribute("CarModel")] or Cars.MODELS[Cars.STARTER]
		local step, cleanup
		local conn
		if run.drive then
			step, cleanup = Raycer.new(chassis, spec, nil)
			conn = game:GetService("RunService").PreSimulation:Connect(function(dt)
				step(dt, 1, 0, 1, 1, false, 0)
			end)
		end
		if run.drive then
			conn:Disconnect()
			for _ = 1, 30 do
				step(1 / 60, 1, 0, 1, 1, false, 0)
			end
			print(
				"[Coche] tras 30 pasos de Raycer: giro",
				chassis.AssemblyAngularVelocity,
				"vel",
				chassis.AssemblyLinearVelocity
			)
			conn = game:GetService("RunService").PreSimulation:Connect(function(dt)
				step(dt, 1, 0, 1, 1, false, 0)
			end)
		end
		local t0 = os.clock()
		local tipped
		for i = 1, 24 do
			task.wait(0.25)
			local look = chassis.CFrame.LookVector.Y
			if not tipped and math.abs(look) < 0.5 then
				tipped = os.clock() - t0
			end
			if i % 4 == 0 then
				print(
					string.format(
						"[Coche] %s t=%.1f lookY=%.2f upY=%.2f vel=%.1f",
						run.name,
						os.clock() - t0,
						look,
						chassis.CFrame.UpVector.Y,
						chassis.AssemblyLinearVelocity.Magnitude
					)
				)
			end
		end
		print("[Coche]", run.name, "volcado tras", tipped or "NUNCA")
		if conn then
			conn:Disconnect()
			cleanup()
		end
		car:Destroy()
	end
end

do
	local Players = game:GetService("Players")
	local R15Body = require(services.R15Body)
	local ok, dummy = pcall(function()
		return Players:CreateHumanoidModelFromDescription(
			Instance.new("HumanoidDescription"),
			Enum.HumanoidRigType.R15
		)
	end)
	print("[Ragdoll] muñeco", ok, ok and "" or dummy)
	if ok then
		dummy.Parent = workspace
		dummy:PivotTo(CFrame.new(base + Vector3.new(0, 5, 80)))
		task.wait(1)
		local kinds = {}
		for _, j in dummy:GetDescendants() do
			if j:IsA("Motor6D") or j:IsA("AnimationConstraint") then
				kinds[j.ClassName] = (kinds[j.ClassName] or 0) + 1
				if j.Name == "Root" or j.Name == "LeftHip" then
					print("[Ragdoll] articulación", j.Name, j.ClassName, j.Parent.Name)
				end
			end
		end
		for k, n in kinds do
			print("[Ragdoll] tipo de articulaciones", k, n)
		end
		print(
			"[Ragdoll] AvatarJointUpgrade",
			pcall(function()
				return (workspace :: any).AvatarJointUpgrade
			end)
		)
		local root = dummy.HumanoidRootPart
		local body = R15Body.new(dummy, true)
		print("[Ragdoll] fall", body.fall(1))
		root:ApplyImpulse(Vector3.new(0, 0, -25) * root.AssemblyMass)
		-- sin física en esta sesión: tumbarlo boca abajo a mano
		dummy:PivotTo(CFrame.new(base + Vector3.new(0, 1.6, 80)) * CFrame.Angles(math.rad(-90), 0, 0))
		local seen = {}
		for i = 1, 30 do
			task.wait(0.2)
			local s = string.format(
				"fallen=%s getup=%s cf=%s tag=%s anchored=%s rootKin=%s torsoUpY=%.2f rootUpY=%.2f",
				tostring(dummy:GetAttribute("R15Fallen")),
				tostring(dummy:GetAttribute("R15GetUp")),
				typeof(dummy:GetAttribute("R15GetUpCF")),
				tostring(dummy:HasTag("LaCityGetUp")),
				tostring(root.Anchored),
				tostring(dummy.LowerTorso:FindFirstChild("Root") and dummy.LowerTorso.Root.IsKinematic),
				dummy.UpperTorso.CFrame.UpVector.Y,
				root.CFrame.UpVector.Y
			)
			if not seen[s:sub(1, 60)] then
				seen[s:sub(1, 60)] = true
				print(string.format("[Ragdoll] t=%.1f %s", i * 0.2, s))
			end
		end
		body.destroy()
	end
end
print("[Fin]")
