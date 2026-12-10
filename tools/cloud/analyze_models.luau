-- Diagnóstico: ¿el terreno tapa las calles? ¿tamaños raros de edificios?
local _ = { __IDS__ }
local t0 = os.clock()
require(game.ServerScriptService.Server.Services.MapService).build()
print("BUILT", os.clock() - t0)
local city = workspace.City
local roads, covered, sideCovered, total = {}, 0, 0, 0
for _, d in city:GetDescendants() do
	if d.Name == "Road" and d:IsA("BasePart") then table.insert(roads, d) end
end
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { workspace.Terrain }
local excess = {}
for i = 1, #roads, math.max(1, #roads // 400) do
	local r = roads[i]
	local top = r.CFrame * CFrame.new(0, r.Size.Y / 2, 0)
	for _, off in { 0, 0.45, -0.45, 0.6, -0.6 } do
		local p = (r.CFrame * CFrame.new(r.Size.X * off, r.Size.Y / 2, 0)).Position
		local hit = workspace:Raycast(p + Vector3.new(0, 30, 0), Vector3.new(0, -32, 0), params)
		total += 1
		if hit and hit.Position.Y > p.Y + 0.2 then
			if math.abs(off) < 0.5 then covered += 1 else sideCovered += 1 end
			table.insert(excess, hit.Position.Y - p.Y)
		end
	end
end
table.sort(excess)
print(("ROADS %d muestras=%d terreno_encima_centro=%d borde=%d"):format(#roads, total, covered, sideCovered))
if #excess > 0 then print("EXCESO p50", excess[#excess // 2], "p90", excess[math.floor(#excess * 0.9)], "max", excess[#excess]) end
-- tamaños: casas y edificios del kit
local houses, kit = {}, {}
for _, d in city:GetDescendants() do
	if d:IsA("Model") and (d.Name == "House" or d.Name == "Building") and d.Parent.Name:sub(1, 5) == "Cell_" then
		local _, s = d:GetBoundingBox()
		table.insert(houses, s)
	elseif d:IsA("Model") and #d.Name == 1 and d.Parent.Name:sub(1, 5) == "Cell_" then
		table.insert(kit, d:GetScale())
	end
end
table.sort(houses, function(a, b) return a.X * a.Z < b.X * b.Z end)
local function q(f) local s = houses[math.max(1, math.floor(#houses * f))]; return ("%.0fx%.0fx%.0f"):format(s.X, s.Y, s.Z) end
print("CODIGO n", #houses, "p5", q(0.05), "p50", q(0.5), "p95", q(0.95), "max", q(1))
table.sort(kit)
print("KIT n", #kit, "escala p5", kit[math.max(1, #kit // 20)], "p50", kit[#kit // 2], "p95", kit[math.floor(#kit * 0.95)])
