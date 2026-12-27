-- Edificios de la playa (Caleb, 2026-12-27): construye el mapa, crea la Memoria y pone los 5 (v4: la piscina debe salir con z > 0, hacia el mar)
-- edificios subidos en sus marcas. Comprueba que encajan y qué trae cada malla.
local services = game:GetService("ServerScriptService").Server.Services
local okb, err = pcall(require(services.MapService).build)
print("[Edif] mapa", okb, err)
task.wait()
require(services.MemoriaService).start()
local ed
for _ = 1, 90 do
	ed = workspace:FindFirstChild("Edificios")
	if ed and #ed:GetChildren() >= 5 then
		break
	end
	task.wait(1)
end
local mem = workspace:FindFirstChild("Memoria")
for _, m in (ed and ed:GetChildren() or {}) do
	local p = mem:FindFirstChild(m.Name)
	local cf, size = m:GetBoundingBox()
	print(
		"[Edif]",
		m.Name,
		("centro a %.1f studs de la marca, tamaño %s vs marca %s, suelo %.1f"):format(
			(cf.Position - p.Position).Magnitude,
			tostring(size),
			tostring(p.Size),
			p.Position.Y - p.Size.Y / 2
		)
	)
end
-- orientación: el ala de balcones de la torre de cristal está en +x del modelo
local tc = ed and ed:FindFirstChild("F27-00")
if tc then
	local p = mem:FindFirstChild("F27-00")
	for _, d in tc:GetDescendants() do
		if d:IsA("BasePart") and (d.Name:find("acento") or d.Name:find("piscina")) then
			print("[Edif] eje", d.Name, tostring(p.CFrame:PointToObjectSpace(d.Position)))
		end
	end
	local _, size = tc:GetBoundingBox()
	local cf = tc:GetBoundingBox()
	print("[Edif] base modelo", cf.Position.Y - size.Y / 2, "base marca", p.Position.Y - p.Size.Y / 2)
end
local one = ed and ed:FindFirstChild("F27-04")
if one then
	for _, d in one:GetDescendants() do
		if d:IsA("MeshPart") then
			local sa = d:FindFirstChildWhichIsA("SurfaceAppearance")
			print(
				"[Edif] pieza",
				d.Name,
				tostring(d.Color),
				d.Material.Name,
				"T",
				d.Transparency,
				"tex",
				d.TextureID ~= "",
				"SA",
				sa ~= nil,
				"col",
				d.CanCollide,
				d.CollisionFidelity.Name
			)
		end
	end
end
