-- Diagnostico (codigo de la rama): calles lisas. Recorre las calzadas a pasos de 2 studs y cuenta
-- saltos de altura (baches y escalones) y terreno que asoma.
local _ = { __IDS__ }
local t0 = os.clock()
require(game.ServerScriptService.Server.Services.MapService).build()
print("BUILD", os.clock() - t0)
task.wait(3)
local roads = {}
local parts = 0
for _, d in workspace:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
		if d.Name == "Road" and d:IsA("Part") and d.Shape == Enum.PartType.Block then
			table.insert(roads, d)
		end
	end
end
print("PARTS", parts, "ROADPIECES", #roads)
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
local function ground(pos: Vector3): (number?, string?)
	local ex = {}
	local o = pos + Vector3.new(0, 12, 0)
	for _ = 1, 6 do
		rp.FilterDescendantsInstances = ex
		local h = workspace:Raycast(o, Vector3.new(0, -40, 0), rp)
		if not h then
			return nil
		end
		local name = h.Instance.Name
		if
			h.Instance:IsA("Terrain")
			or name == "Road"
			or name == "Sidewalk"
			or name == "Bridge"
			or name == "Verge"
		then
			if name == "Road" then
				local inst = h.Instance :: BasePart
				return h.Position.Y,
					("Road#%s%s"):format(
						tostring(inst:GetAttribute("Road")),
						if inst:IsA("WedgePart") then "(cuña)" else ""
					)
			end
			return h.Position.Y, if h.Instance:IsA("Terrain") then "Terrain" else name
		end
		table.insert(ex, h.Instance)
	end
	return nil
end
local small, big, terr, side, samples = 0, 0, 0, 0, 0
local examples = {}
local stride = math.max(1, #roads // 700)
for i = 1, #roads, stride do
	local r = roads[i]
	local half = r.Size.Z / 2
	for _, lane in { -0.25, 0, 0.25 } do
		local prev: number? = nil
		local prevWhat: string? = nil
		for z = -half - 10, half + 10, 2 do
			local p = (r.CFrame * CFrame.new(lane * r.Size.X, r.Size.Y / 2, z)).Position
			local y, what = ground(p)
			samples += 1
			if y and prev then
				local dy = math.abs(y - prev)
				if what == "Terrain" and y > p.Y + 0.3 then
					terr += 1
					if terr % 15 == 0 then
						print(
							("  TERR +%.1f en %d,%d lane %.2f %s"):format(
								y - p.Y,
								p.X,
								p.Z,
								lane,
								if math.abs(z) > half then "FUERA" else "dentro"
							)
						)
					end
				end
				if what == "Sidewalk" then
					side += 1
				end
				if dy > 1.5 then
					big += 1
					if #examples < 40 then
						table.insert(
							examples,
							("de #%s: %s -> %s dy=%.1f en %d,%d %s"):format(
								tostring(r:GetAttribute("Road")),
								tostring(prevWhat),
								tostring(what),
								y - prev,
								p.X,
								p.Z,
								if math.abs(z) > half then "FUERA" else "dentro"
							)
						)
					end
				elseif dy > 0.6 then
					small += 1
				end
			end
			prev, prevWhat = y, what
		end
	end
	if i % (stride * 50) == 1 then
		task.wait()
	end
end
print("SAMPLES", samples, "BACHES(0.6-1.5)", small, "ESCALONES(>1.5)", big, "TERRENO", terr, "ACERA", side)
for _, e in examples do
	print("  ", e)
end
-- muros: diferencia entre la acera (o borde de la calzada) y el terreno justo fuera
local walls, wallN = 0, 0
local hist = {}
for i = 1, #roads, stride do
	local r = roads[i]
	for _, side in { -1, 1 } do
		local edge = (r.CFrame * CFrame.new(side * (r.Size.X / 2 + 7), r.Size.Y / 2, 0)).Position
		local out = (r.CFrame * CFrame.new(side * (r.Size.X / 2 + 13), r.Size.Y / 2, 0)).Position
		local y1 = ground(edge)
		local y2 = ground(out)
		if y1 and y2 then
			wallN += 1
			local d = y1 - y2
			local b = if d > 3 then ">3" elseif d > 1.5 then "1.5-3" elseif d < -3 then "<-3" else "ok"
			hist[b] = (hist[b] or 0) + 1
			if math.abs(d) > 1.5 then
				walls += 1
			end
		end
	end
end
print("MUROS", walls, "de", wallN)
for k, v in hist do
	print("  muro", k, v)
end
