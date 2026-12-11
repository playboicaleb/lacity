--!strict
-- Botones de admin del HUD (para probar). El cliente solo pide; aquí se comprueba que es admin.
-- Admin = el dueño del juego, los nombres de ADMINS o cualquiera en Studio.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
local EconomyService = require(script.Parent.EconomyService)

local ADMINS = { "Calepi19" }

local AdminService = {}

local function isAdmin(player: Player): boolean
	return RunService:IsStudio() or player.UserId == game.CreatorId or table.find(ADMINS, player.Name) ~= nil
end

local ACTIONS: { [string]: (Player) -> () } = {
	-- dinero de prueba: 10.000 en efectivo y 50.000 en el banco
	money = function(player)
		EconomyService.add(player, 10_000, "admin", "cash")
		EconomyService.add(player, 50_000, "admin", "bank")
	end,
	-- estrellas de búsqueda de prueba: 0 → 1 → ... → 5 → 0 (aún no hay policía)
	wanted = function(player)
		local level = player:GetAttribute("Wanted")
		player:SetAttribute("Wanted", ((if typeof(level) == "number" then level else 0) + 1) % 6)
	end,
	-- vuelve al punto de aparición
	respawn = function(player)
		player:LoadCharacter()
	end,
}

function AdminService.start()
	local function join(player: Player)
		player:SetAttribute("Admin", isAdmin(player))
		player:SetAttribute("Wanted", 0)
	end
	Players.PlayerAdded:Connect(join)
	for _, player in Players:GetPlayers() do
		join(player)
	end
	local last: { [Player]: number } = {}
	Net.get("AdminAction").OnServerEvent:Connect(function(player, action)
		if not isAdmin(player) or typeof(action) ~= "string" or not ACTIONS[action] then
			return
		end
		if os.clock() - (last[player] or 0) < 0.3 then
			return
		end
		last[player] = os.clock()
		ACTIONS[action](player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
	end)
end

return AdminService
