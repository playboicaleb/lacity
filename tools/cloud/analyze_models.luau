-- Resumen de cada modelo: tamaño, piezas, mallas, PBR, scripts y grupos principales.
local InsertService = game:GetService("InsertService")
local IDS = { __IDS__ }
for _, id in IDS do
	local ok, res = pcall(InsertService.LoadAsset, InsertService, id)
	if not ok then print(("ID %d ERROR"):format(id)); continue end
	local parts, mesh, sa, scripts, lights = 0, 0, 0, 0, 0
	for _, d in res:GetDescendants() do
		if d:IsA("BasePart") then parts += 1; if d:IsA("MeshPart") then mesh += 1 end
		elseif d:IsA("SurfaceAppearance") then sa += 1
		elseif d:IsA("LuaSourceContainer") then scripts += 1
		elseif d:IsA("Light") then lights += 1 end
	end
	local _, size = res:GetBoundingBox()
	local kids = {}
	local root = res
	while #root:GetChildren() == 1 and (root:GetChildren()[1]:IsA("Model") or root:GetChildren()[1]:IsA("Folder")) do root = root:GetChildren()[1] end
	for i, c in root:GetChildren() do
		if i > 10 then table.insert(kids, "+" .. (#root:GetChildren() - 10)); break end
		table.insert(kids, c.Name:sub(1, 24))
	end
	print(("ID %d %.0fx%.0fx%.0f parts=%d mesh=%d pbr=%d scripts=%d lights=%d | %s"):format(id, size.X, size.Y, size.Z, parts, mesh, sa, scripts, lights, table.concat(kids, ", ")))
	res:Destroy()
end
-- run 1796939254
