-- Edificios sin flotar y aparcamiento (v3: rejilla de diagnóstico) (Caleb, 2026-12-27): construye el mapa con el terreno llano
-- bajo cada huella y la calle de servicio, y mide el desnivel de las 61 huellas y los 5 edificios.
local services = game:GetService("ServerScriptService").Server.Services
local t0 = os.clock()
local okb, err = pcall(require(services.MapService).build)
print("[Pad] mapa", okb, err, ("%.1f s"):format(os.clock() - t0))
task.wait()
require(services.MemoriaService).start()
local ed
for _ = 1, 120 do
	ed = workspace:FindFirstChild("Edificios")
	if ed and #ed:GetChildren() >= 6 then
		break
	end
	task.wait(1)
end
local mem = workspace:FindFirstChild("Memoria")
local maxD, sumD, n, over2 = 0, 0, 0, 0
for _, p in mem:GetChildren() do
	if p:GetAttribute("Tipo") == "edificio" then
		local d = p:GetAttribute("Desnivel") or 0
		maxD = math.max(maxD, d)
		sumD += d
		n += 1
		if d > 2 then
			over2 += 1
			print("[Pad] desnivel alto", p.Name, d)
		end
	end
end
print(
	("[Pad] huellas %d, desnivel medio %.2f, máximo %.2f, >2 studs: %d"):format(
		n,
		sumD / math.max(n, 1),
		maxD,
		over2
	)
)
-- hueco bajo cada edificio colocado: rayos en una rejilla bajo la planta baja
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { workspace.Terrain }
for _, m in ed:GetChildren() do
	if m:IsA("Model") then
		local p = mem:FindFirstChild(m.Name)
		local base = p.Position.Y - p.Size.Y / 2
		local worst = 0
		for a = -0.45, 0.45, 0.15 do
			for b = -0.45, 0.45, 0.15 do
				local q = (p.CFrame * CFrame.new(p.Size.X * a, 0, p.Size.Z * b)).Position
				local hit =
					workspace:Raycast(Vector3.new(q.X, base + 50, q.Z), Vector3.new(0, -200, 0), params)
				if hit then
					worst = math.max(worst, base - hit.Position.Y)
				end
			end
		end
		print(
			("[Pad] %s hueco máximo bajo el edificio %.2f studs, zócalo %s"):format(
				m.Name,
				worst,
				tostring(m:FindFirstChild("Zocalo") ~= nil)
			)
		)
	end
end
-- diagnóstico: alturas del terreno en una rejilla 5x5 sobre las huellas con más desnivel
local anyp = RaycastParams.new()
anyp.FilterType = Enum.RaycastFilterType.Exclude
anyp.FilterDescendantsInstances = { mem, ed }
for _, id in { "F27-04", "F28-04", "F27-17" } do
	local p = mem:FindFirstChild(id)
	local base = p.Position.Y - p.Size.Y / 2
	for b = -0.5, 0.51, 0.25 do
		local row = {}
		for a = -0.5, 0.51, 0.25 do
			local q = (p.CFrame * CFrame.new(p.Size.X * a, 0, p.Size.Z * b)).Position
			local hit = workspace:Raycast(Vector3.new(q.X, base + 60, q.Z), Vector3.new(0, -200, 0), params)
			local top = workspace:Raycast(Vector3.new(q.X, base + 60, q.Z), Vector3.new(0, -200, 0), anyp)
			table.insert(
				row,
				("%.1f%s"):format(
					hit and hit.Position.Y - base or -99,
					top and top.Instance ~= workspace.Terrain and ("(" .. top.Instance.Name .. ")") or ""
				)
			)
		end
		print("[Pad] rejilla", id, ("z=%.2f"):format(b), table.concat(row, " "))
	end
end
local ap = ed:FindFirstChild("Aparcamiento")
print("[Pad] plazas", ap and #ap:GetChildren() // 2 or 0)
local mini = game:GetService("ReplicatedStorage"):FindFirstChild("MiniMap")
print("[Pad] minimapa", mini and #mini.Value or 0)
