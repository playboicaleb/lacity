--!strict
-- Habla con el servidor de música. La clave nunca llega a los jugadores.
local HttpService = game:GetService("HttpService")
local Config = require(script.Parent.Compartido.Config)

local Servidor = {}

-- Devuelve la respuesta, o nil si el servidor o Spotify no responden.
function Servidor.pedir(userId: number, recurso: string, cuerpo: { [string]: any }?): any?
	local ok, resultado = pcall(function()
		local peticion: any = {
			Url = `{Config.Servidor}/v1/jugadores/{userId}/{recurso}`,
			Method = if cuerpo then "POST" else "GET",
			Headers = {
				["Content-Type"] = "application/json",
				["x-lacity-clave"] = HttpService:GetSecret(Config.Secreto),
			},
			Body = if cuerpo then HttpService:JSONEncode(cuerpo) else nil,
		}
		local r = HttpService:RequestAsync(peticion)
		if not r.Success then
			error(`respuesta {r.StatusCode}`)
		end
		return HttpService:JSONDecode(r.Body)
	end)
	if ok then
		return resultado
	end
	warn(`[Música] {resultado}`)
	return nil
end

return Servidor
