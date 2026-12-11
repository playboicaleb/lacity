-- Diagnóstico (código de la rama): ¿el mobiliario de Fallstreet queda bien apoyado en las aceras?
local _ = { __IDS__ }
local MapService = require(game.ServerScriptService.Server.Services.MapService)
MapService.build()
task.wait(3)
local NAMES = { Periodicos = true, Basurero1 = true, Basurero2 = true, Basurero3 = true, Maceta = true, Banca = true, MacetaArbol = true }
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
local n, byName, onSurf, gaps, bad = 0, {}, {}, {}, 0
local samples = {}
for _, m in workspace:GetDescendants() do
	if m:IsA("Model") and NAMES[m.Name] then
		n += 1
		byName[m.Name] = (byName[m.Name] or 0) + 1
		local cf, size = m:GetBoundingBox()
		local base = cf.Position.Y - size.Y / 2
		rp.FilterDescendantsInstances = { m }
		local h = workspace:Raycast(cf.Position + Vector3.new(0, size.Y, 0), Vector3.new(0, -size.Y - 30, 0), rp)
		local what = h and (h.Instance:IsA("Terrain") and ("Terrain:" .. h.Material.Name) or h.Instance.Name) or "nada"
		onSurf[what] = (onSurf[what] or 0) + 1
		if h then
			local g = base - h.Position.Y
			table.insert(gaps, g)
			if math.abs(g) > 0.6 then
				bad += 1
				if #samples < 8 then
					table.insert(samples, ("%s en %s gap=%.2f @ %.0f,%.0f"):format(m.Name, what, g, cf.Position.X, cf.Position.Z))
				end
			end
		end
		if #samples < 3 and size.Y > 12 then
			table.insert(samples, ("GRANDE %s %.1fx%.1fx%.1f"):format(m.Name, size.X, size.Y, size.Z))
		end
	end
end
table.sort(gaps)
local function q(p)
	return gaps[math.max(1, math.floor(#gaps * p))] or 0
end
print(("PROPS total=%d mal_apoyados(>0.6)=%d gap p5=%.2f p50=%.2f p95=%.2f"):format(n, bad, q(0.05), q(0.5), q(0.95)))
for k, v in byName do
	print("  tipo", k, v)
end
for k, v in onSurf do
	print("  sobre", k, v)
end
for _, s in samples do
	print("  ej", s)
end
