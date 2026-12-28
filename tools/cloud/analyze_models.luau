-- Mapa (Caleb, 2026-12-28) v5: como en el juego (Memoria y Mapa arrancan a la vez tras el mapa),
-- ¿el suelo del minimapa sale bien a los 2 s y más tarde?
local RS = game:GetService("ReplicatedStorage")
local services = game:GetService("ServerScriptService").Server.Services
require(services.MemoriaService).start()
require(services.MapaService).start()
local okb, err = pcall(require(services.MapService).build)
print("[Mapa] mapa", okb, err)
local function count(tag)
	local v = RS:FindFirstChild("MapaFondo")
	local c = {}
	for k, n in (v and v.Value or ""):gmatch("(%a)(%d+)") do
		c[k] = (c[k] or 0) + tonumber(n)
	end
	print("[Mapa]", tag, "W", c.W, "L", c.L, "S", c.S, "G", c.G)
end
task.wait(12)
count("a los 12 s")
task.wait(30)
count("a los 42 s")
task.wait(50)
count("a los 92 s")
-- revisión Polo Sport 2026-12-28
