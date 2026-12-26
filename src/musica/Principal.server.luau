--!strict
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Accesos = require(script.Parent.Accesos)
local Config = require(script.Parent.Compartido.Config)
local Credito = require(script.Parent.Credito)
local Fichas = require(script.Parent.Fichas)
local LastFm = require(script.Parent.LastFm)
local Pases = require(script.Parent.Pases)
local Servidor = require(script.Parent.Servidor)

local CONSULTA = 2 -- segundos entre consultas a Spotify por jugador (máx. 6 cuentas)
local FALLOS_PARA_AVISAR = 3
local CONSULTA_LASTFM = 10 -- Last.fm tarda unos segundos en enterarse de cada canción

type Sesion = {
	comprado: boolean?,
	vinculado: boolean,
	dispositivo: any,
	consultado: boolean?, -- ya se preguntó a Spotify al menos una vez
	caido: boolean,
	fallos: number,
	cancion: any?,
	sonando: boolean,
	aleatorio: boolean,
	ocupado: boolean,
	precios: { [number]: number },
	-- «Mi música» con Last.fm (todos los jugadores).
	lf: { usuario: string?, existe: boolean?, sonando: boolean, cancion: any?, cargado: boolean },
}
local sesiones: { [Player]: Sesion } = {}
local vigilarLastFm: (Player, Sesion) -> ()

local compartido = script.Parent.Compartido
local estado = Instance.new("RemoteEvent")
estado.Name = "Estado"
estado.Parent = compartido
local accion = Instance.new("RemoteFunction")
accion.Name = "Accion"
accion.Parent = compartido

local function esTester(player: Player): boolean
	-- En Studio quien prueba siempre entra (hace falta igual su cuenta en la app de Spotify).
	return table.find(Config.Testers, player.UserId) ~= nil
		or Accesos.tiene(player.UserId)
		or RunService:IsStudio()
end

local function tieneAcceso(player: Player, s: Sesion): boolean
	local f = Fichas.ver(player.UserId)
	return not Config.SpotifyRetirado
		and f ~= nil
		and not f.acreditado
		and (s.comprado == true or esTester(player))
end

local function enviar(player: Player)
	local s = sesiones[player]
	if not s then
		return
	end
	local f = Fichas.ver(player.UserId)
	local acceso = tieneAcceso(player, s)
	local canje = {}
	if f and (f.credito > 0 or next(f.reclamados)) then
		for _, pase in Config.PasesCanje do
			table.insert(canje, {
				Id = pase.Id,
				Nombre = pase.Nombre,
				Precio = s.precios[pase.Id],
				Reclamado = f.reclamados[tostring(pase.Id)] == true,
			})
		end
	end
	estado:FireClient(player, {
		listo = f ~= nil,
		retirado = Config.SpotifyRetirado,
		acceso = acceso,
		aceptado = f ~= nil and f.termino >= Config.VersionTermino,
		vinculado = s.vinculado,
		comprobando = acceso and not s.consultado,
		caido = s.caido,
		cancion = if acceso then s.cancion else nil,
		dispositivo = if acceso then s.dispositivo else nil,
		sonando = s.sonando,
		aleatorio = s.aleatorio,
		-- Solo se vende a quien ya conectó su cuenta, para que nadie pague sin poder usarlo.
		puedeComprar = Config.VentaAbierta
			and Config.PaseSpotify ~= 0
			and not Config.SpotifyRetirado
			and s.comprado == false
			and s.vinculado
			and not esTester(player),
		credito = if f then f.credito else 0,
		canje = canje,
		favoritas = if f then f.favoritas else {},
		-- Desbloquear Spotify sin pagar (versión de prueba): solicitud y aprobación.
		solicitado = Accesos.solicitado(player.UserId),
		admin = Accesos.esAdmin(player.UserId),
		solicitudes = if Accesos.esAdmin(player.UserId) then Accesos.solicitudes() else {},
		libres = Accesos.libres(),
		-- Spotify solo sale a los testers hasta que Spotify dé el acceso ampliado (VentaAbierta).
		tester = esTester(player),
		ventaAbierta = Config.VentaAbierta,
		lastfm = {
			activo = LastFm.activo(),
			cargado = s.lf.cargado,
			usuario = s.lf.usuario,
			existe = s.lf.existe,
			sonando = s.lf.sonando,
			cancion = s.lf.cancion,
		},
	})
end

local function consultar(player: Player, s: Sesion)
	local r = Servidor.pedir(player.UserId, "sonando")
	s.consultado = true
	if r then
		s.fallos = 0
		s.caido = false
		s.vinculado = r.vinculado == true
		s.sonando = r.sonando == true
		s.cancion = r.cancion
		s.dispositivo = r.dispositivo
		s.aleatorio = r.aleatorio == true
	else
		s.fallos += 1
		if s.fallos >= FALLOS_PARA_AVISAR then
			s.caido = true
			s.sonando = false
			s.cancion = nil
		end
	end
	enviar(player)
