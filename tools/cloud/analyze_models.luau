-- Prueba rápida: materiales PBR, escalado de edificios del kit y palmera.
local InsertService = game:GetService("InsertService")
local MaterialService = game:GetService("MaterialService")
local _ = { __IDS__ }
local pack = InsertService:LoadAsset(99479110531330)
local n = 0
for _, d in pack:GetDescendants() do
	if d:IsA("MaterialVariant") then d.Parent = MaterialService; n += 1 end
end
for mat, v in { Asphalt = "Asphalt 1", Grass = "Grass 1", Sand = "Sand 1", Pavement = "Pavement 1", Brick = "Brick 1", Ground = "Ground 1", Mud = "Mud 1", Pebble = "Gravel 1", Cobblestone = "Cobblestone 1", WoodPlanks = "Wood 4", Slate = "Slate 1" } do
	local ok, err = pcall(function() MaterialService[mat .. "Name"] = v end)
	print("MAT", mat, v, ok, ok and MaterialService[mat .. "Name"] or err)
end
print("variants", n)
local kit = InsertService:LoadAsset(15823512019)
local folder = kit:FindFirstChild("Folder", true)
for _, m in folder:GetChildren() do
	if m:IsA("Model") then
		local cf, size = m:GetBoundingBox()
		m.WorldPivot = CFrame.new(cf.Position - Vector3.new(0, size.Y / 2, 0))
		local ok, err = pcall(function() m:ScaleTo(m:GetScale() * 0.5) end)
		local _, s2 = m:GetBoundingBox()
		print("KIT", m.Name, ("%.0fx%.0fx%.0f -> %.0fx%.0fx%.0f"):format(size.X, size.Y, size.Z, s2.X, s2.Y, s2.Z), ok, err)
	end
end
local palm = InsertService:LoadAsset(471214939)
for _, c in palm:GetChildren() do print("PALM child", c.Name, c.ClassName) end
local sky = InsertService:LoadAsset(8754255888)
for _, d in sky:GetDescendants() do print("SKY", d.ClassName, d.Name) end
