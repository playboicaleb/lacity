--!strict
-- Usa Pases.tiene(player, id) en LaCity en lugar de UserOwnsGamePassAsync:
-- también cuenta los pases reclamados con crédito.
local MarketplaceService = game:GetService("MarketplaceService")
local Fichas = require(script.Parent.Fichas)

local Pases = {}

-- Compra real. Una prueba gratis no cuenta. nil = Roblox no respondió.
function Pases.comprado(player: Player, id: number): boolean?
	if id == 0 then
		return false
	end
	local ok, info = pcall(function()
		return MarketplaceService:GetPassOwnershipAsync(player, id)
	end)
	if not ok then
		return nil
	end
	return info.Owned == true
end

function Pases.tiene(player: Player, id: number): boolean
	local f = Fichas.ver(player.UserId)
	if f and f.reclamados[tostring(id)] then
		return true
	end
	local ok, activo = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
	end)
	return ok and activo
end

function Pases.precio(id: number): number?
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfoAsync(id, Enum.InfoType.GamePass)
	end)
	return if ok then info.PriceInRobux else nil
end

return Pases
