-- Reforma de calles (Caleb, 2026-12-22): construye la ciudad con el trazado nuevo en un servidor
-- real, mide la construcción y vuelca una planta compacta (calles, parcelas, alturas) para
-- compararla con el boceto v5e (tools/reforma/comparar.py).
local services = game:GetService("ServerScriptService").Server.Services
local http = game:GetService("HttpService")
require(services.LibraryService).load()
local map = require(services.MapService)
map.layout = "reforma"
local t0 = os.clock()
local ok, err = pcall(map.build)
print("[Reforma] build", ok, err, ("%.1f s"):format(os.clock() - t0))
task.wait()

local city = workspace:FindFirstChild("City")
local parts, plots, roads, edges = 0, 0, 0, 0
local uses = {}
for _, v in (city and city:GetDescendants() or {}) do
	if v:IsA("BasePart") then
		parts += 1
		if v.Name == "Road" then
			roads += 1
		elseif v.Name == "PlotEdge" then
			edges += 1
		end
	elseif v.Name == "Plot" then
		plots += 1
		local u = v:GetAttribute("Use") or "?"
		uses[u] = (uses[u] or 0) + 1
	end
end
print("[Reforma] piezas", parts, "asfalto", roads, "parcelas", plots, "bordillos", edges)
print("[Reforma] parcelas por uso", http:JSONEncode(uses))
local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
print("[Reforma] aparición", spawn and tostring(spawn.Position))

-- planta: tramos de la malla (x1,z1,y1,x2,z2,y2,ancho) y parcelas (x,z,sx,sz,giro,suelo)
local out = { segs = {}, plots = {}, airport = {} }
local mesh = map.lastMesh
for _, s in (mesh and mesh.segs or {}) do
	table.insert(out.segs, {
		math.round(s.a[1]),
		math.round(s.a[3]),
		math.round(s.a[2] * 10) / 10,
		math.round(s.b[1]),
		math.round(s.b[3]),
		math.round(s.b[2] * 10) / 10,
		math.round(s.hwA + s.hwB),
	})
end
local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Include
ray.FilterDescendantsInstances = { workspace.Terrain }
for _, plot in (city and city:GetDescendants() or {}) do
	if plot.Name == "Plot" and plot:IsA("Model") then
		local size = plot:GetAttribute("Size") :: Vector3
		local pivot = plot:GetBoundingBox()
		local hit = workspace:Raycast(pivot.Position + Vector3.new(0, 400, 0), Vector3.new(0, -900, 0), ray)
		table.insert(out.plots, {
			math.round(pivot.X),
			math.round(pivot.Z),
			math.round(size.X),
			math.round(size.Z),
			plot:GetAttribute("Rot"),
			hit and math.round(hit.Position.Y) or -999,
			plot:GetAttribute("Use") or "",
		})
	end
end
local airport = city and city:FindFirstChild("Aeropuerto", true)
if airport then
	for _, p in airport:GetChildren() do
		if p:IsA("BasePart") then
			table.insert(
				out.airport,
				{ p.Name, math.round(p.Position.X), math.round(p.Position.Z), math.round(p.Position.Y) }
			)
		end
	end
end
-- alturas del terreno cada 96 studs en toda la ciudad (para ver acantilados y la zona nueva)
local grid = {}
for z = -4600, 4600, 96 do
	local row = {}
	for x = -4800, 7400, 96 do
		local hit = workspace:Raycast(Vector3.new(x, 600, z), Vector3.new(0, -1000, 0), ray)
		table.insert(row, hit and math.round(hit.Position.Y) or -99)
	end
	table.insert(grid, row)
end
out.terrain = grid
local data = http:JSONEncode(out)
print("[Reforma] planta", #data, "caracteres", #out.segs, "tramos", #out.plots, "parcelas")
local size = 3000
for i = 1, #data, size do
	print(("PLAN:%d:%s"):format((i - 1) // size, data:sub(i, i + size - 1)))
end
print("[Reforma] fin")
