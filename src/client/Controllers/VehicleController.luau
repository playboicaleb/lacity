--!strict
-- El asiento traduce joystick, teclado y mando. Las fuerzas solo existen mientras conducimos.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local Shared = game:GetService("ReplicatedStorage").Shared

local recover = require(Shared.Net).get("CarRecover")
local Damage = require(Shared.VehicleDamage)
local Cars = require(Shared.Config.Cars)

local player = Players.LocalPlayer

local VehicleController = {}

-- Gatillos de mando. En consola (PS4/PS5) GetGamepadState no siempre trae la presión de R2/L2
-- en Position.Z: también se leen los eventos y si el botón está pulsado, y algunos mandos dan
-- el gatillo de -1 (suelto) a 1 (a fondo).
local signed = false
local events: { [Enum.KeyCode]: number } = {}

local function pressure(input: InputObject): number
	local z = input.Position.Z
	if z < -0.2 then
		signed = true
	end
	if signed then
		z = (z + 1) / 2
	end
	return math.clamp((z - 0.04) / 0.96, 0, 1)
end

local function onTrigger(input: InputObject)
	local key = input.KeyCode
	if key ~= Enum.KeyCode.ButtonR2 and key ~= Enum.KeyCode.ButtonL2 then
		return
	end
	if
		input.UserInputState == Enum.UserInputState.End
		or input.UserInputState == Enum.UserInputState.Cancel
	then
		events[key] = 0
		return
	end
	local value = pressure(input)
	-- pulsado sin presión analógica: el gatillo cuenta como pisado a fondo
	if value == 0 and input.UserInputState == Enum.UserInputState.Begin then
		value = 1
	end
	events[key] = value
end
UserInputService.InputBegan:Connect(onTrigger)
UserInputService.InputChanged:Connect(onTrigger)
UserInputService.InputEnded:Connect(onTrigger)

local function trigger(pad: Enum.UserInputType, state: { InputObject }, key: Enum.KeyCode): number
	local value = events[key] or 0
	for _, input in state do
		if input.KeyCode == key then
			value = math.max(value, pressure(input))
		end
	end
	if value == 0 and UserInputService:IsGamepadButtonDown(pad, key) then
		value = 1
	end
	return value
end

-- Con mando: R2 acelera y L2 frena según cuánto se pisan. Si los gatillos no llegan, vale lo que
-- el control de Roblox ya puso en el asiento (stick o gatillos por su cuenta).
local function pedals(seat: VehicleSeat): (number?, number)
	local pad = UserInputService:GetLastInputType()
	if not pad.Name:match("^Gamepad") or not UserInputService:GetGamepadConnected(pad) then
		if
			pad == Enum.UserInputType.Keyboard
			and not GuiService.MenuIsOpen
			and not UserInputService:GetFocusedTextBox()
			and UserInputService:IsKeyDown(Enum.KeyCode.W)
			and UserInputService:IsKeyDown(Enum.KeyCode.S)
		then
			return 0, 1
		end
		return nil, 0
	end
	if GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox() then
		return 0, 0
	end
	local state = UserInputService:GetGamepadState(pad)
	local gas = trigger(pad, state, Enum.KeyCode.ButtonR2)
	local brake = trigger(pad, state, Enum.KeyCode.ButtonL2)
	if gas == 0 and brake == 0 then
		return math.clamp(seat.ThrottleFloat, -1, 1), 0
	end
	-- La presión común frena el eje delantero sin anular el empuje trasero.
	return gas - brake, math.min(gas, brake)
end

local function drive(seat: VehicleSeat)
	local model = seat.Parent :: Model
	local chassis = model:FindFirstChild("Chassis")
	if not chassis or not chassis:IsA("BasePart") then
		return
	end
	local spec = Cars.MODELS[model:GetAttribute("CarModel") :: string] or Cars.MODELS[Cars.STARTER]

	local center = seat:GetAttribute("GripCenter")
	local left = seat:FindFirstChild("LeftGrip") :: Attachment?
	local rightGrip = seat:FindFirstChild("RightGrip") :: Attachment?
	local wheel = chassis:FindFirstChild("Steering") :: Motor6D?
	local turn = 0
	local stalled = 0
	local step, cleanup = require(Shared.Physics.Raycer).new(chassis, spec, player.Character)
	local connection
	connection = RunService.PreSimulation:Connect(function(dt)
		if
			not model.Parent
			or model:GetAttribute("Flooded")
			or not seat.Occupant
			or seat.Occupant.Parent ~= player.Character
		then
			cleanup()
			connection:Disconnect()
			return
		end
		local pedal, overlap = pedals(seat)
		local throttle, steer = pedal or seat.ThrottleFloat, seat.SteerFloat
		if overlap == 0 and math.abs(throttle) > 0.55 and chassis.AssemblyLinearVelocity.Magnitude < 2 then
			stalled += math.min(dt, 0.1)
			if stalled >= 1.5 then
				stalled = 0
				recover:FireServer("stall")
			end
		else
			stalled = 0
		end
		if center and left and rightGrip then
			turn += (-steer * 1.05 - turn) * (1 - math.exp(-12 * dt))
			local rot = CFrame.Angles(0, 0, turn)
			if wheel then
				wheel.Transform = rot
			end
			left.Position = center + rot:VectorToWorldSpace(Vector3.new(-0.72, 0.16, 0))
			rightGrip.Position = center + rot:VectorToWorldSpace(Vector3.new(0.72, 0.16, 0))
		end

		local power, limit = Damage.performance(model:GetAttribute("Integrity") or 100)
		if model:GetAttribute("LabReducedPower") then
			power *= 0.8
		end
		step(dt, throttle, steer, power, limit, pedal ~= nil, overlap)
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
	local guiRecovery = Instance.new("ScreenGui")
	guiRecovery.Name = "CarRecovery"
	guiRecovery.ResetOnSpawn = false
	guiRecovery.DisplayOrder = 15
	local flip = Instance.new("TextButton")
	flip.AnchorPoint = Vector2.new(0.5, 1)
	flip.Position = UDim2.fromScale(0.5, 0.9)
	flip.Size = UDim2.fromOffset(174, 48)
	flip.BackgroundColor3 = Color3.fromRGB(25, 32, 40)
	flip.TextColor3 = Color3.new(1, 1, 1)
	flip.TextSize = 17
	flip.Text = "Voltear coche"
	flip.Parent = guiRecovery
	flip.Activated:Connect(function()
		recover:FireServer("recover")
	end)
	local function refresh()
		guiRecovery.Enabled = player:GetAttribute("CanRecoverCar") == true
	end
	player:GetAttributeChangedSignal("CanRecoverCar"):Connect(refresh)
	refresh()
	guiRecovery.Parent = playerGui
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