end

local function cargarPrecios(s: Sesion)
	for _, pase in Config.PasesCanje do
		local precio = Pases.precio(pase.Id)
		if precio then
			s.precios[pase.Id] = precio
		end
	end
end

local function registrarCompra(player: Player)
	local precio = Pases.precio(Config.PaseSpotify) or Config.PrecioSpotify
	Fichas.cambiar(player.UserId, function(f)
		return Credito.registrarCompra(f, precio)
	end)
end

local function consultarLastFm(player: Player, s: Sesion)
	local usuario = s.lf.usuario
	if not usuario then
		return
	end
	local r = LastFm.consultar(usuario, player.UserId)
	if r and s.lf.usuario == usuario then
		s.lf.existe = r.existe == true
		s.lf.sonando = r.sonando == true
		s.lf.cancion = r.cancion
		enviar(player)
	end
end

function vigilarLastFm(player: Player, s: Sesion)
	s.lf.usuario = LastFm.cargar(player.UserId)
	s.lf.cargado = true
	enviar(player)
	while sesiones[player] == s do
		if LastFm.activo() then
			consultarLastFm(player, s)
		end
		task.wait(if s.lf.usuario then CONSULTA_LASTFM else 5)
	end
end

local function alEntrar(player: Player)
	if sesiones[player] then
		return
	end
	local s: Sesion = {
		comprado = nil,
		vinculado = false,
		caido = false,
		fallos = 0,
		cancion = nil,
		sonando = false,
		aleatorio = false,
		ocupado = false,
		precios = {},
		lf = { sonando = false, cargado = false },
	}
	sesiones[player] = s
	task.spawn(vigilarLastFm, player, s)

	local f = Fichas.cargar(player.UserId)
	while sesiones[player] and not f do
		enviar(player)
		task.wait(30)
		f = Fichas.cargar(player.UserId)
	end
	s.comprado = Pases.comprado(player, Config.PaseSpotify)
	while sesiones[player] and s.comprado == nil do
		enviar(player)
		task.wait(15)
		s.comprado = Pases.comprado(player, Config.PaseSpotify)
	end
	if not sesiones[player] then
		Fichas.soltar(player.UserId)
		return
	end

	-- También cubre a quien compró el pase fuera del juego.
	if s.comprado and f and not f.compra then
		registrarCompra(player)
	end
	if Config.SpotifyRetirado then
		-- Si el guardado falla se vuelve a intentar: el crédito no se puede perder.
		while sesiones[player] and s.comprado do
			local actual = Fichas.ver(player.UserId)
			if actual and actual.acreditado then
				break
			end
			if
				not Fichas.cambiar(player.UserId, function(ficha)
					return Credito.acreditar(ficha, Config.PrecioSpotify)
				end)
			then
				task.wait(10)
			end
		end
		cargarPrecios(s)
		enviar(player)
		return
	end
	if f and f.credito > 0 then
		cargarPrecios(s)
	end
	enviar(player)

	while sesiones[player] do
		local acceso = tieneAcceso(player, s)
		if acceso or Config.VentaAbierta then
			consultar(player, s)
		end
		-- Roblox permite 500 consultas por minuto en cada servidor: solo va rápido
		-- quien está usando Spotify.
		task.wait(if acceso and s.vinculado and not s.caido then CONSULTA else 30)
	end
end

local ACCIONES: { [string]: (Player, Sesion, any) -> ...any } = {}

-- usuario = nombre de Last.fm, o "" para quitarlo.
function ACCIONES.lastfm(player, s, usuario)
	if usuario ~= "" and not LastFm.valido(usuario) then
		return false, "Ese usuario no vale. Escríbelo tal cual sale en Last.fm."
	end
	local nuevo = if usuario == "" then nil else usuario
	if not LastFm.guardar(player.UserId, nuevo) then
		return false, "No se pudo guardar. Inténtalo otra vez."
	end
	s.lf = { usuario = nuevo, sonando = false, cargado = true }
	consultarLastFm(player, s)
	if nuevo and s.lf.existe == false then
		LastFm.guardar(player.UserId, nil)
		s.lf = { sonando = false, cargado = true }
		enviar(player)
		return false, "Last.fm no conoce ese usuario. Revisa cómo se escribe."
	end
	enviar(player)
	return true
end

function ACCIONES.aceptar(player, _s, version)
	if version ~= Config.VersionTermino or Config.SpotifyRetirado then
		return false, "El término cambió. Vuelve a entrar para leerlo."
	end
	local f = Fichas.ver(player.UserId)
	if not f then
		return false, "Tus datos todavía están cargando."
	end
	if f.termino < version then
		if
			not Fichas.cambiar(player.UserId, function(ficha)
				return Credito.aceptar(ficha, version)
			end)
		then
			return false, "No se pudo guardar. Inténtalo otra vez."
		end
	end
	return true
