--!strict
local Players = game:GetService("Players")
local map = require(script.Parent.MapService)
local Lab = {}
function Lab.start()
	local remote = Instance.new("RemoteEvent")
	remote.Name = "StreetLab"
	local busy = false
	local active = false
	local last = 0
	local function reset()
		if active then
			map.previewStreets(false)
		end
		active = false
		remote:SetAttribute("Active", false)
	end
	Players.PlayerAdded:Connect(reset)
	Players.PlayerRemoving:Connect(reset)
	remote.OnServerEvent:Connect(function(player)
		if busy or player:GetAttribute("SkyDev") ~= true or os.clock() - last < 0.8 then
			return
		end
		if #Players:GetPlayers() ~= 1 then
			remote:FireClient(player, "Usa sesión individual")
			return
		end
		busy = true
		last = os.clock()
		local ok, ready = pcall(map.prepareStreets)
		busy = false
		if not ok then
			warn("[StreetLab]", ready)
		end
		if player.Parent ~= Players or player:GetAttribute("SkyDev") ~= true then
			return
		end
		if not ok or not ready or #Players:GetPlayers() ~= 1 then
			remote:FireClient(player, "T1 no disponible")
			return
		end
		active = not active
		map.previewStreets(active)
		remote:SetAttribute("Active", active)
	end)
	remote.Parent = game:GetService("ReplicatedStorage")
end
return Lab
