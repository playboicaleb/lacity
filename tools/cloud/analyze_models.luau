-- Mapa (Caleb, 2026-12-28): el mapa solo dibuja edificios que existen (torres ya hechas y garajes).
local RS = game:GetService("ReplicatedStorage")
local services = game:GetService("ServerScriptService").Server.Services
local okb, err = pcall(require(services.MapService).build)
print("[Mapa] mapa", okb, err)
task.wait()
require(services.MemoriaService).start()
for _ = 1, 120 do
	local ed = workspace:FindFirstChild("Edificios")
	if ed and #ed:GetChildren() >= 10 then
		break
	end
	task.wait(1)
end
task.wait(5)
local Mapa = require(services.MapaService)
Mapa.refresh()
local ed = workspace:FindFirstChild("Edificios")
local garajes, torres = 0, 0
for _, m in (ed and ed:GetChildren() or {}) do
	if m:GetAttribute("Garaje") then
		garajes += 1
	elseif m:GetAttribute("Memoria") then
		torres += 1
	end
end
print("[Mapa] en el juego: torres", torres, "garajes", garajes)
local n, ent = 0, 0
for e in RS.MapaEdificios.Value:gmatch("[^;]+") do
	n += 1
	if e:sub(-1) == "1" then
		ent += 1
	end
end
print("[Mapa] en el mapa: huellas", n, "entrables", ent)
