-- Ejecutar en Server de Play local. Leer por lotes hasta recibir una cadena vacía.
local first, count = 1, 300
assert(game:GetService("RunService"):IsStudio() and workspace:GetAttribute("MapBuilt"))
local kinds = { Road = "R", Bridge = "B", Sidewalk = "S" }
local rows = {}
local i = 0
for _, v in workspace.City:GetDescendants() do
	local k = kinds[v.Name]
	if not k or not v:IsA("BasePart") then
		continue
	end
	i += 1
	if i < first then
		continue
	end
	local s = v.Size / 2
	local c = v.CFrame
	local row = { k }
	local function vertex(x, y, z)
		local p = c * Vector3.new(x, y, z)
		table.insert(row, string.format("%.3f,%.3f,%.3f", p.X, p.Y, p.Z))
	end
	if v:IsA("WedgePart") then
		local x = if c.RightVector.Y > 0 then s.X else -s.X
		vertex(x, -s.Y, -s.Z)
		vertex(x, -s.Y, s.Z)
		vertex(x, s.Y, s.Z)
	else
		assert(v:IsA("Part") and v.Shape == Enum.PartType.Block)
		vertex(-s.X, s.Y, -s.Z)
		vertex(s.X, s.Y, -s.Z)
		vertex(s.X, s.Y, s.Z)
		vertex(-s.X, s.Y, s.Z)
	end
	table.insert(rows, table.concat(row, ","))
	if #rows == count then
		break
	end
end
return table.concat(rows, "\n")
