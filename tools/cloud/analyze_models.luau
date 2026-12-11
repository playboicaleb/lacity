-- Prueba (código de la rama): el aviso "Manejar" se esconde al sentarse y los letreros de lugares.
local _ = { __IDS__ }
local SSS = game.ServerScriptService.Server.Services
local CarSkins = require(SSS.CarSkins)
local VehicleService = require(SSS.VehicleService)
CarSkins.load()
CarSkins.wait("tormenta", 30)
local car = VehicleService.makeCar("tormenta", CFrame.new(0, 800, 0), nil)
car.Parent = workspace
local prompt = car.Chassis:FindFirstChildOfClass("ProximityPrompt")
local dummy = game.Players:CreateHumanoidModelFromDescription(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
dummy:PivotTo(CFrame.new(0, 810, 0))
dummy.Parent = workspace
print("ANTES", prompt.Enabled)
car.DriveSeat:Sit(dummy.Humanoid)
task.wait(1)
print("SENTADO", car.DriveSeat.Occupant ~= nil, prompt.Enabled)
dummy.Humanoid.Sit = false
car.DriveSeat:FindFirstChild("SeatWeld"):Destroy()
task.wait(1)
print("BAJADO", car.DriveSeat.Occupant ~= nil, prompt.Enabled)
local MapService = require(SSS.MapService)
MapService.build()
for _, m in game:GetService("CollectionService"):GetTagged("POI") do
	local b = m:FindFirstChildOfClass("BillboardGui")
	print("POI", m:GetAttribute("Label"), b.AlwaysOnTop, b.MaxDistance)
end