end

function ACCIONES.solicitar(player, s)
	if tieneAcceso(player, s) or Config.SpotifyRetirado then
		return false
	end
	if Accesos.solicitado(player.UserId) or Accesos.solicitar(player.UserId, player.DisplayName) then
		return true, "Listo. Te avisamos aquí cuando tengas acceso."
	end
	return false, "No se pudo enviar. Inténtalo otra vez."
end

function ACCIONES.decidir(player, _s, dato)
	if not Accesos.esAdmin(player.UserId) or type(dato) ~= "table" or type(dato.id) ~= "number" then
		return false
	end
	if not Accesos.decidir(dato.id, dato.dar == true) then
		return false,
			if dato.dar then "No quedan cupos o ya no está la solicitud." else "Ya no está la solicitud."
	end
	local otro = Players:GetPlayerByUserId(dato.id)
	if otro then
		enviar(otro)
	end
	return true, if dato.dar then "Acceso dado." else "Solicitud descartada."
end

function ACCIONES.comprar(player, s)
	local f = Fichas.ver(player.UserId)
	if
		not Config.VentaAbierta
		or Config.PaseSpotify == 0
		or Config.SpotifyRetirado
		or not f
		or f.termino < Config.VersionTermino
		or not s.vinculado
		or s.caido
		or s.comprado ~= false
	then
		return false, "El pase no está disponible ahora."
	end
	MarketplaceService:PromptGamePassPurchase(player, Config.PaseSpotify)
	return true
end

local MENSAJES = {
	sin_dispositivo = "Abre la app de Spotify en tu iPhone, pon una canción y vuelve.",
	no_permitido = "Spotify no permite ese control en tu cuenta. Hace falta Premium.",
	sin_vincular = "Tu Spotify no está conectado.",
}
local CONTROLES = { reproducir = true, pausar = true, siguiente = true, anterior = true }

function ACCIONES.controlar(player, s, cual)
	local f = Fichas.ver(player.UserId)
	if type(cual) ~= "string" or not CONTROLES[cual] then
		return false
	end
	if not tieneAcceso(player, s) or not f or f.termino < Config.VersionTermino then
		return false, "Primero acepta el término."
	end
	local r = Servidor.pedir(player.UserId, "control", { accion = cual })
	if not r then
		return false, "Spotify no responde. Puedes usar la radio."
	end
	if not r.ok then
		return false, MENSAJES[r.error] or "Spotify no aceptó el cambio."
	end
	-- Spotify tarda un poco en reflejar el cambio: se mira enseguida y otra vez después.
	for _, espera in { 0.4, 1.5 } do
		task.delay(espera, function()
			if sesiones[player] then
				consultar(player, s)
			end
		end)
	end
	return true
end

local function esPlaylist(id: any): boolean
	return type(id) == "string" and #id >= 10 and #id <= 40 and string.match(id, "^%w+$") ~= nil
end

local function puedeControlar(player: Player, s: Sesion): (boolean, string?)
	local f = Fichas.ver(player.UserId)
	if not tieneAcceso(player, s) or not f or f.termino < Config.VersionTermino then
		return false, "Primero acepta el término."
	end
	return true
end

-- Devuelve (true, datos) con tus playlists y las recientes.
function ACCIONES.biblioteca(player, s)
	local ok, motivo = puedeControlar(player, s)
	if not ok then
		return false, motivo
	end
	local r = Servidor.pedir(player.UserId, "biblioteca")
	if not r then
		return false, "Spotify no responde. Inténtalo otra vez."
	end
	return true, r
end

function ACCIONES.playlist(player, s, id)
	local ok, motivo = puedeControlar(player, s)
	if not ok or not esPlaylist(id) then
		return false, motivo
	end
	local r = Servidor.pedir(player.UserId, `playlist?id={id}`)
	if not r then
		return false, "Spotify no responde. Inténtalo otra vez."
	end
	return true, r
end

local function tras(player: Player, s: Sesion, r: any): (boolean, string?)
	if not r then
		return false, "Spotify no responde. Inténtalo otra vez."
	end
	if not r.ok then
		if r.error == "dj" then
			return false, "Spotify no deja poner el DJ desde aquí. Ábrelo en tu app."
		end
		return false, MENSAJES[r.error] or "Spotify no aceptó el cambio."
	end
	-- Spotify tarda un poco en reflejar el cambio: se mira enseguida y otra vez después.
	for _, espera in { 0.4, 1.5 } do
		task.delay(espera, function()
			if sesiones[player] then
				consultar(player, s)
			end
		end)
	end
	return true
end

