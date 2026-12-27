--!strict
-- Vista de #44 sobre personajes y coches reales. El módulo nativo conserva
-- la órbita libre, el zoom y la detección de obstáculos en Seguimiento.
local player = game:GetService("Players").LocalPlayer
local input = game:GetService("UserInputService")
local gui = game:GetService("GuiService")
local actions = game:GetService("ContextActionService")
local movement = require(game:GetService("ReplicatedStorage").Shared.Config.Movement)
local views, chase = movement.Views, movement.Chase
local DrivingView = {}
local mobile = input.TouchEnabled and not input.KeyboardEnabled
local pov, style = 1, 1
local locked, returning, reset = false, false, true
local yaw, pitch, radius, last = 0, 0, 13, 0
local seat: BasePart? = nil
local owner: Humanoid? = nil
local camera: Camera? = nil
local originalMin, originalMax, originalFov = 0, 0, 0
local rotate, icon = true, true
local mouse = Enum.MouseBehavior.Default
local footStart = 0
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
local target = Instance.new("Part")
target.Name = "DrivingFocus"
target.Transparency = 1
target.Anchored = true
target.CanCollide = false
target.CanTouch = false
target.CanQuery = false
target.Size = Vector3.one * 0.1
local center = Vector3.zero
local groundOffset = 0
local followY: number? = nil
local reversing = false

local function zoom(low: number, high: number)
	if player.CameraMaxZoomDistance < low then
		player.CameraMaxZoomDistance = high
	end
	player.CameraMinZoomDistance = low
	player.CameraMaxZoomDistance = high
end

local function release(back: boolean)
	local h = owner
	if locked then
		input.MouseBehavior = mouse
		input.MouseIconEnabled = icon
		if h then
			h.AutoRotate = rotate
			h:SetAttribute("OrbitLocked", false)
		end
	end
	locked = false
	returning = back and seat ~= nil
	reset = true
	local c = camera
	if c and not returning then
		c.CameraType = Enum.CameraType.Custom
	end
end

local hidden: { [BasePart]: number } = {}
local hiddenCharacter: Model? = nil
local function cabin(character: Model?, eye: Vector3?)
	if hiddenCharacter ~= character then
		for part, value in hidden do
			if part.Parent then
				part.LocalTransparencyModifier = value
			end
		end
		table.clear(hidden)
		hiddenCharacter = character
		if character then
			for _, d in character:GetDescendants() do
				if d:IsA("BasePart") and not d:FindFirstAncestorOfClass("Tool") then
					hidden[d] = d.LocalTransparencyModifier
				end
			end
		end
	end
	for part, value in hidden do
		if part.Parent and eye then
			local localEye = part.CFrame:PointToObjectSpace(eye)
			local half = part.Size * 0.5
			local distance = (localEye - localEye:Max(-half):Min(half)).Magnitude
			part.LocalTransparencyModifier = if distance < 0.45 then 1 else value
		end
	end
end

local function clear()
	cabin(nil, nil)
	local h, c = owner, camera
	if not h then
		return
	end
	release(false)
	actions:UnbindAction("LaCityView")
	actions:UnbindAction("LaCityMode")
	target.Parent = nil
	h.CameraOffset = Vector3.zero
	if c then
		c.FieldOfView = originalFov
		if h.Parent then
			c.CameraSubject = h
		end
	end
	zoom(originalMin, originalMax)
	owner, camera, seat = nil, nil, nil
end

local pan, tilt = 0, 0
local axis = Vector2.zero
local function aim(dx: number, dy: number)
	pan = math.clamp(pan - dx, -math.pi, math.pi)
	tilt = math.clamp(tilt - dy, -1.15, 0.86)
	last = os.clock()
end

