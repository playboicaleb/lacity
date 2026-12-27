-- Correcciones (Caleb, 2026-12-27): calles otra vez con el asfalto gris de antes (zonas guardadas). Construye el mapa y
-- cuenta calzada, pintura y aceras por MaterialVariant: todo debe salir como antes (LaCity Asphalt Fresh).
local services = game:GetService("ServerScriptService").Server.Services
local MS = game:GetService("MaterialService")
for _, n in
	{
		"LaCity Asfalto Nuevo",
		"LaCity Asfalto Gastado",
		"LaCity Asfalto Costero",
		"LaCity Pintura Nueva",
		"LaCity Pintura Gastada",
		"LaCity Acera",
		"LaCity Acera Gastada",
	}
do
	local v = MS:FindFirstChild(n)
	print("[Zonas] variante", n, v ~= nil)
end
local t0 = os.clock()
local okb, err = pcall(require(services.MapService).build)
print("[Zonas] mapa", okb, err, ("%.1f s"):format(os.clock() - t0))
task.wait()
local count: { [string]: number } = {}
local total = 0
for _, p in workspace:GetDescendants() do
	if
		p:IsA("BasePart")
		and (p.Name == "Road" or p.Name == "Paint" or p.Name == "Sidewalk" or p.Name == "Wear")
	then
		local k = p.Name .. " · " .. (if p.MaterialVariant ~= "" then p.MaterialVariant else p.Material.Name)
		count[k] = (count[k] or 0) + 1
		total += 1
	end
end
local keys = {}
for k in count do
	table.insert(keys, k)
end
table.sort(keys)
for _, k in keys do
	print("[Zonas]", k, count[k])
end
print("[Zonas] piezas de calle", total)
