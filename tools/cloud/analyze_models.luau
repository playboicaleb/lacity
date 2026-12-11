-- Prueba (código de la rama): HUD/minimapa. Construye el mapa, prepara el minimapa y comprueba
-- que los servicios nuevos cargan y que no queda ningún edificio especial.
local _ = { __IDS__ }
local S = game.ServerScriptService.Server.Services
local t0 = os.clock()
local MapService = require(S.MapService)
MapService.build()
print("BUILD", os.clock() - t0)
task.wait(2)
local CollectionService = game:GetService("CollectionService")
print("SPECIAL", #CollectionService:GetTagged("Special"))
local t1 = os.clock()
local model = require(S.MinimapService).build()
print(
	"MINIMAP",
	os.clock() - t1,
	model and #model:GetChildren(),
	model and model:GetAttribute("Roads"),
	model and model:GetAttribute("Pieces")
)
if model then
	local cf, size = model:GetBoundingBox()
	print("MINIMAP_BOX", math.floor(cf.X), math.floor(cf.Z), math.floor(size.X), math.floor(size.Z))
	local kinds = {}
	for _, p in model:GetChildren() do
		local k = tostring(p.Color)
		kinds[k] = (kinds[k] or 0) + 1
	end
	for k, n in kinds do
		print("COLOR", k, n)
	end
end
for _, name in { "AdminService", "EconomyService", "DataService" } do
	local ok, err = pcall(require, S[name])
	print("REQUIRE", name, ok, ok and "" or tostring(err))
end
print("NET", S.Parent.Parent ~= nil)
-- mapa en texto del minimapa (calles = #, agua = ~, arena = .) para comprobar que encaja
if model then
	local cf, size = model:GetBoundingBox()
	local W, H = 70, 40
	local grid = {}
	for r = 1, H do
		grid[r] = table.create(W, " ")
	end
	for _, p in model:GetChildren() do
		local c = if p.Color.B > 0.7 and p.Color.R < 0.4 then "~" elseif p.Color.R > 0.9 then "#" else "."
		local x = math.clamp(math.floor((p.Position.X - (cf.X - size.X / 2)) / size.X * W) + 1, 1, W)
		local z = math.clamp(math.floor((p.Position.Z - (cf.Z - size.Z / 2)) / size.Z * H) + 1, 1, H)
		if grid[z][x] ~= "#" then
			grid[z][x] = c
		end
	end
	for r = 1, H do
		print("ROW " .. table.concat(grid[r]))
	end
end
