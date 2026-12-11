-- Solo lectura en Server de Play local. Muestrea el centro de cada pieza de tablero.
assert(game:GetService("RunService"):IsStudio() and workspace:GetAttribute("MapBuilt"))
local roads, bridges = {}, {}
for _, v in workspace.City:GetDescendants() do
	if v:IsA("BasePart") and v.CanCollide then
		if v.Name == "Road" then
			table.insert(roads, v)
		elseif v.Name == "Bridge" then
			table.insert(bridges, v)
		end
	end
end
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = roads
params.RespectCanCollide = true
local rows = { "x,y,z,roadY,clearance" }
for _, v in bridges do
	local c = v.CFrame
	local t = v.Size.Y / math.abs(c.UpVector.Y)
	local p = c.Position + Vector3.yAxis * t / 2
	local h = workspace:Raycast(p + Vector3.yAxis * 100, -Vector3.yAxis * 600, params)
	local row = string.format("%.3f,%.3f,%.3f,", p.X, p.Y, p.Z)
	if h then
		row ..= string.format("%.3f,%.3f", h.Position.Y, p.Y - t - h.Position.Y)
	else
		row ..= ","
	end
	table.insert(rows, row)
end
return table.concat(rows, "\n")
