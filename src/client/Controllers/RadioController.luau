--!strict
local Players = game:GetService("Players")
local Actions = game:GetService("ContextActionService")
local Content = game:GetService("ContentProvider")
local Input = game:GetService("UserInputService")
local TextService = game:GetService("TextService")
local player = Players.LocalPlayer
local Dial = require(game:GetService("ReplicatedStorage").Shared.RadioDial)
local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
local Radio = {}

function Radio.start()
	local sounds: { [string]: Sound } = {}
	local preloadAfter: { [Sound]: number } = {}
	local current: Sound? = nil
	local lastPosition, lastProgress = -1, 0
	local silentSince: number? = nil
	local silenceRetryAt = 0
	local direct: AudioPlayer? = nil
	local meter: AudioAnalyzer? = nil
	local directSince = 0

	local function disconnect()
		if direct then
			direct:Destroy()
			direct = nil
			meter = nil
		end
	end

	-- Ruta local independiente del Sound que quedó mudo. Solo se conecta a este jugador.
	local function reconnect(sound: Sound)
		local source = Instance.new("AudioPlayer")
		direct = source
		directSince = os.clock()
		source.Volume = sound.Volume
		source.Asset = sound.SoundId
		local output = Instance.new("AudioDeviceOutput")
		output.Player = player
		output.Parent = source
		local analyzer = Instance.new("AudioAnalyzer")
		analyzer.SpectrumEnabled = false
		analyzer.Parent = source
		meter = analyzer
		for _, target in { output, analyzer } do
			local wire = Instance.new("Wire")
			wire.SourceInstance = source
			wire.TargetInstance = target
			wire.Parent = source
		end
		source.Parent = game:GetService("SoundService")
	end

	local function preload(sound: Sound)
		local now = os.clock()
		local retryAt = preloadAfter[sound]
		if sound.IsLoaded or (retryAt and now < retryAt) then
			return
		end
		-- El plazo también cubre PreloadAsync si no vuelve a responder.
		preloadAfter[sound] = now + 10
		if retryAt then
			local audio = sound.SoundId
			sound.SoundId = ""
			sound.SoundId = audio
		end
		task.spawn(function()
			pcall(function()
				Content:PreloadAsync({ sound })
			end)
		end)
	end

	local function stop()
		disconnect()
		if current then
			current:Stop()
			current = nil
		end
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "Radio"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local mint = Color3.fromRGB(99, 247, 192)
	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.new(0.5, 0, 0, 8)
	panel.Size = UDim2.fromOffset(310, 164)
	panel.BackgroundColor3 = Color3.fromRGB(14, 18, 26)
	panel.BackgroundTransparency = 0.13
	panel.Visible = false
	panel.Parent = gui
	Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 16)

	local function button(parent: Instance, x: number, y: number, w: number, h: number, radius: number?)
		local b = Instance.new("TextButton")
		b.AnchorPoint = Vector2.new(0.5, 0)
		b.Position = UDim2.new(0.5, x, 0, y)
		b.Size = UDim2.fromOffset(w, h)
		b.BackgroundColor3 = Color3.fromRGB(48, 55, 69)
		b.Font = Enum.Font.GothamBold
		b.TextSize = 14
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = ""
		b.Selectable = false
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, radius or 8)
		b.Parent = parent
		return b
	end

	local function line(y: number, size: number)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(0, y)
		label.Size = UDim2.new(1, 0, 0, size + 5)
		label.TextSize = size
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Parent = panel
		return label
	end

	local radioButton = button(gui, 0, 0, 44, 44, 22)
	radioButton.AnchorPoint = Vector2.zero
	radioButton.Position = UDim2.new(0, 8, 0.42, 0)
	radioButton.ZIndex = 2
	radioButton.Name = "RadioToggle"
	radioButton.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	radioButton.BackgroundTransparency = 0.2
	radioButton.TextColor3 = Color3.fromRGB(255, 196, 92)
	radioButton.Text = "♫"
	radioButton.TextSize = 24
	radioButton.Visible = Input.TouchEnabled
	local prev = button(panel, -126, 22, 44, 44)
	local nextButton = button(panel, 126, 22, 44, 44)
	local off = button(panel, 0, 114, 150, 44)
	local title = line(78, 16)
	title.TextColor3 = mint
	local track = line(97, 12)
	local outlines = {}
	local tiles = {}
	for i, station in ipairs(Dial.stations) do
		-- Las flechas dejan 208 px libres entre ellas.
		local step = math.min(66, math.floor(200 / #Dial.stations))
		local size = math.min(56, step - 6)
		local tile = button(panel, (i - (#Dial.stations + 1) / 2) * step, 43 - size / 2, size, size)
		tile.Name = station.name
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = mint
		stroke.Thickness = 3
		stroke.Parent = tile
		outlines[i] = stroke
		tiles[i] = tile
	end

	local dial = Dial.new()
	local selected = 0
	local seat: BasePart? = nil
	-- La emisora es del coche (atributo RadioStation): el conductor la cambia y los pasajeros
	-- solo pueden silenciarla en su propio dispositivo.
	local driving = false
	local muted = false
	local carSignal: RBXScriptConnection? = nil
	local held: Enum.KeyCode? = nil
	local timeoutAt: number? = nil

	local nextChange = math.huge
	local captionSong, captionWidth, shortCaption = "", 0, false
	local function refresh()
		local station = Dial.stations[selected]
		for i, stroke in ipairs(outlines) do
			stroke.Enabled = i == selected
		end
		title.Text = if station then station.name else "RADIO APAGADA"
		if not station then
			stop()
			track.Text = ""
			return
		end
		if muted then
			stop()
			track.Text = "Silenciada"
			return
		end
		local now = workspace:GetServerTimeNow()
		local song, target = Dial.nowPlaying(selected, now)
		if not song then
			stop()
			nextChange = math.huge
			track.Text = "Sin señal"
			return
		end
		nextChange = now + Dial.endTime(song) - target
		local sound = sounds[song.audio]
		if not sound then
			stop()
			track.Text = "Sin señal"
			return
		end
		if nextChange - now < 20 then
			local upcoming = Dial.nowPlaying(selected, nextChange + 0.01)
			local upcomingSound = upcoming and sounds[upcoming.audio]
			if upcomingSound and upcomingSound ~= sound then
				preload(upcomingSound)
			end
		end
		if current ~= sound then
			stop()
			current = sound
			lastPosition = -1
			silentSince = nil
			silenceRetryAt = 0
			timeoutAt = nil
		end
		local clock = os.clock()
		if not direct and (not sound.IsLoaded or sound.TimeLength <= target) then
			local deadline = timeoutAt or (clock + 6)
			timeoutAt = deadline
			track.Text = if clock < deadline then "Sintonizando…" else "Reconectando · " .. song.track
			preload(sound)
			return
		end
		preloadAfter[sound] = nil
		timeoutAt = nil
		local caption = if song.artist == "" then song.track else song.track .. "  ·  " .. song.artist
		if song.shortArtist then
			local width = track.AbsoluteSize.X
			if captionSong ~= caption or captionWidth ~= width then
				captionSong, captionWidth = caption, width
				shortCaption = TextService:GetTextSize(
					caption,
					track.TextSize,
					track.Font,
					Vector2.new(10000, 100)
				).X > width
			end
			if shortCaption then
				caption = song.track .. "  ·  " .. song.shortArtist
			end
		end
		track.Text = caption
		local source = direct
		if source then
			if source.IsReady and source.TimeLength > target then
				if not source.IsPlaying then
					source.TimePosition = target
					source:Play()
				elseif math.abs(source.TimePosition - target) > 1.5 then
					source.TimePosition = target
				end
				if meter and meter.RmsLevel > 0 then
					directSince = clock
				end
			else
				track.Text = "Reconectando · " .. song.track
			end
			if clock - directSince < 10 then
				return
			end
			disconnect()
			silenceRetryAt = clock + 10
		end
		local position = sound.TimePosition
		if position ~= lastPosition then
			lastProgress = clock
		end
		if sound.PlaybackLoudness == 0 and sound.Volume > 0 then
			silentSince = silentSince or clock
		else
			silentSince = nil
		end
		local stalled = sound.IsPlaying and clock - lastProgress >= 2
		local silent = silentSince ~= nil and clock - silentSince >= 4
		if (stalled or silent) and clock >= silenceRetryAt and nextChange - now > 2 then
			sound:Stop()
			silentSince = nil
			silenceRetryAt = clock + 15
			local ok, err = pcall(reconnect, sound)
			if ok then
				track.Text = "Reconectando · " .. song.track
				return
			end
			disconnect()
			warn("[Radio] Falló la salida directa", err)
		end
		if not sound.IsPlaying or stalled then
			sound:Stop()
			sound:Play()
			sound.TimePosition = target
			lastProgress = clock
		elseif math.abs(position - target) > 1.5 then
			sound.TimePosition = target
		end
		lastPosition = sound.TimePosition
	end

	local function close()
		held = nil
		panel.Visible = false
		Actions:UnbindAction("RadioChoice")
	end

	local function choose(index: number)
		if not seat or not driving then
			return
		end
		Net.get("CarRadio"):FireServer(index)
		selected = index
		timeoutAt = nil
		refresh()
	end

	local function switch(direction: number)
		choose(dial.step(if selected == 0 then 0 else direction))
	end

	local function turnOff()
		choose(0)
		close()
	end

	local function toggleMute()
		muted = not muted
		timeoutAt = nil
		radioButton.Text = if muted then "×" else "♫"
		refresh()
	end

	local function open(key: Enum.KeyCode?)
		if not driving then
			toggleMute() -- pasajero: el botón y la tecla solo silencian
			return
		end
		held = key
		local pad = key == Enum.KeyCode.DPadLeft
		prev.Text = if pad then "L1" elseif key then "," else "‹"
		nextButton.Text = if pad then "R1" elseif key then "." else "›"
		off.Text = if pad then "○  APAGAR" elseif key then "F  APAGAR" else "APAGAR"
		panel.Visible = true
		Actions:BindActionAtPriority(
			"RadioChoice",
			function(_, state, input)
				if state == Enum.UserInputState.Begin then
					local k = input.KeyCode
					if k == Enum.KeyCode.ButtonB or k == Enum.KeyCode.F then
						turnOff()
					else
						switch(if k == Enum.KeyCode.ButtonL1 or k == Enum.KeyCode.Comma then -1 else 1)
					end
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			3100,
			Enum.KeyCode.ButtonL1,
			Enum.KeyCode.ButtonR1,
			Enum.KeyCode.ButtonB,
			Enum.KeyCode.Comma,
			Enum.KeyCode.Period,
			Enum.KeyCode.F
		)
	end

	local function control(_, state, input)
		if Input:GetFocusedTextBox() then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			if not driving then
				toggleMute()
				return Enum.ContextActionResult.Sink
			end
			open(input.KeyCode)
		elseif
			held == input.KeyCode
			and (state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel)
		then
			close()
		end
		return Enum.ContextActionResult.Sink
	end

	radioButton.Activated:Connect(function()
		if panel.Visible then
			close()
		else
			open(nil)
		end
	end)
	prev.Activated:Connect(function()
		switch(-1)
	end)
	nextButton.Activated:Connect(function()
		switch(1)
	end)
	for i, tile in ipairs(tiles) do
		tile.Activated:Connect(function()
			choose(dial.tune(i))
		end)
	end
	off.Activated:Connect(turnOff)
	Input.WindowFocusReleased:Connect(close)
	Input.TextBoxFocused:Connect(close)
	local radioModule = game:GetService("ReplicatedStorage").Shared.RadioDial
	local function updatePlaylist()
		Dial.rebuild()
		for _, station in ipairs(Dial.stations) do
			for _, song in ipairs(station.songs) do
				local existing = sounds[song.audio]
				if not Dial.playable(song) then
					if existing then
						if current == existing then
							stop()
						end
						preloadAfter[existing] = nil
						existing:Destroy()
						sounds[song.audio] = nil
					end
				elseif not existing then
					local sound = Instance.new("Sound")
					sounds[song.audio] = sound
					sound.Name = song.track
					sound.Volume = math.clamp(Dial.VOLUME * (song.gain or 1), 0, 10)
					sound.Loaded:Connect(refresh)
					sound.SoundId = song.audio
					sound.Parent = game:GetService("SoundService")
				end
			end
		end
		refresh()
	end
	radioModule.AttributeChanged:Connect(updatePlaylist)
	updatePlaylist()

	local function setSeat(part: BasePart?, newCar: Instance?)
		if seat == part then
			return
		end
		close()
		seat = part
		driving = part ~= nil and part:IsA("VehicleSeat")
		muted = false
		timeoutAt = nil
		radioButton.Text = "♫"
		gui.Enabled = part ~= nil
		Actions:UnbindAction("RadioMenu")
		if carSignal then
			carSignal:Disconnect()
			carSignal = nil
		end
		if part and newCar then
			local function follow()
				local value = newCar:GetAttribute("RadioStation")
				if
					typeof(value) == "number"
					and (value == 0 or Dial.stations[value])
					and value ~= selected
				then
					selected = value :: number
					timeoutAt = nil
					refresh()
				end
			end
			carSignal = newCar:GetAttributeChangedSignal("RadioStation"):Connect(follow)
			Actions:BindActionAtPriority(
				"RadioMenu",
				control,
				false,
				3100,
				Enum.KeyCode.DPadLeft,
				Enum.KeyCode.Q
			)
			local shared = newCar:GetAttribute("RadioStation")
			if typeof(shared) == "number" then
				if driving then
					dial.tune(math.max(shared, 1))
				end
				selected = -1
				follow()
			elseif driving then
				choose(dial.enter(newCar))
			else
				selected = 0
				refresh()
			end
		else
			selected = 0
			stop()
		end
	end

	local function watch(character: Model)
		local h = character:WaitForChild("Humanoid") :: Humanoid
		local function update()
			if character ~= player.Character then
				return
			end
			local part = h.SeatPart
			local ancestor: Instance? = part
			while ancestor and not ancestor:GetAttribute("ArcadeCar") do
				ancestor = ancestor.Parent
			end
			setSeat(if ancestor and h.Health > 0 then part else nil, ancestor)
		end
		h:GetPropertyChangedSignal("SeatPart"):Connect(update)
		h.Died:Connect(update)
		update()
	end
	player.CharacterRemoving:Connect(function()
		setSeat(nil, nil)
	end)
	player.CharacterAdded:Connect(watch)
	if player.Character then
		task.spawn(watch, player.Character)
	end
	task.spawn(function()
		local checkAt = 0
		while gui.Parent do
			task.wait(0.1)
			local clock = os.clock()
			local deadline = timeoutAt

			if selected > 0 and (workspace:GetServerTimeNow() >= nextChange or clock >= checkAt) then
				checkAt = clock
					+ (if direct and not direct.IsPlaying then 0.15 elseif deadline then 0.5 else 1)
				refresh()
			end
		end
	end)
end

return Radio
