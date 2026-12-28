-- Prueba en servidor real (versión GUARDADA): el sistema de misiones arranca y el catálogo es válido.
local RS = game:GetService("ReplicatedStorage")
local SSS = game:GetService("ServerScriptService")
-- en estas sesiones los scripts del juego no arrancan solos: se arrancan los servicios a mano
require(RS.Shared.Net)
for _, n in { "DataService", "EconomyService", "MisionService" } do
	local ok, err = pcall(function()
		require(SSS.Server.Services[n]).start()
	end)
	print("start", n, ok, err)
end
local net = RS:FindFirstChild("Net")
print("Net.Mision:", net and net:FindFirstChild("Mision") ~= nil, "Net.MisionEstado:", net and net:FindFirstChild("MisionEstado") ~= nil)
local Catalogo = require(RS.Shared.Config.Misiones)
for _, c in Catalogo.CONJUNTOS do
	for _, m in c.misiones do
		local mod = m.modulo and SSS.Server.Misiones:FindFirstChild(m.modulo)
		print(("conjunto=%s mision=%s tipo=%s disponible=%s modulo=%s imagen=%s libreSinNada=%s"):format(
			c.nombre, m.nombre, m.tipo, tostring(m.disponible), tostring(mod ~= nil), tostring(m.imagen or c.imagen),
			tostring(Catalogo.desbloqueada(m.id, {}))))
		if mod then
			local ok, M = pcall(require, mod)
			print("  require", m.modulo, ok, ok and type(M.iniciar))
		end
	end
end
local ok, MS = pcall(require, SSS.Server.Services.MisionService)
print("MisionService:", ok, ok and type(MS.start))
print("desbloqueo tras Prólogo:", Catalogo.desbloqueada("theguest_2", { theguest_prologo = 1 }))
print("carpeta libre:", Catalogo.conjuntoLibre(Catalogo.CONJUNTOS[1], {}))
-- errores del arranque
for _, e in game:GetService("LogService"):GetLogHistory() do
	if e.messageType == Enum.MessageType.MessageError or e.message:find("no arrancó") then
		print("LOG:", e.message:sub(1, 200))
	end
end
print("FIN prueba misiones")
