-- KashTheKing Infinite Ocean. No instalar los dos scripts de arranque globales.
local source = script.Parent.Parent.Vendor.InfiniteOcean
local ocean = require(source)
local settings = ocean.Settings
local running = false
local client = game:GetService("RunService"):IsClient()
local M = {}
function M.stop()
	if not running then
		return
	end
	running = false
	if client then
		ocean.StopPreview()
	else
		ocean.Waves.Stop()
	end
end
function M.configure(s, level)
	if s.Engine ~= 4 then
		M.stop()
		return
	end
	source:SetAttribute("SeaLevel", level + 1.5)
	settings.Set("SeafloorHeight", level - 80)
	settings.Set("CellSize", 3)
	settings.Set("WaveHeight", 0.075 * s.Height)
	settings.Set("TimeScale", s.Speed / 3)
	settings.Set("UseWind", false)
	for i = 1, 6 do
		local key = "Wave" .. i .. "Angle"
		settings.Set(key, (settings.Defaults[key] + (s.Direction - 1) * 45 + 180) % 360 - 180)
	end
	if not running then
		running = true
		if client then
			ocean.Preview(source, workspace.Terrain)
		else
			ocean.Waves.Init()
		end
	end
end
function M.look(quality, foam, color, alpha)
	settings.Set("UpdateRate", ({ 15, 24, 40, 60 })[quality])
	settings.Set("TargetFPS", ({ 25, 30, 40, 55 })[quality])
	settings.Set("FoamOpacity", if foam then 0.54 else 0)
	settings.Set("DeepColor", color)
	settings.Set("WaterTransparency", alpha * 0.07)
end
function M.stats()
	return require(source.Renderer).Stats
end
M.waves = ocean.Waves
return M
