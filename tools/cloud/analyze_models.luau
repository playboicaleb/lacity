-- Verifica que nada tape las calles en el mapa publicado.
local _ = { __IDS__ }
local t0 = os.clock()
require(game.ServerScriptService.Server.Services.MapService).build()
print("BUILT", os.clock() - t0)
local roads, parts = {}, 0
for _, d in workspace.City:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
		if d.Name == "Road" then table.insert(roads, d) end
	end
end
local covered, total, by = 0, 0, {}
for i = 1, #roads, math.max(1, #roads // 600) do
	local r = roads[i]
	for _, off in { 0, 0.3, -0.3 } do
		local p = (r.CFrame * CFrame.new(r.Size.X * off, r.Size.Y / 2, 0)).Position
		local hit = workspace:Raycast(p + Vector3.new(0, 60, 0), Vector3.new(0, -60.3, 0))
		total += 1
		if hit and hit.Instance ~= r and hit.Instance.Name ~= "Road" and hit.Instance.Name ~= "Line" and hit.Position.Y > p.Y + 0.3 then
			local m = hit.Instance:FindFirstAncestorWhichIsA("Model")
			local name = hit.Instance.Name .. "/" .. (m and m.Name or "-")
			by[name] = (by[name] or 0) + 1
			covered += 1
		end
	end
end
print("PARTS", parts, "ROADS", #roads, "muestras", total, "tapadas", covered)
for k, v in by do print("TAPA", k, v) end
