-- Barrio playero (Caleb, 2026-12-28): construye el mapa y la Memoria en un servidor real y mide:
-- edificios puestos, garajes (caben los coches), árboles, y la NORMA "la calle se respeta siempre"
-- (ningún edificio ni garaje toca una calzada o una acera).
local services = game:GetService("ServerScriptService").Server.Services
local Library = require(services.LibraryService)
local t0 = os.clock()
local okb, err = pcall(require(services.MapService).build)
print("[Barrio] mapa", okb, err, ("%.1f s"):format(os.clock() - t0))
if Library.count() == 0 then
	pcall(Library.load)
end
workspace:SetAttribute("MapBuilt", true)
require(services.MemoriaService).start()
local edificios: Folder? = nil
for _ = 1, 120 do
	task.wait(1)
	edificios = workspace:FindFirstChild("Edificios") :: Folder?
	if edificios and workspace:FindFirstChild("Jardines") and #edificios:GetChildren() > 0 then
		task.wait(8)
		break
	end
end
assert(edificios, "sin carpeta Edificios")
local calles = {}
for _, p in workspace:GetDescendants() do
	if p:IsA("BasePart") and (p.Name == "Road" or p.Name == "Sidewalk") then
		table.insert(calles, p)
	end
end
local op = OverlapParams.new()
op.FilterType = Enum.RaycastFilterType.Include
op.FilterDescendantsInstances = calles
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { workspace.Terrain }
local nEd, nGar, pisan, flotan = 0, 0, 0, 0
for _, m in edificios:GetChildren() do
	if not m:IsA("Model") then
		continue
	end
	local cf, size = m:GetBoundingBox()
	local esGaraje = m.Name:sub(1, 7) == "Garaje_"
	local hits = {}
	if esGaraje then
		-- el acceso cruza la acera a propósito (vado): se mira el suelo y los antepechos
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") and (p.Name == "Suelo" or p.Name == "Antepecho") then
				for _, h in workspace:GetPartsInPart(p, op) do
					table.insert(hits, h)
				end
			end
		end
	else
		-- caja un poco más pequeña (las barandas y marquesinas pueden asomar sobre el césped)
		hits = workspace:GetPartBoundsInBox(cf, size - Vector3.new(2, 2, 2), op)
	end
	if esGaraje then
		nGar += 1
	else
		nEd += 1
	end
	if #hits > 0 then
		pisan += 1
		print("[Barrio] PISA LA CALLE", m.Name, #hits, hits[1].Name, tostring(hits[1].Position))
	end
	if not esGaraje then
		local bottom = cf.Position.Y - size.Y / 2
		local hit = workspace:Raycast(cf.Position + Vector3.new(0, 2000, 0), Vector3.new(0, -4000, 0), rp)
		local gy = if hit then hit.Position.Y else bottom
		local enPodio = m:GetAttribute("Memoria") and workspace.Memoria:FindFirstChild(m.Name)
		local sobre = if enPodio and (enPodio :: BasePart):GetAttribute("Parking") == "podio" then 48 else 0
		if math.abs(bottom - gy - sobre) > 3 then
			flotan += 1
			print("[Barrio] ALTURA", m.Name, ("base %.1f suelo %.1f (podio %d)"):format(bottom, gy, sobre))
		end
	else
		local rampas, libre = 0, math.huge
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") and p.Name == "Rampa" then
				rampas += 1
				libre = math.min(libre, p.Size.X)
			end
		end
		print(
			"[Barrio] garaje",
			m.Name,
			"rampas",
			rampas,
			"ancho",
			libre,
			"boca planta",
			m:GetAttribute("PlantaBoca")
		)
	end
end
local jard = workspace:FindFirstChild("Jardines")
print(
	("[Barrio] edificios %d, garajes %d, árboles/palmeras %d, PISAN LA CALLE %d, mal apoyados %d, piezas de calle %d, %.1f s"):format(
		nEd,
		nGar,
		if jard then #jard:GetChildren() else 0,
		pisan,
		flotan,
		#calles,
		os.clock() - t0
	)
)
