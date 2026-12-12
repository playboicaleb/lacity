-- Prueba del sprint en servidor con un personaje sin jugador (rama de medición, no fusionar)
local _inv = { __IDS__ }
local Players = game:GetService("Players")
local SSS = game.ServerScriptService.Server.Services
local Sprint = require(SSS.SprintService)
Sprint.start()
local floor = Instance.new("Part")
floor.Anchored = true
floor.Size = Vector3.new(4000, 2, 4000)
floor.Position = Vector3.new(0, 5000, 0)
floor.Parent = workspace
local rig = Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
rig:PivotTo(CFrame.new(0, 5006, 0))
-- como CharacterAdded: el personaje aún no está en workspace al empezar a seguirlo
task.spawn(Sprint.attach, rig)
task.wait(0.2)
rig.Parent = workspace
local h = rig:FindFirstChildOfClass("Humanoid")
local root = rig.PrimaryPart
local function run(label, fast, seconds)
	Sprint.request(h, fast)
	local t0, p0 = os.clock(), root.Position
	local maxWs = 0
	while os.clock() - t0 < seconds do
		-- la sesión de pruebas no simula física: mover el personaje a mano a su WalkSpeed
		local dt = task.wait()
		root.Anchored = true
		rig:PivotTo(rig:GetPivot() + Vector3.new(0, 0, -h.WalkSpeed * dt))
		maxWs = math.max(maxWs, h.WalkSpeed)
	end
	local d = (root.Position - p0) * Vector3.new(1, 0, 1)
	print(("%s: velocidad media %.1f studs/s, WalkSpeed máx %.1f, energía %s"):format(label, d.Magnitude / seconds, maxWs, tostring(h:GetAttribute("Energy"))))
end
task.wait(0.5)
run("ANDAR", false, 3)
run("CORRER", true, 3)
run("ANDAR OTRA VEZ", false, 2)
