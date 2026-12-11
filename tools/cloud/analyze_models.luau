-- Analiza los coches que eligió Caleb: estructura, scripts, PBR, posibles logos y orientación.
local _ = { __IDS__ }
local InsertService = game:GetService("InsertService")
local IDS = { 14421783553, 8616533377, 84178602199680 }
for _, id in IDS do
	local ok, res = pcall(InsertService.LoadAsset, InsertService, id)
	if not ok then
		print("FAIL", id, res)
		continue
	end
	print("=====", id)
	for _, c in res:GetChildren() do
		print("TOP", c.ClassName, c.Name, #c:GetDescendants())
	end
	local cls, scripts, names, texts = {}, {}, {}, {}
	for _, d in res:GetDescendants() do
		cls[d.ClassName] = (cls[d.ClassName] or 0) + 1
		if d:IsA("LuaSourceContainer") then
			local src = ""
			pcall(function() src = (d :: any).Source end)
			local flag = (src:find("require%(%d") or src:find("getfenv") or src:find("loadstring") or src:find("MarketplaceService")) and " SOSPECHOSO" or ""
			table.insert(scripts, d.ClassName .. " " .. d:GetFullName() .. " " .. #src .. flag)
		end
		if d:IsA("Decal") or d:IsA("Texture") then
			table.insert(texts, "DECAL " .. d:GetFullName() .. " " .. d.Texture)
		end
		if d:IsA("TextLabel") or d:IsA("SurfaceGui") then
			table.insert(texts, "GUI " .. d:GetFullName() .. " " .. (d:IsA("TextLabel") and d.Text or ""))
		end
		if d:IsA("BasePart") then
			names[d.Name] = (names[d.Name] or 0) + 1
		end
	end
	local l = {}
	for k, v in cls do table.insert(l, k .. "=" .. v) end
	print("CLASSES", table.concat(l, " "))
	l = {}
	for k, v in names do table.insert(l, k .. "=" .. v) end
	print("PARTNAMES", table.concat(l, " "))
	for i, s in scripts do if i <= 40 then print("SCRIPT", s) end end
	for i, s in texts do if i <= 30 then print(s) end end
	local m = res:FindFirstChildWhichIsA("Model") or res
	local cf, size = m:GetBoundingBox()
	print("BBOX", size, cf.LookVector)
	-- dónde están las ruedas y asientos respecto al centro
	for _, d in m:GetDescendants() do
		local n = d.Name:lower()
		if d:IsA("BasePart") and (n:find("wheel") or n:find("seat") or n:find("headl") or n:find("light") or n=="fl" or n=="fr" or n=="rl" or n=="rr") then
			local p = cf:PointToObjectSpace(d.Position)
			print("POS", d:GetFullName(), d.ClassName, ("%.1f %.1f %.1f"):format(p.X, p.Y, p.Z), d.Size)
		end
	end
end
