-- Edificios de la playa (Caleb, 2026-12-27): construye el mapa, crea la Memoria y pone los 5 (v2)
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
				sa and sa.ColorMap ~= "" or false,
				"col",
				d.CanCollide,
				d.CollisionFidelity.Name
			)
		end
	end
end
