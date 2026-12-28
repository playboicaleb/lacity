--!strict
-- Pantalla de carga (Caleb, 2026-12-28): negro con una barrita pequeña abajo. Va en
-- ReplicatedFirst para salir antes que nada y quita la pantalla de carga de Roblox.
-- La barra avanza por etapas reales (juego cargado, servidor listo, personaje, recursos) y
-- se va con un fundido. Si algo tarda demasiado, se quita igual a los 30 s.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "LaCityCarga"
gui.IgnoreGuiInset = true
gui.ScreenInsets = Enum.ScreenInsets.None
gui.DisplayOrder = 1000
gui.ResetOnSpawn = false

local fondo = Instance.new("Frame")
fondo.BackgroundColor3 = Color3.new(0, 0, 0)
fondo.BorderSizePixel = 0
fondo.Size = UDim2.fromScale(1, 1)
fondo.Active = true
fondo.Parent = gui

local riel = Instance.new("Frame")
riel.AnchorPoint = Vector2.new(0.5, 1)
riel.Position = UDim2.new(0.5, 0, 1, -28)
riel.Size = UDim2.fromOffset(150, 3)
riel.BackgroundColor3 = Color3.new(1, 1, 1)
riel.BackgroundTransparency = 0.85
riel.BorderSizePixel = 0
riel.Parent = fondo
local c1 = Instance.new("UICorner")
c1.CornerRadius = UDim.new(1, 0)
c1.Parent = riel

local barra = Instance.new("Frame")
barra.Size = UDim2.fromScale(0, 1)
barra.BackgroundColor3 = Color3.new(1, 1, 1)
barra.BorderSizePixel = 0
barra.Parent = riel
local c2 = Instance.new("UICorner")
c2.CornerRadius = UDim.new(1, 0)
c2.Parent = barra

gui.Parent = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()

local objetivo = 0.05
local mostrado = 0
local terminado = false

task.spawn(function()
	-- la barra se acerca suave a la etapa actual (y avanza un poco sola para no parecer colgada)
	while not terminado do
		local dt = task.wait()
		objetivo = math.min(objetivo + dt * 0.004, 0.97)
		mostrado += (objetivo - mostrado) * math.min(1, dt * 4)
		barra.Size = UDim2.fromScale(mostrado, 1)
	end
end)

local function etapa(v: number)
	objetivo = math.max(objetivo, v)
end

local inicio = os.clock()
local LIMITE = 30
local function quedaTiempo(): boolean
	return os.clock() - inicio < LIMITE
end

if not game:IsLoaded() then
	game.Loaded:Wait()
end
etapa(0.35)

-- servidor listo: los RemoteEvents existen
ReplicatedStorage:WaitForChild("Net", LIMITE)
etapa(0.55)

-- personaje en el mundo
while quedaTiempo() and not (player.Character and player.Character:FindFirstChild("HumanoidRootPart")) do
	task.wait(0.1)
end
etapa(0.75)

-- recursos pendientes (texturas, sonidos) y un respiro para que el mapa cercano llegue
local pendientesIniciales = math.max(1, ContentProvider.RequestQueueSize)
local minimo = os.clock() + 1.2
while quedaTiempo() and (ContentProvider.RequestQueueSize > 0 or os.clock() < minimo) do
	local hecho = 1 - ContentProvider.RequestQueueSize / pendientesIniciales
	etapa(0.75 + 0.22 * math.clamp(hecho, 0, 1))
	task.wait(0.1)
end

objetivo = 1
task.wait(0.35)
terminado = true
barra.Size = UDim2.fromScale(1, 1)
task.wait(0.15)

local info = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
TweenService:Create(fondo, info, { BackgroundTransparency = 1 }):Play()
TweenService:Create(riel, info, { BackgroundTransparency = 1 }):Play()
TweenService:Create(barra, info, { BackgroundTransparency = 1 }):Play()
task.wait(0.65)
gui:Destroy()
