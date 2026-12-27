-- Memoria (Caleb, 2026-12-27): construye el mapa, crea las marcas invisibles de los edificios de
-- la playa, palmeras y arbustos, y comprueba que caen en tierra firme, fuera de las calles.
local services = game:GetService("ServerScriptService").Server.Services
local t0 = os.clock()
local okb, err = pcall(require(services.MapService).build)
print("[Memoria] mapa", okb, err, ("%.1f s"):format(os.clock() - t0))
task.wait()
require(services.MemoriaService).start()
local f
for _ = 1, 60 do
	f = workspace:FindFirstChild("Memoria")
	if f then
		break
	end
	task.wait(1)
end
if not f then
	print("[Memoria] NO se crearon marcas")
	return
end
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.FilterDescendantsInstances = { f }
params.IgnoreWater = false
local tipos, enCalle, enAgua, ys = {}, {}, {}, {}
local function probe(x, z)
	local hit = workspace:Raycast(Vector3.new(x, 1500, z), Vector3.new(0, -3000, 0), params)
	if not hit then
		return "nada"
	end
	if hit.Instance == workspace.Terrain then
		return if hit.Material == Enum.Material.Water then "agua" else "terreno"
	end
	return hit.Instance.Name
end
for _, p in f:GetChildren() do
	local t = p:GetAttribute("Tipo")
	tipos[t] = (tipos[t] or 0) + 1
	local pts = { p.Position }
	if t == "edificio" then
		local h = p.Size / 2
		for _, s in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) } do
			table.insert(pts, (p.CFrame * CFrame.new(h * s * 0.9)).Position)
		end
		local lo, hi = math.huge, -math.huge
		for _, q in pts do
			local hit = workspace:Raycast(Vector3.new(q.X, 1500, q.Z), Vector3.new(0, -3000, 0), params)
			if hit then
				lo, hi = math.min(lo, hit.Position.Y), math.max(hi, hit.Position.Y)
			end
		end
		table.insert(ys, ("%s y=%.0f desnivel=%.1f"):format(p.Name, p.Position.Y - p.Size.Y / 2, hi - lo))
	end
	for _, q in pts do
		local r = probe(q.X, q.Z)
		if r == "agua" then
			enAgua[t] = (enAgua[t] or 0) + 1
		elseif r ~= "terreno" then
			enCalle[t .. ":" .. r] = (enCalle[t .. ":" .. r] or 0) + 1
		end
	end
end
print("[Memoria] tipos", game:GetService("HttpService"):JSONEncode(tipos))
print("[Memoria] sobre agua", game:GetService("HttpService"):JSONEncode(enAgua))
print("[Memoria] sobre otra cosa", game:GetService("HttpService"):JSONEncode(enCalle))
for i = 1, #ys, 4 do
	print("[Memoria]", table.concat(ys, " | ", i, math.min(i + 3, #ys)))
end