-- dato = { playlist = id | "dj", posicion = número?, aleatorio = boolean? }
function ACCIONES.poner(player, s, dato)
	local ok, motivo = puedeControlar(player, s)
	if not ok or type(dato) ~= "table" then
		return false, motivo
	end
	if dato.playlist ~= "dj" and not esPlaylist(dato.playlist) then
		return false
	end
	local posicion = if type(dato.posicion) == "number"
		then math.clamp(math.floor(dato.posicion), 0, 9999)
		else nil
	local aleatorio = if type(dato.aleatorio) == "boolean" then dato.aleatorio else nil
	return tras(
		player,
		s,
		Servidor.pedir(
			player.UserId,
			"poner",
			{ playlist = dato.playlist, posicion = posicion, aleatorio = aleatorio }
		)
	)
end

function ACCIONES.aleatorio(player, s, activo)
	local ok, motivo = puedeControlar(player, s)
	if not ok or type(activo) ~= "boolean" then
		return false, motivo
	end
	return tras(player, s, Servidor.pedir(player.UserId, "aleatorio", { activo = activo }))
end

function ACCIONES.desconectar(player, s)
	if not Servidor.pedir(player.UserId, "desvincular", {}) then
		return false, "No se pudo desconectar. Inténtalo otra vez."
	end
	s.vinculado = false
	s.cancion = nil
	s.sonando = false
	return true
end

function ACCIONES.reclamar(player, s, id)
	local permitido = false
	for _, pase in Config.PasesCanje do
		permitido = permitido or pase.Id == id
	end
	if not permitido then
		return false
	end
	-- Si Roblox devolvió el dinero del pase, ya no hay nada que compensar.
	local comprado = Pases.comprado(player, Config.PaseSpotify)
	if comprado == nil then
		return false, "Roblox no responde. Inténtalo otra vez."
	elseif not comprado then
		return false, "El pase de Spotify ya no está en tu cuenta."
	end
	if Pases.tiene(player, id) then
		return false, "Ya tienes ese pase."
	end
	local precio = Pases.precio(id)
	if not precio then
		return false, "No se pudo ver el precio. Inténtalo otra vez."
	end
	s.precios[id] = precio
	if not Fichas.cambiar(player.UserId, function(f)
		return Credito.reclamar(f, id, precio)
	end) then
		return false, "No se pudo reclamar. Revisa tu crédito e inténtalo otra vez."
	end
	return true, "Listo, el pase ya es tuyo."
end

function ACCIONES.favorita(player, _, audio)
	if not Fichas.ver(player.UserId) then
		return false, "Tus datos todavía están cargando."
	end
	for _, emisora in Config.Emisoras do
		for _, cancion in emisora.Canciones do
			if cancion.Audio == audio then
				if
					Fichas.cambiar(player.UserId, function(f)
						return Credito.favorita(f, audio, Config.MaxFavoritas)
					end)
				then
					return true
				end
				return false, "No se pudo guardar. Tu lista puede estar llena."
			end
		end
	end
	return false
end

accion.OnServerInvoke = function(player: Player, nombre: any, dato: any): ...any
	local s = sesiones[player]
	if type(nombre) ~= "string" or not ACCIONES[nombre] or not s then
		return false
	end
	if s.ocupado then
		return false, "Espera un momento."
	end
	s.ocupado = true
	local ok, hecho, mensaje = pcall(ACCIONES[nombre], player, s, dato)
	task.delay(0.3, function()
		s.ocupado = false
	end)
	if not ok then
		warn(`[Música] {hecho}`)
		return false, "Algo falló. Inténtalo otra vez."
	end
	enviar(player)
	return hecho, mensaje
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, comprado)
	local s = sesiones[player]
	if id ~= Config.PaseSpotify or not comprado or not s then
		return
	end
	-- Confirma la compra: una prueba gratis también dispara este evento.
	if Pases.comprado(player, id) then
		s.comprado = true
		registrarCompra(player)
		enviar(player)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	sesiones[player] = nil
	Fichas.soltar(player.UserId)
end)

task.spawn(function()
	while true do
		local antes = LastFm.activo()
		if LastFm.comprobar() ~= antes then
			for player in sesiones do
				enviar(player)
			end
		end
		task.wait(300)
	end
end)

-- El cliente solo empieza cuando los remotos ya existen.
compartido.Name = "LaCityMusica"
compartido.Parent = ReplicatedStorage

-- Las aprobaciones se ven en todos los servidores en menos de un minuto.
Accesos.cargar()
task.spawn(function()
	while true do
		task.wait(60)
		Accesos.cargar()
		for player in sesiones do
			enviar(player)
		end
	end
end)

Players.PlayerAdded:Connect(alEntrar)
for _, player in Players:GetPlayers() do
	task.spawn(alEntrar, player)
end
