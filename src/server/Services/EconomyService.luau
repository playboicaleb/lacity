--!strict
-- Única puerta para cambiar el dinero de un jugador. Solo el servidor la usa.
-- El saldo se refleja en atributos del jugador para que el HUD lo lea:
-- "Cash" (efectivo, también en "Money" por compatibilidad) y "Bank" (banco).

local Economy = require(game:GetService("ReplicatedStorage").Shared.Config.Economy)
local DataService = require(script.Parent.DataService)

local EconomyService = {}

local function publish(player: Player, data: any)
	player:SetAttribute("Money", data.money)
	player:SetAttribute("Cash", data.money)
	player:SetAttribute("Bank", data.bank or 0)
end

function EconomyService.getMoney(player: Player): number?
	local data = DataService.get(player)
	return data and data.money
end

function EconomyService.getBank(player: Player): number?
	local data = DataService.get(player)
	return data and data.bank
end

-- account: "cash" (por defecto) o "bank"
function EconomyService.add(player: Player, amount: number, reason: string, account: string?): boolean
	local data = DataService.get(player)
	if not data or amount <= 0 or amount ~= amount then
		return false
	end
	local key = if account == "bank" then "bank" else "money"
	local current = (data :: any)[key] or 0;
	(data :: any)[key] = math.min(current + math.floor(amount), Economy.MaxMoney)
	publish(player, data)
	print(
		("[Economy] +%d %s a %s (%s, %s)"):format(
			math.floor(amount),
			Economy.CurrencyName,
			player.Name,
			key,
			reason
		)
	)
	return true
end

function EconomyService.trySpend(player: Player, amount: number, reason: string): boolean
	local data = DataService.get(player)
	if not data or amount <= 0 or amount ~= amount or data.money < amount then
		return false
	end
	data.money -= math.floor(amount)
	publish(player, data)
	print(
		("[Economy] -%d %s de %s (%s)"):format(math.floor(amount), Economy.CurrencyName, player.Name, reason)
	)
	return true
end

function EconomyService.start()
	DataService.PlayerLoaded:Connect(function(player: Player, data)
		publish(player, data)
	end)
end

return EconomyService
