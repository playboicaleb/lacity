-- Analiza modelos de la tienda en un servidor real de Roblox (Open Cloud Luau Execution).
-- Por cada paquete lista sus modelos "hoja" (los que tienen piezas) con tamaño y calidad.
local InsertService = game:GetService("InsertService")
local IDS = { __IDS__ }
local function stats(m)
	local parts, mesh, sa = 0, 0, 0
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			if d:IsA("MeshPart") then mesh += 1 end
		elseif d:IsA("SurfaceAppearance") then
			sa += 1
		end
	end
	return parts, mesh, sa
end
for _, id in IDS do
	local ok, res = pcall(InsertService.LoadAsset, InsertService, id)
	if not ok then print(("ID %d ERROR %s"):format(id, tostring(res))); continue end
	print(("== ID %d"):format(id))
	local mv = {}
	for _, d in res:GetDescendants() do
		if d:IsA("MaterialVariant") then
			mv[d.BaseMaterial.Name] = (mv[d.BaseMaterial.Name] or 0) + 1
			if (mv[d.BaseMaterial.Name]) <= 6 then
				print(("  MV %s | %s | studs=%s"):format(d.BaseMaterial.Name, d.Name, tostring(d.StudsPerTile)))
			end
		end
	end
	-- recorre bajando por contenedores hasta encontrar modelos con piezas directas
	local count = 0
	local function walk(inst, depth)
		for _, ch in inst:GetChildren() do
			if count > 80 then return end
			if ch:IsA("Model") or ch:IsA("Folder") then
				local direct = 0
				for _, g in ch:GetChildren() do if g:IsA("BasePart") then direct += 1 end end
				if ch:IsA("Model") and (direct > 0 or depth >= 3) then
					local p, m, s = stats(ch)
					local _, size = ch:GetBoundingBox()
					count += 1
					print(("  %s%s | %.0fx%.0fx%.0f | parts=%d mesh=%d pbr=%d"):format(string.rep(".", depth), ch:GetFullName():sub(1, 90), size.X, size.Y, size.Z, p, m, s))
				else
					walk(ch, depth + 1)
				end
			end
		end
	end
	walk(res, 0)
	res:Destroy()
	task.wait()
end
