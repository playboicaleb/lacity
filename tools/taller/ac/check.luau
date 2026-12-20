-- Carga el coche subido y comprueba el contrato de WorkshopBody y el PBR
local InsertService = game:GetService("InsertService")
local REQUIRED = { "FL_1", "FR_1", "RL_1", "RR_1", "Steering_1", "Interior_1", "Roof_1" }
for _, pair in { __PAIRS__ } do
	local ok, m = pcall(InsertService.LoadAsset, InsertService, pair[2])
	print("== " .. pair[1] .. " " .. pair[2] .. " ok=" .. tostring(ok))
	if not ok then
		print(m)
		continue
	end
	local names, parts, sa, tris = {}, 0, 0, 0
	for _, d in m:GetDescendants() do
		if d:IsA("MeshPart") then
			names[d.Name:gsub("[pg]$", "")] = true -- p pintura, g cristal
			parts += 1
		elseif d:IsA("SurfaceAppearance") then
			sa += 1
		end
	end
	local missing = {}
	for _, k in REQUIRED do
		if not names[k] then
			table.insert(missing, k)
		end
	end
	print(
		("MeshParts %d · SurfaceAppearance %d · faltan: %s"):format(parts, sa, table.concat(missing, ", "))
	)
	local model = m:FindFirstChildWhichIsA("Model") or m
	local cf, size = model:GetBoundingBox()
	print("Caja " .. tostring(size) .. " en " .. tostring(cf.Position))
	for _, k in REQUIRED do
		local p = m:FindFirstChild(k, true)
			or m:FindFirstChild(k .. "g", true)
			or m:FindFirstChild(k .. "p", true)
		if p then
			print(("  %s pos=%s size=%s"):format(k, tostring(p.Position), tostring(p.Size)))
		end
	end
	local _ = tris
end
