--!strict
-- Sistema de misiones (Caleb, 2026-12-28). El servidor decide todo: si puedes empezar una misión
-- (desbloqueos), cuándo la completas y cuánto cobras. El cliente solo pide «iniciar» o «salir».
--
-- - Misión "online": se juega en este servidor. Su lógica vive en src/server/Misiones/<modulo>.
-- - Misión "actividad": reserva un servidor aparte y te lleva allí (TeleportService). En ese
--   servidor esta misma lógica la arranca sola al entrar y al acabar te devuelve al mundo.
--   (El teletransporte no funciona en Studio.)
-- - Salir a mitad (o irte del juego) la deja sin progreso: la próxima vez empieza desde cero.
-- - Completada una vez, el menú ofrece «Repetir misión»; repetir solo paga si `pagaAlRepetir`.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Net = require(ReplicatedStorage.Shared.Net)
local Catalogo = require(ReplicatedStorage.Shared.Config.Misiones)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local MisionModulos = script.Parent.Parent:WaitForChild("Misiones")

type Activa = {
	id: string,
	limpiar: (() -> ())?,
	objetivo: { texto: string, pos: Vector3? }?,
	terminada: boolean,
}

local MisionService = {}

local activas: { [Player]: Activa } = {}
local guardar: (Player, string) -> ()
local ultimaPeticion: { [Player]: number } = {}

-- Servidor reservado para una actividad (no es un servidor privado de un jugador)
local ES_ACTIVIDAD = game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0

local function notificar(player: Player, texto: string)
	Net.get("Notify"):FireClient(player, texto)
end

