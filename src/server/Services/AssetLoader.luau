--!strict
-- Carga un asset por id. Primero lo busca dentro del lugar (ServerStorage.AssetsLocales,
-- un Model por id: así van los coches subidos desde Studio), luego en los paquetes del dueño
-- del juego (Config/AssetBundle) y, si no está, lo pide a InsertService como siempre.
-- Devuelve lo mismo que pcall(InsertService.LoadAsset, ...): (ok, Model | mensaje).

local InsertService = game:GetService("InsertService")
local Bundles = require(game:GetService("ReplicatedStorage").Shared.Config.AssetBundle)

local AssetLoader = {}

local index: { [string]: Instance }? = nil
local building = false

local function buildIndex(): { [string]: Instance }
	local found: { [string]: Instance } = {}
	local localFolder = game:GetService("ServerStorage"):FindFirstChild("AssetsLocales")
	if localFolder then
		for _, child in localFolder:GetChildren() do
			found[child.Name] = child
		end
	end
	for _, bundleId in Bundles do
		local ok, result = pcall(InsertService.LoadAsset, InsertService, bundleId)
		if not ok then
			warn(("[AssetLoader] paquete %d no carga: %s"):format(bundleId, tostring(result)))
			continue
		end
		local root = (result :: Instance):FindFirstChild("AssetBundle") or result
		for _, child in (root :: Instance):GetChildren() do
			if not found[child.Name] then
				found[child.Name] = child
			end
		end
	end
	return found
end

function AssetLoader.load(id: number): (boolean, any)
	-- varios servicios piden assets a la vez: el paquete se carga una sola vez
	while building do
		task.wait()
	end
	if not index then
		building = true
		local ok, result = pcall(buildIndex)
		index = if ok then result else {}
		building = false
	end
	local cached = (index :: { [string]: Instance })[tostring(id)]
	if cached then
		return true, cached:Clone()
	end
	return pcall(InsertService.LoadAsset, InsertService, id)
end

return AssetLoader
