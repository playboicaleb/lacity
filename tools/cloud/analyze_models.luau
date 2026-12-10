-- Verifica el mapa publicado: lo construye en un servidor real y cuenta lo que hay.
local LogService = game:GetService("LogService")
local _ = { __IDS__ }
local warnings = {}
LogService.MessageOut:Connect(function(msg, kind)
	if kind == Enum.MessageType.MessageWarning or kind == Enum.MessageType.MessageError then
		table.insert(warnings, msg:sub(1, 160))
	end
end)
local t = os.clock()
local ok, err = pcall(function()
	require(game.ServerScriptService.Server.Services.MapService).build()
end)
print("BUILD", ok, err, ("%.1fs"):format(os.clock() - t))
local city = workspace:FindFirstChild("City")
local parts, byName = 0, {}
if city then
	for _, d in city:GetDescendants() do
		if d:IsA("BasePart") then parts += 1 end
		if d:IsA("BasePart") or d:IsA("Model") then
			if d.Parent and d.Parent.Name:sub(1, 5) == "Cell_" then byName[d.Name] = (byName[d.Name] or 0) + 1 end
		end
	end
	for _, c in city:GetChildren() do
		if c:GetAttribute("Special") then print("SPECIAL", c.Name, tostring(c:GetPivot().Position)) end
	end
end
local list = {}
for k, v in byName do table.insert(list, k .. "=" .. v) end
table.sort(list)
print("PARTS", parts)
print("TOP", table.concat(list, " "):sub(1, 1500))
for i, w in warnings do if i <= 25 then print("WARN", w) end end
