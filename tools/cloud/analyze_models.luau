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
	local ok, err = pcall(function() MaterialService:SetBaseMaterialOverride(Enum.Material[mat], v) end)
	print("MAT", mat, v, ok, ok and MaterialService:GetBaseMaterialOverride(Enum.Material[mat]) or err)
end
print("variants", n)
