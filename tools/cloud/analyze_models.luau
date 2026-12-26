-- Música / Spotify (2026-12-25): comprueba en un servidor real que LaCityMusica arranca,
-- que las emisoras salen de la radio, que el secreto existe y que el servidor de música responde.
-- Nunca imprime el valor del secreto.
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
task.wait(3)
local carpeta = RS:FindFirstChild("LaCityMusica")
print("[Música] carpeta en ReplicatedStorage:", carpeta ~= nil)
print(
	"[Música] remotos:",
	carpeta and carpeta:FindFirstChild("Estado") ~= nil,
	carpeta and carpeta:FindFirstChild("Accion") ~= nil
)
local cfg = carpeta and carpeta:FindFirstChild("Config")
	or game:GetService("ServerScriptService").LaCityMusica.Compartido.Config
local ok, Config = pcall(require, cfg)
print("[Música] Config carga:", ok, if ok then "" else tostring(Config))
if ok then
	print("[Música] VentaAbierta:", Config.VentaAbierta)
	for _, e in Config.Emisoras do
		local nombres = {}
		for _, c in e.Canciones do
			table.insert(nombres, c.Titulo)
		end
		print("[Música] emisora", e.Nombre, #e.Canciones, table.concat(nombres, " | "))
	end
end
print("[Música] HttpEnabled:", Http.HttpEnabled)
local okS, secreto = pcall(function()
	return Http:GetSecret("LACITY_MUSICA")
end)
print("[Música] secreto LACITY_MUSICA existe:", okS, if okS then "" else tostring(secreto))
-- Sin clave el servidor debe rechazar (401/403): así se ve que responde.
local okA, r = pcall(function()
	return Http:RequestAsync({
		Url = "https://lacity-musica.demenciaemail.workers.dev/v1/jugadores/1/sonando",
		Method = "GET",
	})
end)
print("[Música] servidor sin clave:", okA, if okA then r.StatusCode else tostring(r))
if okS then
	local okB, r2 = pcall(function()
		return Http:RequestAsync({
			Url = "https://lacity-musica.demenciaemail.workers.dev/v1/jugadores/8994184117/sonando",
			Method = "GET",
			Headers = { ["x-lacity-clave"] = secreto },
		})
	end)
	print("[Música] servidor con clave:", okB, if okB then `{r2.StatusCode} {r2.Body}` else tostring(r2))
	local okC, r3 = pcall(function()
		return Http:RequestAsync({
			Url = "https://lacity-musica.demenciaemail.workers.dev/v1/jugadores/8994184117/biblioteca",
			Method = "GET",
			Headers = { ["x-lacity-clave"] = secreto },
		})
	end)
	print(
		"[Música] id duphreeh:",
		pcall(function()
			return game:GetService("Players"):GetUserIdFromNameAsync("duphreeh")
		end)
	)
	print(
		"[Música] biblioteca:",
		okC,
		if okC then `{r3.StatusCode} {string.sub(r3.Body, 1, 300)}` else tostring(r3)
	)
end
