-- Prueba (código de la rama): carrocerías de la tienda montadas sobre el coche arcade.
local _ = { __IDS__ }
local SSS = game.ServerScriptService.Server.Services
local CarSkins = require(SSS.CarSkins)
local VehicleService = require(SSS.VehicleService)
local Cars = require(game.ReplicatedStorage.Shared.Config.Cars)
CarSkins.load()
for _, key in Cars.MENU do
	local skin = CarSkins.wait(key, 30)
	if not skin then
		print("NOSKIN", key)
		continue
	end
	local n, sa, tex = 0, 0, 0
	for _, d in skin.model:GetDescendants() do
		if d:IsA("BasePart") then n += 1 end
		if d:IsA("SurfaceAppearance") then sa += 1 end
		if d:IsA("Decal") or d:IsA("Texture") then tex += 1 end
	end
	print("SKIN", key, skin.size, "r=" .. skin.wheelRadius, "seat=" .. tostring(skin.seat.Position), "parts=" .. n, "PBR=" .. sa, "decals=" .. tex)
	local cf = CFrame.new(0, 500, 0)
	local car = VehicleService.makeCar(key, cf, nil)
	car.Parent = workspace
	local chassis = car.PrimaryPart :: BasePart
	local bcf, bsize = car.Body:GetBoundingBox()
	local w = 0
	local lowest = math.huge
	for _, d in car.Body:GetDescendants() do
		if d:IsA("BasePart") then
			lowest = math.min(lowest, d.Position.Y - d.Size.Y / 2)
		end
	end
	print("CAR", car.Name, "chassis", chassis.Size, "bottom", chassis.Position.Y - chassis.Size.Y / 2, "bodyLowest~", lowest, "bodyBox", bsize, "seatY", car.DriveSeat.Position.Y)
	local look = chassis.CFrame.LookVector
	local fl = car.Body:FindFirstChild("FL", true)
	print("FRONT", fl and chassis.CFrame:PointToObjectSpace(fl.Position))
	-- quedan scripts?
	local sc = 0
	for _, d in car:GetDescendants() do
		if d:IsA("LuaSourceContainer") then sc += 1 end
	end
	print("SCRIPTS", sc)
end
for _, r in CarSkins.removed do
	print("REMOVED", r)
end
