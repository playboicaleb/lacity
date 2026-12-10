-- Analiza modelos de la tienda en un servidor real de Roblox (Open Cloud Luau Execution).
local InsertService = game:GetService("InsertService")
local IDS = { __IDS__ }
for _, id in IDS do
	local ok, res = pcall(InsertService.LoadAsset, InsertService, id)
	if not ok then
		print(("ID %d ERROR %s"):format(id, tostring(res)))
		continue
	end
	local c = {}
	local function inc(k) c[k] = (c[k] or 0) + 1 end
	local mats = {}
	for _, d in res:GetDescendants() do
		inc(d.ClassName)
		if d:IsA("BasePart") then
			inc("_parts")
			mats[d.Material.Name] = (mats[d.Material.Name] or 0) + 1
		end
		if d:IsA("LuaSourceContainer") then inc("_scripts") end
	end
	local cf, size = res:GetBoundingBox()
	local top = {}
	for i, ch in res:GetChildren() do
		if i > 8 then break end
		local sub = {}
		for j, g in ch:GetChildren() do
			if j > 25 then table.insert(sub, "..."); break end
			table.insert(sub, g.Name .. ":" .. g.ClassName)
		end
		table.insert(top, ch.Name .. "<" .. ch.ClassName .. ">[" .. #ch:GetChildren() .. "] " .. table.concat(sub, ", "))
	end
	local cls = {}
	for k, v in c do table.insert(cls, k .. "=" .. v) end
	table.sort(cls)
	local m = {}
	for k, v in mats do table.insert(m, k .. "=" .. v) end
	print(("ID %d size=%.0fx%.0fx%.0f | %s | mats: %s"):format(id, size.X, size.Y, size.Z, table.concat(cls, " "), table.concat(m, " ")))
	for _, t in top do print("   " .. t) end
	res:Destroy()
	task.wait()
end