local function changeView(action: string, state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin and not input:GetFocusedTextBox() then
		release(false)
		if action == "LaCityView" then
			pov = pov % #views + 1
			pan, tilt = 0, 0
		else
			style = style % 2 + 1 -- «Fija» descartada por Caleb (2026-12-12)
		end
		actions:SetTitle("LaCityView", views[pov].name)
		actions:SetTitle("LaCityMode", ({ "Seguir", "Libre" })[style])
	end
	return Enum.ContextActionResult.Sink
end

-- Mirar atrás mientras se conduce (como en GTA: mantener C / R3; en móvil el botón «Atrás»).
local lookBack = false
local function backAction(_: string, state: Enum.UserInputState, inputObject: InputObject)
	-- En el móvil el botón alterna (se pulsa otra vez para volver); con teclado y mando se mantiene.
	local held = state == Enum.UserInputState.Begin
	if inputObject.UserInputType == Enum.UserInputType.Touch then
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Sink
		end
		held = not lookBack
	end
	if lookBack ~= held then
		lookBack = held
		reset = true
	end
	return Enum.ContextActionResult.Sink
end

local function enter(h: Humanoid, c: Camera, driver: BasePart?)
	release(false)
	seat = driver
	reversing = false
	pan, tilt = 0, 0
	lookBack = false
	followY = nil
	params.FilterDescendantsInstances = { h.Parent }
	if not driver then
		actions:UnbindAction("LaCityView")
		actions:UnbindAction("LaCityMode")
		actions:UnbindAction("LaCityBack")
		lookBack = false
		c.CameraSubject = h
		target.Parent = nil
		zoom(10, 10)
		footStart = os.clock()
		return
	end
	local model = driver.Parent :: Model
	params.FilterDescendantsInstances = { h.Parent, model }
	local chassis = model:FindFirstChild("Chassis")
	-- Centro longitudinal del chasis, independiente del desplazamiento del asiento.
	local box, size = model:GetBoundingBox()
	local origin = if chassis and chassis:IsA("BasePart") then chassis.Position else box.Position
	center = driver.CFrame:PointToObjectSpace(origin)
	groundOffset = if chassis and chassis:IsA("BasePart")
		then chassis.Size.Y / 2
		else origin.Y - box.Position.Y + size.Y / 2
	h.CameraOffset = Vector3.zero
	target.Parent = workspace
	actions:BindAction("LaCityView", changeView, true, Enum.KeyCode.V, Enum.KeyCode.DPadRight)
	actions:BindAction("LaCityMode", changeView, true, Enum.KeyCode.N) -- M abre el mapa
	actions:SetTitle("LaCityView", views[pov].name)
	actions:SetTitle("LaCityMode", ({ "Seguir", "Libre" })[style])
	actions:SetPosition("LaCityView", UDim2.new(1, -94, 0, 18))
	actions:SetPosition("LaCityMode", UDim2.new(1, -168, 0, 18))
	actions:BindAction("LaCityBack", backAction, true, Enum.KeyCode.C, Enum.KeyCode.ButtonR3)
	actions:SetTitle("LaCityBack", "Atrás")
	actions:SetPosition("LaCityBack", UDim2.new(1, -242, 0, 18))
end

local function place(c: Camera, p: Vector3, rot: CFrame, distance: number)
	local hit = workspace:Spherecast(p, 0.4, -rot.LookVector * distance, params)
	local length = if hit then math.max(0.5, hit.Distance - 0.2) else distance
	c.CFrame = CFrame.new(p) * rot * CFrame.new(0, 0, length)
	c.Focus = CFrame.new(p)
end

local function orbit(c: Camera, root: BasePart, p: Vector3, dt: number)
	input.MouseBehavior = Enum.MouseBehavior.LockCenter
	local delta = input:GetMouseDelta()
	yaw -= delta.X * 0.0038
	pitch = math.clamp(pitch - delta.Y * 0.0035, if seat then -0.94 else -1.2, if seat then 0.13 else 0.76)
	local spin = CFrame.Angles(0, yaw, 0)
	if not seat then
		root.CFrame = root.CFrame:Lerp(CFrame.new(root.Position) * spin, 1 - math.exp(-22 * dt))
		p = root.Position + Vector3.yAxis * 1.8 + spin.RightVector * 1.55
	end
	c.CameraType = Enum.CameraType.Scriptable
	place(c, p, spin * CFrame.Angles(pitch, 0, 0), radius)
end

-- Roblox lee CameraSubject en prioridad Camera. Preparar el foco antes y
-- reutilizar la misma pose al aplicar la órbita después de la cámara nativa.
local sampled: BasePart? = nil
local carBase = Vector3.zero
local front = Vector3.zero
local function sample(driver: BasePart, dt: number)
	local pose = driver.CFrame
	local pos = pose * center
	-- Referencia fija al chasis incluso al perder el suelo en una rampa.
	local y = pos.Y - groundOffset
	-- Filtrar solo los baches verticales, sin retrasar el avance del coche.
	local previous = followY
	if previous and not reset and pov ~= 4 and math.abs(previous - y) < 40 then
		local response = 12 + math.min(18, math.abs(driver.AssemblyLinearVelocity.Y) * 0.25)
		y = previous + (y - previous) * (1 - math.exp(-response * dt))
	end
	followY = y
	carBase = Vector3.new(pos.X, y, pos.Z)
	local look = pose.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.001 then
		return
	end
	front = flat.Unit
	target.Position = carBase
		+ front * (if pov == 4 then 35 else chase.ahead)
		+ Vector3.yAxis * (if pov == 4 then 2.35 else chase.height)
	sampled = driver
end

local function drive(c: Camera, driver: BasePart, root: BasePart, dt: number, manual: boolean)
	if sampled ~= driver then
		sample(driver, dt)
	end
	if sampled ~= driver then
		return
	end
	local p = target.Position
	local view = views[pov]
	-- Conservar la orientación elegida al maniobrar, incluso en paradas breves.
	-- La velocidad lateral y los baches no indican avance.
	local forwardSpeed = driver.AssemblyLinearVelocity:Dot(front)
	if forwardSpeed < -0.1 then
		reversing = true
	elseif forwardSpeed > 1 then
		reversing = false
	end
	if reversing then
		last = os.clock()
	end
	local marker = driver:FindFirstChild("DriverEye")
	if pov == 4 and marker and marker:IsA("Attachment") then
		if axis.Magnitude > 0.14 then
			aim(axis.X * dt * 3.4, -axis.Y * dt * 2.2)
		end
		if style == 1 and not reversing and not manual and not lookBack and os.clock() - last > 1.25 then
			local decay = math.exp(-5 * dt)
			pan *= decay
			tilt *= decay
		end
		local angle = if lookBack then math.pi else pan
		local shoulder = math.clamp((math.abs(angle) - 1.1) / 1.8, 0, 1)
		local eye = marker.WorldPosition
			+ driver.CFrame.RightVector * shoulder * (if driver.Name == "Passenger" then -1.08 else 1.08)
		c.CameraType = Enum.CameraType.Scriptable
		c.FieldOfView = view.fov + (if mobile then 5 else 0)
		cabin(player.Character, eye)
		c.CFrame = CFrame.new(eye)
			* driver.CFrame.Rotation
			* CFrame.Angles(0, angle, 0)
			* CFrame.Angles(tilt - 0.055, 0, 0)
		c.Focus = c.CFrame * CFrame.new(0, 0, -18)
		reset = false
		return
	end
	local extra = if mobile and pov ~= 4 then chase.mobileExtra else 0
	if lookBack then
		c.CameraType = Enum.CameraType.Scriptable
		c.FieldOfView = view.fov + (if mobile then 5 else 0)
		if pov == 4 then
			local eye = carBase + Vector3.yAxis * view.height - front * view.back
			c.CFrame = CFrame.lookAt(eye, eye - front * 35 - Vector3.yAxis * 2)
			c.Focus = c.CFrame
		else
			-- la misma vista de persecución, pero delante del coche mirando hacia atrás
			local focus = carBase - front * 2 + Vector3.yAxis * 4.8
			local eye = carBase + Vector3.yAxis * (view.height + extra) + front * (view.back + extra)
			place(c, focus, CFrame.lookAt(eye, focus).Rotation, (eye - focus).Magnitude)
		end
		return
	end
	local eye = carBase + Vector3.yAxis * (view.height + extra) - front * (view.back + extra)
	local desired = CFrame.lookAt(eye, p)
	local distance = (eye - p).Magnitude
	c.FieldOfView = view.fov + (if mobile then 5 else 0)
	if locked then
		orbit(c, root, p, dt)
		return
	end
	if returning then
		local t = 1 - math.exp(-8 * dt)
		radius += (distance - radius) * t
		local rot = c.CFrame.Rotation:Lerp(desired.Rotation, t)
		place(c, p, rot, radius)
		if math.abs(radius - distance) < 0.09 and rot.LookVector:Dot(desired.LookVector) > 0.99999 then
			returning = false
			reset = true
		end
		return
	end
	if pov == 4 then
		c.CameraType = Enum.CameraType.Scriptable
		c.CFrame = desired
		c.Focus = CFrame.new(p)
		reset = false
		return
	end
	if reset or c.CameraSubject ~= target or c.CameraType ~= Enum.CameraType.Custom then
		c.CameraSubject = target
		c.CameraType = Enum.CameraType.Custom
		zoom(distance, distance)
		place(c, p, desired.Rotation, distance)
		reset = false
		last = os.clock()
	else
		zoom(12, 48)
	end
	if manual then
		last = os.clock()
	end
	if style == 1 and forwardSpeed > 1 and os.clock() - last > 0.85 then
		local rot = c.CFrame.Rotation:Lerp(desired.Rotation, 1 - math.exp(-7 * dt))
		place(c, p, rot, (c.CFrame.Position - c.Focus.Position).Magnitude)
	end
end
function DrivingView.start()
	local drag: InputObject? = nil
	local stick = false
	local function cancel()
		axis = Vector2.zero
		drag = nil
		stick = false
		if locked or returning then
			release(false)
		end
	end
	gui.MenuOpened:Connect(cancel)
	input.WindowFocusReleased:Connect(cancel)
	input.TextBoxFocused:Connect(cancel)
	player.CharacterRemoving:Connect(clear)
	input.InputBegan:Connect(function(i, processed)
		if i.KeyCode == Enum.KeyCode.Escape then
			cancel()
			return
		end
		if processed or input:GetFocusedTextBox() or gui.MenuIsOpen then
			return
		end
		if i.UserInputType == Enum.UserInputType.Touch then
			if
				not drag
				and (not seat or pov ~= 4 or (camera and i.Position.X > camera.ViewportSize.X * 0.33))
			then
				drag = i
			end
		end
		if i.KeyCode ~= Enum.KeyCode.LeftControl and i.KeyCode ~= Enum.KeyCode.RightControl then
			return
		end
		local c, h = camera, owner
		if not c or not h or (seat and pov == 4) then
			return
		end
		if locked then
			release(true)
			return
		end
		local dir = c.CFrame.LookVector
		yaw = math.atan2(-dir.X, -dir.Z)
		pitch = math.asin(math.clamp(dir.Y, -1, 1))
		radius = math.clamp(
			(c.Focus.Position - c.CFrame.Position).Magnitude,
			if seat then 17 else 5,
			if seat then 46 else 28
		)
		mouse, icon, rotate = input.MouseBehavior, input.MouseIconEnabled, h.AutoRotate
		locked, returning = true, false
		input.MouseIconEnabled = false
		if not seat then
			h.AutoRotate = false
			h:SetAttribute("OrbitLocked", true)
		end
		c.CameraType = Enum.CameraType.Scriptable
	end)
	input.InputChanged:Connect(function(i)
		if i.KeyCode == Enum.KeyCode.Thumbstick2 then
			stick = i.Position.Magnitude > 0.14
			axis = Vector2.new(i.Position.X, i.Position.Y)
		end
		if seat and pov == 4 and not gui.MenuIsOpen and not input:GetFocusedTextBox() then
			if i == drag and camera then
				local scale = 5.8 / math.max(camera.ViewportSize.X, 360)
				aim(i.Delta.X * scale, i.Delta.Y * scale)
			elseif
				i.UserInputType == Enum.UserInputType.MouseMovement
				and input:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
			then
				aim(i.Delta.X * 0.006, i.Delta.Y * 0.006)
			end
		end
		if i.UserInputType == Enum.UserInputType.MouseWheel then
			last = os.clock()
			if locked then
				radius =
					math.clamp(radius * 0.89 ^ i.Position.Z, if seat then 17 else 5, if seat then 46 else 28)
			end
		end
	end)
	input.TouchPinch:Connect(function()
		last = os.clock()
	end)
	input.InputEnded:Connect(function(i)
		if drag == i then
			drag = nil
			last = os.clock()
		end
		if i.KeyCode == Enum.KeyCode.Thumbstick2 then
			stick = false
			axis = Vector2.zero
		end
	end)
	local run = game:GetService("RunService")
	run:BindToRenderStep("LaCityDrivingFocus", Enum.RenderPriority.Camera.Value - 1, function(dt)
		sampled = nil
		local driver = seat
		if driver and driver.Parent and owner and owner.SeatPart == driver then
			sample(driver, dt)
		end
	end)
	run:BindToRenderStep("LaCityDrivingView", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local char = player.Character
		local h = char and char:FindFirstChildOfClass("Humanoid")
		local c = workspace.CurrentCamera
		if not h or not c or h.Health <= 0 or not h.RootPart then
			clear()
			return
		end
		local root = h.RootPart
		local part = h.SeatPart
		local driver = if part
				and ((part:IsA("VehicleSeat") and part.Name == "DriveSeat") or (part:IsA("Seat") and part.Name == "Passenger"))
				and part.Parent
				and part.Parent:GetAttribute("ArcadeCar")
			then part
			else nil
		if h.Sit and not driver then
			clear()
			return
		end
		if h ~= owner or c ~= camera then
			clear()
			if c.CameraType ~= Enum.CameraType.Custom then
				return
			end
			owner, camera = h, c
			originalMin, originalMax, originalFov =
				player.CameraMinZoomDistance, player.CameraMaxZoomDistance, c.FieldOfView
			enter(h, c, driver)
		elseif driver ~= seat then
			enter(h, c, driver)
		end
		if not driver or pov ~= 4 then
			cabin(nil, nil)
		end
		if driver then
			drive(
				c,
				driver,
				root,
				dt,
				stick or drag ~= nil or input:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
			)
			return
		end
		if os.clock() - footStart > 0.25 then
			zoom(4, 30)
		end
		local v = root.AssemblyLinearVelocity
		local speed = if h.MoveDirection.Magnitude > 0.02
			then math.min(h.WalkSpeed, Vector3.new(v.X, 0, v.Z).Magnitude)
			else 0
		local fov = (if mobile then 68 else 63)
			+ math.min(speed / 10, 1) * 1.5
			+ math.clamp((speed - 12) / 16, 0, 1) * 2.5
		c.FieldOfView += (fov - c.FieldOfView) * (1 - math.exp(-5 * dt))
		h.CameraOffset = h.CameraOffset:Lerp(
			root.CFrame:VectorToObjectSpace(c.CFrame.RightVector * 0.85 + Vector3.yAxis * 0.32),
			1 - math.exp(-6 * dt)
		)
		if locked then
			orbit(c, root, root.Position, dt)
		end
	end)
end
return DrivingView
