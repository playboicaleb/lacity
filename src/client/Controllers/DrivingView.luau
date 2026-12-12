--!strict
-- Encuadre inicial sobre el asiento. El módulo de cámara nativo conserva la órbita,
-- el zoom táctil, las colisiones y el control con mando.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local DrivingView = {}
local settings = require(game:GetService("ReplicatedStorage").Shared.Config.Movement).Driving
local DISTANCE, RISE = settings.Distance, settings.Rise
local FOV, EXTRA, FULL_SPEED = settings.Fov, settings.ExtraFov, settings.FullSpeed
local BINDING = "LaCityDrivingView"

local function setDistance(distance: number, minimum: number, maximum: number)
	player.CameraMaxZoomDistance = math.max(player.CameraMaxZoomDistance, distance)
	player.CameraMinZoomDistance = distance
	player.CameraMaxZoomDistance = distance
	player.CameraMinZoomDistance = minimum
	player.CameraMaxZoomDistance = maximum
end

function DrivingView.start()
	local active: VehicleSeat? = nil
	local camera: Camera? = nil
	local savedFov = FOV
	local savedMin, savedMax = 0, 0
	local savedDistance = DISTANCE
	local previous: Instance? = nil
	local driver: Humanoid? = nil

	local function release()
		local old = camera
		if old then
			old.FieldOfView = savedFov
			if old.CameraSubject == active then
				local subject = previous
				if not subject or not subject.Parent or subject == active then
					subject = driver
				end
				if subject and subject.Parent then
					old.CameraSubject = subject
				end
			end
			setDistance(savedDistance, savedMin, savedMax)
		end
		active, camera, previous, driver = nil, nil, nil, nil
	end

	local function update(dt: number)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		local view = workspace.CurrentCamera
		if
			not humanoid
			or humanoid.Health <= 0
			or not seat
			or not seat:IsA("VehicleSeat")
			or seat.Name ~= "DriveSeat"
			or not seat.Parent
			or not seat.Parent:GetAttribute("ArcadeCar")
			or not view
			or view.CameraType ~= Enum.CameraType.Custom
		then
			if active then
				release()
			end
			return
		end
		if active ~= seat or camera ~= view then
			release()
			active, camera, driver = seat, view, humanoid
			previous = view.CameraSubject
			savedFov = view.FieldOfView
			savedMin, savedMax = player.CameraMinZoomDistance, player.CameraMaxZoomDistance
			-- Fijar la distancia de entrada una sola vez, sin bloquear la órbita.
			savedDistance =
				math.clamp((view.Focus.Position - view.CFrame.Position).Magnitude, savedMin, savedMax)
			setDistance(DISTANCE, math.min(savedMin, DISTANCE), math.max(savedMax, DISTANCE))
			view.CameraSubject = seat
			local look = seat.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.01 then
				local focus = seat.Position + Vector3.yAxis * 2
				view.CFrame = CFrame.lookAt(
					focus - flat.Unit * math.sqrt(DISTANCE ^ 2 - RISE ^ 2) + Vector3.yAxis * RISE,
					focus
				)
			end
		end
		local velocity = seat.AssemblyLinearVelocity
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		local target = FOV + EXTRA * math.clamp(speed / FULL_SPEED, 0, 1)
		view.FieldOfView += (target - view.FieldOfView) * (1 - math.exp(-5 * dt))
	end
	RunService:BindToRenderStep(BINDING, Enum.RenderPriority.Camera.Value - 1, update)
	player.CharacterRemoving:Connect(release)
end
return DrivingView
