-- Árbol de cada paquete (hasta 4 niveles) con tamaño y calidad de cada grupo grande.
local InsertService = game:GetService("InsertService")
local IDS = { __IDS__ }
local function info(inst)
	local parts, mesh, sa = 0, 0, 0
	local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			if d:IsA("MeshPart") then mesh += 1 end
			local h = d.Size / 2
			lo = lo:Min(d.Position - h)
			hi = hi:Max(d.Position + h)
		elseif d:IsA("SurfaceAppearance") then
			sa += 1
		end
	end
	local size = if parts > 0 then hi - lo else Vector3.zero
	return parts, mesh, sa, size
end
for _, id in IDS do
	local ok, res = pcall(InsertService.LoadAsset, InsertService, id)
	if not ok then print(("ID %d ERROR"):format(id)); continue end
	print(("== ID %d"):format(id))
	local lines = 0
	local function walk(inst, depth)
		local kids = inst:GetChildren()
		local shown, skipped = 0, 0
		for _, ch in kids do
			if not (ch:IsA("Model") or ch:IsA("Folder")) then continue end
			local p, m, s, size = info(ch)
			if p == 0 or math.max(size.X, size.Y, size.Z) < 18 or lines > 140 then
				skipped += 1
				continue
			end
			lines += 1
			print(("%s%s <%s> %.0fx%.0fx%.0f parts=%d mesh=%d pbr=%d kids=%d"):format(string.rep("  ", depth), ch.Name:sub(1, 40), ch.ClassName, size.X, size.Y, size.Z, p, m, s, #ch:GetChildren()))
			if depth < 3 and #ch:GetChildren() <= 60 then walk(ch, depth + 1) end
		end
		if skipped > 0 then print(("%s(+%d grupos pequeños)"):format(string.rep("  ", depth), skipped)) end
	end
	walk(res, 0)
	res:Destroy()
	task.wait()
end
