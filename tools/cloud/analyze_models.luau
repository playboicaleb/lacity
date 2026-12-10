-- Diagnostico (codigo de la rama): especiales y cruces de calles.
local _ = { __IDS__ }
local CS = game:GetService("CollectionService")
require(game.ServerScriptService.Server.Services.MapService).build()
task.wait(3)
for _, m in CS:GetTagged("Special") do
	local cf, size = m:GetBoundingBox()
	local pivot = m:GetPivot().Position
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { m }
	local over = {}
	for _, p in workspace:GetPartBoundsInBox(cf, size * 0.8, params) do
		local mm = p:FindFirstAncestorWhichIsA("Model")
		local k = p.Name .. "/" .. (mm and mm.Name or "-")
		over[k] = (over[k] or 0) + 1
	end
	local list = {}
	for k, v in over do
		table.insert(list, k .. "=" .. v)
	end
	local rp = RaycastParams.new()
	rp.FilterDescendantsInstances = { m }
	local g = workspace:Raycast(pivot + Vector3.new(0, 200, 0), Vector3.new(0, -400, 0), rp)
	local region = Region3.new(cf.Position - size / 2 + Vector3.new(0, 1, 0), cf.Position + size / 2)
		:ExpandToGrid(4)
	local mats, occ = workspace.Terrain:ReadVoxels(region, 4)
	local solid = 0
	for x = 1, #occ do
		for y = 1, #occ[x] do
			for z = 1, #occ[x][y] do
				if occ[x][y][z] > 0.3 then
					solid += 1
				end
			end
		end
	end
	print(
		"SPECIAL",
		m.Name,
		"size",
		size,
		"pivotY",
		pivot.Y,
		"bottomY",
		cf.Y - size.Y / 2,
		"groundBelow",
		g and g.Instance.Name,
		g and g.Position.Y,
		"terrainVox",
		solid
	)
	print("  OVER", table.concat(list, " "):sub(1, 600))
end
local roads = {}
for _, d in workspace.City:GetDescendants() do
	if d:IsA("BasePart") and d.Name == "Road" then
		table.insert(roads, d)
	end
end
local lens = {}
for _, r in roads do
	table.insert(lens, r.Size.Z)
end
table.sort(lens)
print("SEGLEN p50", lens[#lens // 2], "p90", lens[math.floor(#lens * 0.9)], "max", lens[#lens])
local mismatch, total, hist = 0, 0, {}
for i = 1, #roads, math.max(1, #roads // 800) do
	local r = roads[i]
	for _, off in { -0.4, 0, 0.4 } do
		local p = (r.CFrame * CFrame.new(r.Size.X * 0.3, r.Size.Y / 2, r.Size.Z * off)).Position
		total += 1
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = { r }
		local o = p + Vector3.new(0, 30, 0)
		for _ = 1, 4 do
			local h = workspace:Raycast(o, Vector3.new(0, -60, 0), rp)
			if not h then
				break
			end
			if h.Instance.Name == "Road" and h.Instance:GetAttribute("Road") == r:GetAttribute("Road") then
				o = h.Position - Vector3.new(0, 0.05, 0)
				continue
			end
			if h.Instance.Name == "Road" then
				local par = math.abs(h.Instance.CFrame.LookVector:Dot(r.CFrame.LookVector)) > 0.9
				local dy = h.Position.Y - p.Y
				if math.abs(dy) > 0.8 and math.abs(dy) < 12 then
					mismatch += 1
					local k = (if par then "par" else "cruce") .. math.floor(dy)
					hist[k] = (hist[k] or 0) + 1
				end
				break
			end
			o = h.Position - Vector3.new(0, 0.05, 0)
		end
	end
end
print("ROADMISMATCH", mismatch, "of", total)
for k, v in hist do
	print("  dy", k, v)
end
-- terreno que asoma sobre la calzada
local cov = 0
for i = 1, #roads, math.max(1, #roads // 800) do
	local r = roads[i]
	local p = (r.CFrame * CFrame.new(r.Size.X * 0.45, r.Size.Y / 2, 0)).Position
	local h = workspace:Raycast(p + Vector3.new(0, 30, 0), Vector3.new(0, -30.3, 0))
	if h and h.Instance:IsA("Terrain") and h.Position.Y > p.Y + 0.3 then
		cov += 1
	end
end
print("EDGECOVER", cov)
