-- Mapa completo (Caleb, 2026-12-27) v2: construye el mapa y comprueba los datos del mapa/GPS:
-- grafo de calles (piezas conectadas, rutas), rejilla del suelo (rectángulos) y edificios.
local RS = game:GetService("ReplicatedStorage")
local services = game:GetService("ServerScriptService").Server.Services
local t0 = os.clock()
local okb, err = pcall(require(services.MapService).build)
print("[Mapa] mapa", okb, err, ("%.1f s"):format(os.clock() - t0))
task.wait()
require(services.MemoriaService).start()
task.wait(3)
local Mapa = require(services.MapaService)
t0 = os.clock()
Mapa.refresh()
print("[Mapa] refresh", ("%.1f s"):format(os.clock() - t0))
local Grafo = require(RS.Shared.Mapa.Grafo)
local Fondo = require(RS.Shared.Mapa.Fondo)
local roads, cruces = RS.MiniMap.Value, RS.MiniMapCruces.Value
print(
	"[Mapa] bytes calles",
	#roads,
	"cruces",
	#cruces,
	"fondo",
	#RS.MapaFondo.Value,
	"edif",
	#RS.MapaEdificios.Value
)
t0 = os.clock()
local g = Grafo.build(roads, cruces)
print(
	"[Mapa] grafo",
	#g.x,
	"nodos",
	#g.edges,
	"aristas",
	#g.segs,
	"tramos",
	#g.cruces,
	"cruces",
	("%.3f s"):format(os.clock() - t0)
)
local comps = Grafo.components(g)
-- nodos fuera de la pieza mayor
do
	local seen, stack = { [1] = true }, { 1 }
	local big = {}
	while #stack > 0 do
		local i = table.remove(stack)
		big[i] = true
		for _, o in g.adj[i] do
			if not seen[o] then
				seen[o] = true
				table.insert(stack, o)
			end
		end
	end
	local n = 0
	for i = 1, #g.x do
		if not big[i] then
			n += 1
			if n <= 6 then
				print("[Mapa] aparte", math.floor(g.x[i]), math.floor(g.z[i]), #g.adj[i])
			end
		end
	end
end
print(
	"[Mapa] piezas",
	#comps,
	"mayores",
	table.concat({ comps[1], comps[2] or 0, comps[3] or 0, comps[4] or 0, comps[5] or 0 }, ",")
)
local deg1 = 0
for i = 1, #g.x do
	if #g.adj[i] == 1 then
		deg1 += 1
		if deg1 <= 12 then
			print("[Mapa] suelto", math.floor(g.x[i]), math.floor(g.z[i]))
		end
	end
end
print("[Mapa] nodos sueltos", deg1)
print("[Mapa] limites", g.minX, g.maxX, g.minZ, g.maxZ)
local rng = Random.new(7)
for _ = 1, 8 do
	local a, b = rng:NextInteger(1, #g.x), rng:NextInteger(1, #g.x)
	t0 = os.clock()
	local pts, len = Grafo.route(g, g.x[a] + 30, g.z[a] + 20, g.x[b] - 15, g.z[b] + 40)
	local straight = math.sqrt((g.x[a] - g.x[b]) ^ 2 + (g.z[a] - g.z[b]) ^ 2)
	print(
		"[Mapa] ruta",
		pts and #pts or "NIL",
		math.floor(len),
		"recta",
		math.floor(straight),
		("%.1f ms"):format((os.clock() - t0) * 1000)
	)
end
local f = Fondo.parse(RS.MapaFondo.Value, { W = true })
local count = { L = 0, S = 0, G = 0 }
for _, r in f.rects do
	count[r.k] += 1
end
print("[Mapa] fondo", f.cols, "x", f.rows, "celda", f.cell, "rect L", count.L, "S", count.S, "G", count.G)
local ne, ent = 0, 0
for e in RS.MapaEdificios.Value:gmatch("[^;]+") do
	ne += 1
	if e:sub(-1) == "1" then
		ent += 1
	end
end
print("[Mapa] edificios", ne, "entrables", ent, RS.MapaEdificios.Value:sub(1, 120))

-- datos para el dibujo de prueba (trozos de 900 caracteres)
for _, name in { "MiniMap", "MiniMapCruces", "MapaFondo", "MapaEdificios" } do
	local v = RS[name].Value
	for k = 1, #v, 900 do
		print(("[D] %s %d %s"):format(name, k, v:sub(k, k + 899)))
	end
end