local function enviarEstado(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local a = activas[player]
	Net.get("MisionEstado"):FireClient(player, {
		cargado = true,
		xp = data.xp,
		completadas = data.misiones,
		guardadas = data.guardadas,
		activa = a and a.id or nil,
		objetivo = a and a.objetivo or nil,
	})
end

local function terminar(player: Player)
	local a = activas[player]
	if not a then
		return
	end
	a.terminada = true
	activas[player] = nil
	player:SetAttribute("Mision", nil)
	if a.limpiar then
		local ok, err = pcall(a.limpiar)
		if not ok then
			warn("[Misiones] error al limpiar", a.id, err)
		end
	end
end

local function volverAlMundo(player: Player)
	if not ES_ACTIVIDAD then
		return
	end
	task.delay(3, function()
		if player.Parent then
			pcall(TeleportService.TeleportAsync, TeleportService, game.PlaceId, { player })
		end
	end)
end

local function completar(player: Player, id: string)
	local data = DataService.get(player)
	local m = Catalogo.get(id)
	if not data or not m then
		return
	end
	local veces = data.misiones[id] or 0
	terminar(player)
	data.misiones[id] = veces + 1
	local paga = veces == 0 or m.pagaAlRepetir
	if paga then
		if m.premio.dinero > 0 then
			EconomyService.add(player, m.premio.dinero, "misión " .. id)
		end
		data.xp += m.premio.xp
		player:SetAttribute("XP", data.xp)
	end
	if paga and (m.premio.dinero > 0 or m.premio.xp > 0) then
		notificar(
			player,
			("Misión completada: %s · +$%d · +%d XP"):format(m.nombre, m.premio.dinero, m.premio.xp)
		)
	else
		notificar(player, "Misión completada: " .. m.nombre)
	end
	enviarEstado(player)
	volverAlMundo(player)
end

-- Arranca la lógica de una misión en este servidor
local function arrancar(player: Player, id: string): boolean
	local m = Catalogo.get(id)
	local modulo = m and m.modulo and MisionModulos:FindFirstChild(m.modulo)
	if not m or not modulo then
		notificar(player, "Esta misión aún no está lista")
		return false
	end
	local a: Activa = { id = id, terminada = false }
	activas[player] = a
	player:SetAttribute("Mision", id)
	local ctx = {
		player = player,
		objetivo = function(texto: string, pos: Vector3?)
			if a.terminada then
				return
			end
			a.objetivo = { texto = texto, pos = pos }
			enviarEstado(player)
		end,
		completar = function()
			if not a.terminada and activas[player] == a then
				completar(player, id)
			end
		end,
		salir = function(razon: string?)
			if not a.terminada and activas[player] == a then
				terminar(player)
				notificar(player, razon or "Misión terminada")
				enviarEstado(player)
				volverAlMundo(player)
			end
		end,
	}
	local ok, result = pcall(function()
		return (require(modulo :: ModuleScript) :: any).iniciar(ctx)
	end)
	if not ok then
		warn("[Misiones] no arrancó", id, result)
		terminar(player)
		notificar(player, "La misión no pudo empezar")
		enviarEstado(player)
		return false
	end
	if not a.terminada then
		a.limpiar = result
	elseif type(result) == "function" then
		pcall(result)
	end
	enviarEstado(player)
	return true
end

local function llevarAActividad(player: Player, m: Catalogo.Mision)
	if RunService:IsStudio() then
		notificar(player, "Las actividades no se pueden probar en Studio (necesitan otro servidor)")
		return
	end
	local c = Catalogo.conjunto(m.id)
	local max = math.min(m.jugadores and m.jugadores[2] or 1, Catalogo.maxJugadores(c and c.modo or ""))
	-- Por ahora va el jugador solo; los grupos (hasta `max`) se añadirán con el matchmaking.
	local grupo = { player }
	if #grupo > max then
		return
	end
	notificar(player, "Preparando " .. m.nombre .. "…")
	local ok, err = pcall(function()
		local codigo = TeleportService:ReserveServer(game.PlaceId)
		local opciones = Instance.new("TeleportOptions")
		opciones.ReservedServerAccessCode = codigo
		opciones:SetTeleportData({ actividad = m.id })
		TeleportService:TeleportAsync(game.PlaceId, grupo, opciones)
	end)
	if not ok then
		warn("[Misiones] teletransporte", m.id, err)
		notificar(player, "No se pudo abrir la actividad. Prueba otra vez.")
	end
end

local function iniciar(player: Player, id: string)
	local data = DataService.get(player)
	local m = Catalogo.get(id)
	if not data or not m then
		return
	end
	if activas[player] then
		notificar(player, "Ya estás en una misión")
		return
	end
	if not m.disponible then
		notificar(player, "Esta misión aún no está disponible")
		return
	end
	if not Catalogo.desbloqueada(id, data.misiones) then
		notificar(player, "Aún no has desbloqueado esta misión")
		return
	end
	if (data.misiones[id] or 0) > 0 and not m.repetible then
		return
	end
	if m.tipo == "actividad" then
		llevarAActividad(player, m)
	else
		arrancar(player, id)
	end
end

local function salir(player: Player)
	local a = activas[player]
	if not a then
		return
	end
	local m = Catalogo.get(a.id)
	terminar(player)
	notificar(
		player,
		("Saliste de %s. La próxima vez empieza desde cero."):format(m and m.nombre or "la misión")
	)
	enviarEstado(player)
	volverAlMundo(player)
end

-- Guarda o quita de «Guardadas» una misión de Creativo
local MAX_GUARDADAS = 50
guardar = function(player: Player, id: string)
	local data = DataService.get(player)
	local c = Catalogo.conjunto(id)
	if not data or not c or c.modo ~= "creativo" then
		return
	end
	local i = table.find(data.guardadas, id)
	if i then
		table.remove(data.guardadas, i)
	elseif #data.guardadas < MAX_GUARDADAS then
		table.insert(data.guardadas, id)
	end
	enviarEstado(player)
end

function MisionService.activa(player: Player): string?
	local a = activas[player]
	return a and a.id
end

function MisionService.start()
	Net.get("Mision").OnServerEvent:Connect(function(player: Player, accion: any, id: any)
		local ahora = os.clock()
		if ahora - (ultimaPeticion[player] or 0) < 0.4 then
			return
		end
		ultimaPeticion[player] = ahora
		if accion == "estado" then
			enviarEstado(player)
		elseif accion == "iniciar" and type(id) == "string" and #id < 64 then
			iniciar(player, id)
		elseif accion == "salir" then
			salir(player)
		elseif accion == "guardar" and type(id) == "string" then
			guardar(player, id)
		end
	end)

	DataService.PlayerLoaded:Connect(function(player: Player, data)
		player:SetAttribute("XP", data.xp)
		enviarEstado(player)
		if ES_ACTIVIDAD then
			-- Llegó a un servidor de actividad: arranca la suya (el servidor reservado solo se
			-- alcanza con el código que da ReserveServer, así que el dato es de fiar)
			local join = player:GetJoinData()
			local td = join and join.TeleportData
			local id = type(td) == "table" and td.actividad
			local m = type(id) == "string" and Catalogo.get(id)
			if m and m.tipo == "actividad" and Catalogo.desbloqueada(m.id, data.misiones) then
				arrancar(player, m.id)
			else
				volverAlMundo(player)
			end
			return
		end
		if next(data.misiones) == nil then
			task.delay(6, function()
				if player.Parent then
					notificar(
						player,
						"Tu primera misión: The Guest · Prólogo. Ábrela en ⚙ Ajustes > Misiones."
					)
				end
			end)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		terminar(player) -- salir del juego = sin progreso
		ultimaPeticion[player] = nil
	end)
end

return MisionService
