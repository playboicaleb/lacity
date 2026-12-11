--!strict
-- Minimapa abajo a la izquierda que aparece al subir a un coche y se va al bajar.
-- Rectángulo redondeado; el mapa gira con la cámara y tu flecha queda fija algo por debajo del
-- centro; se aleja un poco cuanto más rápido vas. El dibujo lo prepara MinimapService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local MinimapController = {}

local FOV = 20
local NEAR = 260 -- medio alto visible (studs) parado
local FAR = 520 -- ... a toda velocidad
local FAST = 150 -- studs/s que cuentan como "a toda velocidad"
local PLAYER_Y = 0.64 -- altura de la flecha dentro del minimapa (0 arriba, 1 abajo)
local LAND = Color3.fromRGB(58, 62, 66)

function MinimapController.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Minimap"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- mismo tamaño de diseño que el HUD (pantalla de 720 px de alto)
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	local function rescale()
		scale.Scale = math.clamp(workspace.CurrentCamera.ViewportSize.Y / 720, 0.68, 1.25)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
	rescale()

	-- CanvasGroup: recorta el mapa con las esquinas redondeadas y permite el fundido
	local frame = Instance.new("CanvasGroup")
	frame.Name = "Map"
	frame.AnchorPoint = Vector2.new(0, 1)
	frame.Position = UDim2.new(0, 18, 1, -18)
	frame.Size = UDim2.fromOffset(300, 190)
	frame.BackgroundColor3 = LAND
	frame.GroupTransparency = 1
	frame.Visible = false
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = frame

	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.fromScale(1, 1)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.new(1, 1, 1)
	viewport.LightColor = Color3.new(0, 0, 0)
	viewport.Parent = frame
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	-- borde fino oscuro por encima (fuera del CanvasGroup para que no se recorte)
	local border = Instance.new("Frame")
	border.AnchorPoint = frame.AnchorPoint
	border.Position = frame.Position
	border.Size = frame.Size
	border.BackgroundTransparency = 1
	border.Visible = false
	border.Parent = gui
	local bc = corner:Clone()
	bc.Parent = border
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Transparency = 1
	stroke.Parent = border

	-- tu flecha: círculo oscuro con una punta blanca
	local blip = Instance.new("Frame")
	blip.AnchorPoint = Vector2.new(0.5, 0.5)
	blip.Position = UDim2.fromScale(0.5, PLAYER_Y)
	blip.Size = UDim2.fromOffset(22, 22)
	blip.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
	blip.Parent = frame
	local bcorner = Instance.new("UICorner")
	bcorner.CornerRadius = UDim.new(1, 0)
	bcorner.Parent = blip
	local arrow = Instance.new("TextLabel")
	arrow.Size = UDim2.fromScale(1, 1)
	arrow.Position = UDim2.fromOffset(0, -1)
	arrow.BackgroundTransparency = 1
	arrow.Text = "▲"
	arrow.TextColor3 = Color3.new(1, 1, 1)
	arrow.TextSize = 14
	arrow.Font = Enum.Font.GothamBold
	arrow.Parent = blip

	-- el dibujo del mapa llega cuando el servidor termina de construir la ciudad
	task.spawn(function()
		local source = ReplicatedStorage:WaitForChild("Minimap", math.huge) :: Model
		source:Clone().Parent = viewport
	end)

	local shown = false
	local function show(on: boolean)
		if on == shown then
			return
		end
		shown = on
		local info = TweenInfo.new(0.35, Enum.EasingStyle.Quad)
		if on then
			frame.Visible, border.Visible = true, true
		end
		TweenService:Create(frame, info, { GroupTransparency = if on then 0 else 1 }):Play()
		local t = TweenService:Create(stroke, info, { Transparency = if on then 0.4 else 1 })
		t:Play()
		if not on then
			t.Completed:Once(function()
				if not shown then
					frame.Visible, border.Visible = false, false
				end
			end)
		end
	end

	local half = NEAR
	RunService.RenderStepped:Connect(function(dt)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		local driving = seat ~= nil and seat:IsA("VehicleSeat")
		show(driving)
		if not shown or not seat then
			return
		end
		-- el mapa gira con la cámara (arriba = hacia donde miras)
		local look = workspace.CurrentCamera.CFrame.LookVector
		local forward = Vector3.new(look.X, 0, look.Z)
		forward = if forward.Magnitude > 1e-3 then forward.Unit else Vector3.new(0, 0, -1)
		local speed = seat.AssemblyLinearVelocity.Magnitude
		local target = NEAR + (FAR - NEAR) * math.clamp(speed / FAST, 0, 1)
		half += (target - half) * math.min(1, dt * 2)
		local height = half / math.tan(math.rad(FOV / 2))
		local pos = seat.Position
		local center = Vector3.new(pos.X, 0, pos.Z) + forward * (PLAYER_Y - 0.5) * 2 * half
		camera.CFrame = CFrame.lookAt(center + Vector3.new(0, height, 0), center, forward)
		-- la flecha gira si el coche no mira hacia donde mira la cámara
		local car = seat.CFrame.LookVector
		local carYaw = math.atan2(car.X, -car.Z)
		local camYaw = math.atan2(forward.X, -forward.Z)
		blip.Rotation = math.deg(carYaw - camYaw)
	end)
end

return MinimapController
