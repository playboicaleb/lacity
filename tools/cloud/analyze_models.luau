-- Diagnostico (codigo de la rama): patron Organic en asfalto y aceras.
local _ = { __IDS__ }
require(game.ServerScriptService.Server.Services.MapService).build()
local MS = game:GetService("MaterialService")
for _, n in { "Asphalt 1", "Asphalt 2", "Concrete 1", "Old Concrete" } do
	local v = MS:FindFirstChild(n)
	print("PAT", n, v and v.MaterialPattern.Name or "falta")
end
