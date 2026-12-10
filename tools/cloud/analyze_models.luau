local InsertService = game:GetService("InsertService")
local _ = { __IDS__ }
local m = InsertService:LoadAsset(8916801819)
local cf, size = m:GetBoundingBox()
for _, d in m:GetDescendants() do
	if d:IsA("BasePart") then
		local rel = cf:PointToObjectSpace(d.Position)
		print(d.Name, d.ClassName, ("%.1f %.1f %.1f"):format(rel.X, rel.Y, rel.Z), tostring(d.Size), d.Transparency)
	end
end
print("bbox", cf, size)
