--!strict
-- Guardado de jugadores con bloqueo de sesión.
-- El bloqueo impide que dos servidores carguen el mismo perfil a la vez,
-- que es la causa clásica de dinero duplicado en Roblox.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Economy = require(game:GetService("ReplicatedStorage").Shared.Config.Economy)

local STORE_NAME = "PlayerData_v1"
local SCHEMA_VERSION = 2
local AUTOSAVE_SECONDS = 60
local LOCK_STALE_SECONDS = 600 -- un bloqueo sin renovar en 10 min se considera abandonado
local LOAD_ATTEMPTS = 5

export type PlayerData = {
	version: number,
	money: number,
	ownedVehicles: { string },
	xp: number, -- v2
	misiones: { [string]: number }, -- v2: veces que completó cada misión (id -> veces)
	guardadas: { string }, -- v2: misiones de Creativo que guardó
}

type StoredRecord = {
	data: PlayerData,
	lock: { jobId: string, time: number }?,
}

local function defaultData(): PlayerData
	return {
		version = SCHEMA_VERSION,
		money = Economy.StartingMoney,
		ownedVehicles = {},
		xp = 0,
		misiones = {},
		guardadas = {},
	}
end

-- Cada cambio de esquema añade un paso aquí. Nunca borres pasos antiguos.
local function migrate(data: any): PlayerData
	if type(data) ~= "table" then
		return defaultData()
	end
	data.version = data.version or 1
	if data.version < 2 then -- misiones y XP (2026-12-28)
		data.xp = 0
		data.misiones = {}
		data.guardadas = {}
		data.version = 2
	end
	return data
end

local DataService = {}

local store: DataStore? = nil
local profiles: { [Player]: PlayerData } = {}
local loadedSignal = Instance.new("BindableEvent")

DataService.PlayerLoaded = loadedSignal.Event -- (player, data)

local function keyFor(player: Player): string
	return "u_" .. player.UserId
end

local function tryLoad(player: Player): (boolean, PlayerData?, boolean)
	local loaded: PlayerData? = nil
	local ok, err = pcall(function()
		(store :: DataStore):UpdateAsync(keyFor(player), function(old: StoredRecord?)
			local now = os.time()
			if
				old
				and old.lock
				and old.lock.jobId ~= game.JobId
				and now - old.lock.time < LOCK_STALE_SECONDS
			then
				loaded = nil
				return nil -- otro servidor lo tiene: cancelar sin escribir
			end
			local data = migrate(old and old.data)
			loaded = data
			return { data = data, lock = { jobId = game.JobId, time = now } }
		end)
	end)
	if not ok then
		warn("[DataService] Error al cargar", player.UserId, err)
	end
	return ok and loaded ~= nil, loaded, not ok
end

local function save(player: Player, release: boolean)
	local data = profiles[player]
	if not data or not store then
		return
	end
	local ok, err = pcall(function()
		(store :: DataStore):UpdateAsync(keyFor(player), function(old: StoredRecord?)
			if old and old.lock and old.lock.jobId ~= game.JobId then
				return nil -- perdimos el bloqueo: no pisar datos de otro servidor
			end
			local lock = if release then nil else { jobId = game.JobId, time = os.time() }
			return { data = data, lock = lock }
		end)
	end)
	if not ok then
		warn("[DataService] Error al guardar", player.UserId, err)
	end
end

local function onPlayerAdded(player: Player)
	if not store then
		-- Studio sin acceso a la API de DataStores: datos temporales para poder probar.
		profiles[player] = defaultData()
		loadedSignal:Fire(player, profiles[player])
		return
	end
	for attempt = 1, LOAD_ATTEMPTS do
		local ok, data, errored = tryLoad(player)
		if not player.Parent then
			return -- se fue mientras cargaba
		end
		if errored and RunService:IsStudio() then
			warn("[DataService] Activa 'Enable Studio Access to API Services' para guardar en Studio.")
			store = nil
			profiles[player] = defaultData()
			loadedSignal:Fire(player, profiles[player])
			return
		end
		if ok and data then
			profiles[player] = data
			loadedSignal:Fire(player, data)
			return
		end
		task.wait(attempt * 2)
	end
	player:Kick("No pudimos cargar tus datos. Vuelve a entrar en un minuto.")
end

local function onPlayerRemoving(player: Player)
	save(player, true)
	profiles[player] = nil
end

function DataService.get(player: Player): PlayerData?
	return profiles[player]
end

function DataService.start()
	local ok, result = pcall(DataStoreService.GetDataStore, DataStoreService, STORE_NAME)
	if ok then
		store = result
	elseif RunService:IsStudio() then
		warn("[DataService] DataStores no disponibles en Studio; los datos no se guardarán.")
	else
		error(result)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_SECONDS)
			for player in profiles do
				task.spawn(save, player, false)
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				save(player, true)
				pending -= 1
			end)
		end
		while pending > 0 do
			task.wait()
		end
	end)
end

return DataService
