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
	Players.PlayerRemoving:Connect(reset)
	-- Preparar una sola vez, tras cargar la ciudad y comprobar los permisos.
	local function warm()
		if busy or not workspace:GetAttribute("MapBuilt") then
			return
		end
		local list = Players:GetPlayers()
		if #list ~= 1 or list[1]:GetAttribute("SkyDev") ~= true then
			return
		end
		busy = true
		local ok, ready = pcall(map.prepareStreets)
		busy = false
		if not ok then
			warn("[StreetLab]", ready)
		end
		remote:SetAttribute("Ready", ok and ready == true)
	end
	local function watch(player: Player)
		reset()
		player:GetAttributeChangedSignal("SkyDev"):Connect(function()
			if player:GetAttribute("SkyDev") ~= true then
				reset()
			else
				warm()
			end
		end)
		task.defer(warm)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	workspace:GetAttributeChangedSignal("MapBuilt"):Connect(warm)
	remote.OnServerEvent:Connect(function(player)
		if player:GetAttribute("SkyDev") ~= true or os.clock() - last < 0.8 then
			return
		end
		if #Players:GetPlayers() ~= 1 then
			remote:FireClient(player, "Usa sesión individual")
			return
		end
		last = os.clock()
		if busy then
			remote:FireClient(player, "Preparando T1…")
			return
		end
		if not remote:GetAttribute("Ready") then
			task.defer(warm)
			remote:FireClient(player, "Preparando T1…")
			return
		end
		active = not active
		map.previewStreets(active)
		remote:SetAttribute("Active", active)
	end)
	remote.Parent = game:GetService("ReplicatedStorage")
end
return Lab
