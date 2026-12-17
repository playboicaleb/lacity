--!strict
-- Manejo arcade del coche cuando vas en su asiento (DriveSeat). El VehicleSeat ya traduce el
-- joystick del móvil, el teclado y el mando a ThrottleFloat/SteerFloat; aquí se convierten en
-- velocidad (LinearVelocity) y orientación pegada al suelo (AlignOrientation).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Shared = game:GetService("ReplicatedStorage").Shared

local Damage = require(Shared.VehicleDamage)
local Cars = require(Shared.Config.Cars)

local player = Players.LocalPlayer

local VehicleController = {}

local BRAKE = 160 -- frenada (studs/s²)
local ROLL = 14 -- pérdida de velocidad sin acelerar
local REVERSE_TOP = 35

local function drive(seat: VehicleSeat)
	local model = seat.Parent :: Model
	-- coche arcade propio: empuja la pieza Chassis; coche A-Chassis: empuja el asiento
	local chassis = (model:FindFirstChild("Chassis") or seat) :: BasePart
	local move = chassis:FindFirstChild("Move") :: LinearVelocity
	local align = chassis:FindFirstChild("Upright") :: AlignOrientation
	local engine = model:GetAttribute("PhysicsEngine")
	local ray = engine == "raycer" or engine == "open-tire"
	if not ray and not (move and align) then
		return
	end
	local spec = Cars.MODELS[model:GetAttribute("CarModel") :: string] or Cars.MODELS[Cars.STARTER]

	-- traductor del A-Chassis: fuera su interfaz (relojes, radar, botones y su script de manejo),
	-- ruedas libres que ruedan solas y fuerza según el peso real del coche
	local hinges: { HingeConstraint } = {}
	if model:GetAttribute("SeatDriven") then
		for _, d in model:GetDescendants() do
			if d:IsA("HingeConstraint") and d.ActuatorType ~= Enum.ActuatorType.Servo then
				table.insert(hinges, d)
			end
		end
		local mass = chassis.AssemblyMass
		move.MaxForce = math.max(4e5, mass * 220)
		align.MaxTorque = math.max(4e6, mass * 4000)
	end

	local look = chassis.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local speed = 0
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model, player.Character :: Instance }

	local center = seat:GetAttribute("GripCenter")
	local left = seat:FindFirstChild("LeftGrip") :: Attachment?
	local rightGrip = seat:FindFirstChild("RightGrip") :: Attachment?
	local wheel = chassis:FindFirstChild("Steering") :: Motor6D?
	local turn = 0
	local step = if ray then require(Shared.Physics.Raycer).new(chassis, spec, player.Character) else nil
	local connection
	local signal = if ray then RunService.PreSimulation else RunService.Heartbeat
	connection = signal:Connect(function(dt)
		if not model.Parent or not seat.Occupant or seat.Occupant.Parent ~= player.Character then
			if ray and model.Parent then
				for _, item in chassis:GetChildren() do
					if item:IsA("Motor6D") then
						item:SetAttribute("LabTravel", nil)
					end
				end
			end
			connection:Disconnect()
			return
		end
		for _, hinge in hinges do
			hinge.ActuatorType = Enum.ActuatorType.None
		end
		local throttle, steer = seat.ThrottleFloat, seat.SteerFloat
		if center and left and rightGrip then
			turn += (-steer * 1.05 - turn) * (1 - math.exp(-12 * dt))
			local rot = CFrame.Angles(0, 0, turn)
			if wheel then
				wheel.Transform = rot
			end
			left.Position = center + rot:VectorToWorldSpace(Vector3.new(-0.72, 0.16, 0))
			rightGrip.Position = center + rot:VectorToWorldSpace(Vector3.new(0.72, 0.16, 0))
		end

		-- velocidad real hacia delante: si chocamos con algo, se pierde
		local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
		local actual = chassis.AssemblyLinearVelocity:Dot(forward)
		if math.abs(actual) < math.abs(speed) - 25 then
			speed = actual
		end

		local power, limit = Damage.performance(model:GetAttribute("Integrity") or 100)
		if model:GetAttribute("LabReducedPower") then
			power *= 0.8
		end
		if step then
			step(dt, throttle, steer, power, limit)
			return
		end
		local top = spec.top * limit
		if speed > top then
			speed = math.max(top, speed - BRAKE * dt)
		elseif throttle > 0 then
			if speed < 0 then
				speed = math.min(0, speed + BRAKE * dt)
			else
				speed = math.min(top, speed + spec.acc * power * throttle * dt * (1 - speed / (top * 1.15)))
			end
		elseif throttle < 0 then
			if speed > 0 then
				speed = math.max(0, speed - BRAKE * dt)
			else
				speed = math.max(-REVERSE_TOP, speed - spec.acc * power * 0.6 * dt)
			end
		else
			speed -= math.sign(speed) * math.min(math.abs(speed), ROLL * dt)
		end

		-- giro: más suave a alta velocidad, invertido marcha atrás
		local grip = math.clamp(math.abs(speed) / 25, 0, 1)
			* (1 - (spec.fade or 0.35) * math.clamp(math.abs(speed) / spec.top, 0, 1))
		yaw -= steer * spec.turn * grip * math.sign(speed) * dt
		forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
		move.PlaneVelocity = Vector2.new(forward.X * speed, forward.Z * speed)

		-- orientación: sigue la pendiente del suelo
		local up = Vector3.yAxis
		local hit = workspace:Raycast(chassis.Position, Vector3.new(0, -20, 0), params)
		if hit then
			up = hit.Normal
		end
		local f = (forward - up * forward:Dot(up)).Unit
		local right = f:Cross(up)
		align.CFrame = CFrame.fromMatrix(Vector3.zero, right, up)
	end)
