-- Intenta medir la sonoridad real de cada pista con AudioAnalyzer en un servidor.
local ids = { __IDS__ }
local ok0, err0 = pcall(function()
	local player = Instance.new("AudioPlayer")
	local analyzer = Instance.new("AudioAnalyzer")
	local wire = Instance.new("Wire")
	wire.SourceInstance, wire.TargetInstance = player, analyzer
	for _, i in { player, analyzer, wire } do
		i.Parent = workspace
	end
	for _, id in ids do
		player.Asset = "rbxassetid://" .. id
		player:Play()
		local peak, sum, n, waited = 0, 0, 0, 0
		while not player.IsReady and waited < 10 do
			task.wait(0.25)
			waited += 0.25
		end
		print(id, "ready", player.IsReady, "len", player.TimeLength)
		for _ = 1, 40 do
			task.wait(0.25)
			peak = math.max(peak, analyzer.PeakLevel)
			sum += analyzer.RmsLevel
			n += 1
		end
		print("MEDIDA", id, "rms", sum / n, "peak", peak)
		player:Stop()
	end
end)
print("fin", ok0, err0)
