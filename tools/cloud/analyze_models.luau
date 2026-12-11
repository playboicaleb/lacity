-- Diagnostico (codigo de la rama): texturas realistas por superficie.
local _ = { __IDS__ }
local t0 = os.clock()
require(game.ServerScriptService.Server.Services.MapService).build()
print("BUILD", os.clock() - t0)
local count = {}
for _, d in workspace.City:GetDescendants() do
	if d:IsA("BasePart") then
		local k = d.Name .. "|" .. d.Material.Name .. "|" .. d.MaterialVariant
		count[k] = (count[k] or 0) + 1
	end
end
for k, v in count do
	if v > 200 then
		print("USO", k, v)
	end
end
