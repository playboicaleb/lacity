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
	-- Reforma de calles (mapa normal desde 2026-12-27): reconstruye TODA la ciudad con las
	-- calles antiguas de OSM para comparar, o vuelve a la reforma. Tarda como la carga inicial; solo dev y en sesión individual.
	local rebuilding = false
	local function toggleLayout(player: Player)
		if rebuilding then
			remote:FireClient(player, "Reconstruyendo…")
			return
		end
		rebuilding = true
		reset()
		remote:SetAttribute("Ready", false)
		local next = if map.layout == "reforma" then "actual" else "reforma"
		remote:FireClient(
			player,
			if next == "reforma" then "Volviendo a calles nuevas…" else "Construyendo calles antiguas…"
		)
		task.spawn(function()
			map.layout = next
			workspace:SetAttribute("MapBuilt", false)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				root.Anchored = true -- que no caiga mientras se rehace el terreno
			end
			local ok, err = pcall(map.build)
			if not ok then
				warn("[StreetLab] reforma:", err)
				workspace:SetAttribute("MapBuilt", true)
			end
			remote:SetAttribute("Layout", map.layout)
			local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
			if character and character.Parent and spawn then
				character:PivotTo(spawn.CFrame + Vector3.new(0, 5, 0))
			end
			if root then
				root.Anchored = false
			end
			rebuilding = false
		end)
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
	remote:SetAttribute("Layout", map.layout)
	remote.OnServerEvent:Connect(function(player, action)
		if player:GetAttribute("SkyDev") ~= true or os.clock() - last < 0.8 then
			return
		end
		if #Players:GetPlayers() ~= 1 then
			remote:FireClient(player, "Usa sesión individual")
			return
		end
		last = os.clock()
		if action == "reforma" then
			toggleLayout(player)
			return
		end
		if map.layout == "reforma" then
			remote:FireClient(player, "T1 solo en el trazado actual")
			return
		end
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