end

-- El A-Chassis esconde el joystick y el botón de saltar (para poner sus propios botones) y eso
-- se queda aunque su interfaz se borre o te reinicies. Aquí se devuelven siempre.
local function keepControls()
	local playerModule = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 20)
	local controls = nil
	if playerModule then
		local ok, module = pcall(require, playerModule)
		if ok then
			controls = (module :: any):GetControls()
		end
	end
	while true do
		if UserInputService.ModalEnabled then
			UserInputService.ModalEnabled = false
		end
		if not GuiService.TouchControlsEnabled then
			GuiService.TouchControlsEnabled = true
		end
		if controls then
			local active = controls:GetActiveController()
			if not active or not active.enabled then
				pcall(function()
					controls:Enable(true)
				end)
			end
		end
		task.wait(0.5)
	end
end

-- El pack de arena se inserta durante la construcción del mapa.
local function preloadSurfaces()
	local materials = game:GetService("MaterialService")
	local provider = game:GetService("ContentProvider")
	local function preload(item: Instance)
		if item:IsA("MaterialVariant") and (item.Name == "Sand 1" or item.Name:match("^LaCity Asphalt")) then
			task.spawn(function()
				local maps = {}
				for _, id in { item.ColorMap, item.NormalMap, item.RoughnessMap } do
					if id ~= "" then
						table.insert(maps, id)
					end
				end
				if #maps > 0 then
					local ok, err = pcall(function()
						provider:PreloadAsync(maps)
					end)
					if not ok then
						warn("[Superficies]", item.Name, err)
					end
				end
			end)
		end
	end
	materials.DescendantAdded:Connect(preload)
	for _, item in materials:GetDescendants() do
		preload(item)
	end
end

function VehicleController.start()
	require(script.Parent.WheelView).start()
	if RunService:IsStudio() then
		require(script.Parent.Workshop).start()
	end
	preloadSurfaces()
	task.spawn(keepControls)
	-- la interfaz del A-Chassis (relojes, radar, botones y su script de manejo) se borra al llegar
	local playerGui = player:WaitForChild("PlayerGui")
	local function strip(gui: Instance)
		if gui:IsA("ScreenGui") and gui.Name:find("A%-Chassis") then
			gui:Destroy()
		end
	end
	for _, gui in playerGui:GetChildren() do
		strip(gui)
	end
	playerGui.ChildAdded:Connect(strip)
	local function watch(character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Seated:Connect(function(active, seatPart)
			if
				active
				and seatPart
				and seatPart:IsA("VehicleSeat")
				and seatPart.Name == "DriveSeat"
				and seatPart.Parent
				and seatPart.Parent:GetAttribute("ArcadeCar")
			then
				drive(seatPart)
			end
		end)
	end
	player.CharacterAdded:Connect(watch)
	if player.Character then
		task.spawn(watch, player.Character)
	end
end

return VehicleController
