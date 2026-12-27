-- Torres de tamaño A con garaje (v8, 2026-12-27): desnivel bajo las huellas, garajes y rampas.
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
	local placed = 0
	for _, m in (ed and ed:GetChildren() or {}) do
		if m:GetAttribute("Memoria") then
			placed += 1
		end
	end
	if placed >= 5 then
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
			local hs = {}
			for _, k in { { 0, 0 }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 }, { 0, 1.2 }, { 0, -1.2 } } do
				local q = (p.CFrame * CFrame.new(p.Size.X * 0.45 * k[1], 0, p.Size.Z * 0.45 * k[2])).Position
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Include
				rp.FilterDescendantsInstances = { workspace.Terrain }
				local h = workspace:Raycast(Vector3.new(q.X, 1500, q.Z), Vector3.new(0, -3000, 0), rp)
				table.insert(hs, h and ("%.1f"):format(h.Position.Y) or "x")
			end
			print("[Pad] desnivel alto", p.Name, d, "c,++,-+,+-,--,z+,z-:", table.concat(hs, " "))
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
	if m:IsA("Model") and not m:GetAttribute("Garaje") and mem:FindFirstChild(m.Name) then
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
for _, id in { "F27-04", "F28-04" } do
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
local garajes, piezas = 0, 0
for _, m in ed:GetChildren() do
	if m:GetAttribute("Garaje") then
		garajes += 1
		piezas += #m:GetChildren()
	end
end
print("[Pad] garajes", garajes, "piezas", piezas)
local slopes = {}
for _, m in ed:GetChildren() do
	local acc = m:GetAttribute("Garaje") and m:FindFirstChild("Acceso")
	if acc then
		table.insert(
			slopes,
			("%s:p%d/%.0f°"):format(
				m:GetAttribute("Garaje"),
				m:GetAttribute("PlantaBoca") or -1,
				math.deg(math.asin(math.abs(acc.CFrame.LookVector.Y)))
			)
		)
	end
end
print("[Pad] accesos", table.concat(slopes, " "))
-- prueba de conducción: un rayo baja por cada rampa del primer garaje (¿hay suelo continuo?)
local g1 = nil
for _, m in ed:GetChildren() do
	if m:GetAttribute("Garaje") then
		g1 = m
		break
	end
end
if g1 then
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { g1 }
	local rows = {}
	for _, r in g1:GetChildren() do
		if r.Name == "Rampa" then
			local cf, sz = r.CFrame, r.Size
			local hits = {}
			for t = -0.5, 0.5, 0.125 do
				local p = (cf * CFrame.new(0, 0, t * sz.Z)).Position
				local hit = workspace:Raycast(p + Vector3.new(0, 4, 0), Vector3.new(0, -8, 0), rp)
				table.insert(hits, hit and ("%.1f"):format(hit.Position.Y - p.Y) or "x")
			end
			table.insert(rows, table.concat(hits, ","))
		end
	end
	print("[Pad] rampas", g1.Name, table.concat(rows, " | "))
	local acc = g1:FindFirstChild("Acceso")
	if acc then
		print(
			"[Pad] acceso",
			("%.1f x %.1f, inclinación %.1f°"):format(
				acc.Size.X,
				acc.Size.Z,
				math.deg(math.asin(acc.CFrame.LookVector.Y))
			)
		)
	end
end
local mini = game:GetService("ReplicatedStorage"):FindFirstChild("MiniMap")
print("[Pad] minimapa", mini and #mini.Value or 0)
