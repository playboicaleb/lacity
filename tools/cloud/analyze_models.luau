-- Diagnostico (codigo de la rama): ciclo de dia y noche + mezcla de luces.
local _ = { __IDS__ }
local SS = game.ServerScriptService.Server
local Lighting = game:GetService("Lighting")
local ok, err = pcall(function()
	require(SS.Services.DayCycleService).start()
end)
print("DAYCYCLE", ok, err, "clouds", workspace.Terrain:FindFirstChildOfClass("Clouds") ~= nil)
task.wait(3)
print("CLOCK tras 3 s", Lighting.ClockTime)
local LC = require(game.StarterPlayer.StarterPlayerScripts.Client.Controllers.LightingController)
for _, h in { 0, 5, 6.5, 7, 8, 12, 17, 18, 19, 20, 21, 23, 23.9 } do
	local ok2, e2 = pcall(LC.apply, h)
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	print(("H %.1f ok=%s %s bright=%.2f exp=%.2f amb=%s tint=%s"):format(h, tostring(ok2), tostring(e2 or ""),
		Lighting.Brightness, Lighting.ExposureCompensation, tostring(Lighting.Ambient), cc and tostring(cc.TintColor) or "-"))
end
