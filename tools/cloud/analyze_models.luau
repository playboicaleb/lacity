-- Prueba: manzana piloto v2 (calle local nueva, edificios, plaza, parque, balcón, aparcamiento)
local _inv = { __IDS__ }
local SSS = game.ServerScriptService.Server.Services
local t0 = os.clock()
require(SSS.MapService).build()
print(("BUILD %.1f s"):format(os.clock() - t0))
task.wait()
local P = require(SSS.PilotBlock)
local function down(u, v)
	local x, z = P.toWorld(u, v)
	local r = workspace:Raycast(Vector3.new(x, 500, z), Vector3.new(0, -1000, 0))
	return r and r.Instance.Name or "nada", r and r.Position.Y or 0
end
-- calle nueva: eje u = 147 de la avenida (v 0) a la secundaria (v 413)
for v = -10, 420, 30 do
	local n, y = down(147, v)
	print("CALLE_NE", v, n, ("%.1f"):format(y))
end
for _, q in { { 0, 0, "avenida T1" }, { -291, 200, "acantilado" }, { 0, 413, "secundaria" }, { -342, 96, "balcon" }, { -165, 165, "plaza" }, { 0, 344, "parking" }, { -238, 200, "parque" }, { -80, 116, "pasaje" } } do
	local n, y = down(q[1], q[2])
	print("PUNTO", q[3], n, ("%.1f"):format(y))
end
local city = workspace:FindFirstChild("City")
local pb = city and city:FindFirstChild("PilotBlock")
if pb then
	local parts, models = 0, {}
	for _, d in pb:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	for _, m in pb:GetChildren() do
		if m:IsA("Model") and m:GetAttribute("PilotLot") then
			local cf, size = m:GetBoundingBox()
			local u, v = P.toLocal(cf.X, cf.Z)
			print("EDIFICIO", m:GetAttribute("PilotLot"), m.Name, m:GetAttribute("Use"), ("u=%.0f v=%.0f %.0fx%.0fx%.0f"):format(u, v, size.X, size.Z, size.Y))
		end
	end
	print("PILOTO piezas", parts)
end
local total = 0
for _, d in workspace:GetDescendants() do
	if d:IsA("BasePart") then
		total += 1
	end
end
print("PIEZAS total", total)
print("FIN")
