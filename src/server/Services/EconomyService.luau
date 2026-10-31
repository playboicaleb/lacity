--!strict
-- Única puerta para cambiar el dinero de un jugador. Solo el servidor la usa.
-- El saldo se refleja en el atributo "Money" del jugador para que el HUD lo lea.

local Economy = require(game:GetService("ReplicatedStorage").Shared.Config.Economy)
local DataService = require(script.Parent.DataService)

local EconomyService = {}

local function publish(player: Player, money: number)
	player:SetAttribute("Money", money)
end

function EconomyService.getMoney(player: Player): number?
	local data = DataService.get(player)
	return data and data.money
end

function EconomyService.add(player: Player, amount: number, reason: string): boolean
	local data = DataService.get(player)
	if not data or amount <= 0 or amount ~= amount then
		return false
	end
	data.money = math.min(data.money + math.floor(amount), Economy.MaxMoney)
	publish(player, data.money)
	print(
		("[Economy] +%d %s a %s (%s)"):format(math.floor(amount), Economy.CurrencyName, player.Name, reason)
	)
	return true
end

function EconomyService.trySpend(player: Player, amount: number, reason: string): boolean
	local data = DataService.get(player)
	if not data or amount <= 0 or amount ~= amount or data.money < amount then
		return false
	end
	data.money -= math.floor(amount)
	publish(player, data.money)
	print(
		("[Economy] -%d %s de %s (%s)"):format(math.floor(amount), Economy.CurrencyName, player.Name, reason)
	)
	return true
end

function EconomyService.start()
	DataService.PlayerLoaded:Connect(function(player: Player, data)
		publish(player, data.money)
	end)
end

return EconomyService
