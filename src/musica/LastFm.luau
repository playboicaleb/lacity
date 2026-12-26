--!strict
-- «Mi música» para todos los jugadores: lee en Last.fm lo que suena en la app del jugador
-- (Spotify, Apple Music…). Solo lectura: pausa y salta desde su propia app.
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")
local Config = require(script.Parent.Compartido.Config)

local almacen = DataStoreService:GetDataStore("LaCityMusica_v1")

local LastFm = {}

-- Nombres de usuario de Last.fm: 2-15 caracteres, empiezan por letra.
function LastFm.valido(usuario: any): boolean
	return type(usuario) == "string" and string.match(usuario, "^%a[%w_%-]+$") ~= nil and #usuario <= 15
end

function LastFm.cargar(userId: number): string?
	local ok, valor = pcall(function()
		return almacen:GetAsync(`lastfm_{userId}`)
	end)
	return if ok and LastFm.valido(valor) then valor else nil
end

function LastFm.guardar(userId: number, usuario: string?): boolean
	local ok, err = pcall(function()
		if usuario then
			almacen:SetAsync(`lastfm_{userId}`, usuario, { userId })
		else
			almacen:RemoveAsync(`lastfm_{userId}`)
		end
	end)
	if not ok then
		warn(`[Música] No se pudo guardar Last.fm de {userId}: {err}`)
	end
	return ok
end

-- Los títulos vienen de fuera de Roblox: se filtran como cualquier texto.
local filtrados: { [string]: string } = {}
local cuantos = 0
local function filtrar(texto: string, userId: number): string
	local clave = `{userId}:{texto}`
	if filtrados[clave] then
		return filtrados[clave]
	end
	local ok, limpio = pcall(function()
		return TextService:FilterStringAsync(texto, userId):GetNonChatStringForBroadcastAsync()
	end)
	local resultado = if ok then limpio else "###"
	cuantos += 1
	if cuantos > 2000 then
		table.clear(filtrados)
		cuantos = 1
	end
	filtrados[clave] = resultado
	return resultado
end

-- Devuelve { existe, sonando, cancion = { titulo, artista }? } o nil si no responde.
function LastFm.consultar(usuario: string, userId: number): any?
	local ok, r = pcall(function()
		local resp = HttpService:RequestAsync({
			Url = `{Config.Servidor}/v1/lastfm/{usuario}`,
			Method = "GET",
			Headers = { ["x-lacity-clave"] = HttpService:GetSecret(Config.Secreto) },
		})
		if not resp.Success then
			error(`respuesta {resp.StatusCode}`)
		end
		return HttpService:JSONDecode(resp.Body)
	end)
	if not ok then
		warn(`[Música] Last.fm: {r}`)
		return nil
	end
	if r.cancion then
		r.cancion.titulo = filtrar(tostring(r.cancion.titulo), userId)
		r.cancion.artista = filtrar(tostring(r.cancion.artista), userId)
	end
	return r
end

return LastFm
