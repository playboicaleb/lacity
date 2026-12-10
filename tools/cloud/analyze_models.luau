-- Verifica tamaños tras construir el mapa publicado.
local _ = { __IDS__ }
local t0 = os.clock()
require(game.ServerScriptService.Server.Services.MapService).build()
print("BUILT", os.clock() - t0)
local city = workspace.City
local houses, kit, parts = {}, {}, 0
for _, d in city:GetDescendants() do
	if d:IsA("BasePart") then parts += 1 end
	if d:IsA("Model") and d.Name == "House" then
		local _, s = d:GetBoundingBox()
		table.insert(houses, s.X * s.Z)
	elseif d:IsA("Model") and #d.Name == 1 and d.Parent and d.Parent.Name:sub(1, 5) == "Cell_" then
		table.insert(kit, d:GetScale())
	end
end
table.sort(houses); table.sort(kit)
print("PARTS", parts, "HOUSES", #houses, "area p50", houses[#houses // 2], "max", houses[#houses])
print("KIT", #kit, "min", kit[1], "p50", kit[#kit // 2], "max", kit[#kit])
