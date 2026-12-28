-- Revisión puntual: ¿cambió el archivo de Polo Sport? (rama de diagnóstico, no fusionar)
local _ = "__IDS__"
local CP = game:GetService("ContentProvider")
for _, id in { "127231848593474", "93079809666405", "111213470830732" } do
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. id
	s.Parent = workspace
	local st
	pcall(function()
		CP:PreloadAsync({ s }, function(_, status)
			st = status.Name
		end)
	end)
	local p = Instance.new("AudioPlayer")
	p.Asset = "rbxassetid://" .. id
	p.Parent = workspace
	local t = 0
	while not p.IsReady and t < 10 do
		task.wait(0.25)
		t += 0.25
	end
	print("AUDIOCHECK", id, st, s.IsLoaded, s.TimeLength, "player", p.IsReady, p.TimeLength)
end
