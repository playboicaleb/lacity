--!strict
local Players = game:GetService("Players")
local Actions = game:GetService("ContextActionService")
local Input = game:GetService("UserInputService")
local player = Players.LocalPlayer
local Radio = {}

function Radio.start()
	local sound = Instance.new("Sound")
	sound.Name = "RaspaFM"
	sound.SoundId = "rbxassetid://94370401634465"
	sound.Looped = true
	sound.Volume = 0.42
	sound.Parent = game:GetService("SoundService")

	local gui = Instance.new("ScreenGui")
	gui.Name = "Radio"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local mint = Color3.fromRGB(99, 247, 192)
	local function button(y: number, width: number)
		local b = Instance.new("TextButton")
		b.AnchorPoint = Vector2.new(0.5, 0)
		b.Position = UDim2.new(0.5, 0, 0, y)
		b.Size = UDim2.fromOffset(width, 46)
		b.BackgroundColor3 = Color3.fromRGB(16, 21, 30)
		b.BackgroundTransparency = 0.08
		b.Font = Enum.Font.GothamBold
		b.TextSize = 14
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Selectable = false
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 14)
		b.Parent = gui
		return b
	end
	local badge = button(5, 172)
	local station = button(57, 214)
	local off = button(109, 214)
	local seat: BasePart? = nil
	local enabled = false
	local held: Enum.KeyCode? = nil
	local timeoutAt = 0

	local function refresh()
		local ready = sound.IsLoaded and sound.TimeLength > 0
		if not enabled then
			sound:Stop()
			badge.Text = "RADIO   ·   OFF"
		elseif ready then
			-- El mismo instante UTC da el mismo punto del bucle en cualquier servidor.
			local length = sound.TimeLength
			local target = workspace:GetServerTimeNow() % length
			local drift = (sound.TimePosition - target + length / 2) % length - length / 2
			if not sound.IsPlaying then
				sound.TimePosition = target
				sound:Play()
			elseif math.abs(drift) > 0.35 then
				sound.TimePosition = target
			end
			badge.Text = "●  RASPA FM   ・   ▾"
		else
			badge.Text = if os.clock() < timeoutAt then "RASPA FM   ·   …" else "SIN SEÑAL   ▾"
		end
		badge.TextColor3 = if enabled then mint else Color3.new(1, 1, 1)
		station.TextColor3 = badge.TextColor3
		off.TextColor3 = if enabled then Color3.new(1, 1, 1) else mint
	end

	local function close()
		held = nil
		station.Visible = false
		off.Visible = false
		Actions:UnbindAction("RadioChoice")
	end

	local function choose(on: boolean)
		close()
		if not seat then
			return
		end
		enabled = on
		timeoutAt = os.clock() + 10
		refresh()
	end

	local function open(key: Enum.KeyCode?)
		held = key
		local pad = key == Enum.KeyCode.DPadLeft
		station.Text = if pad then "→    RASPA FM" elseif key then ".    RASPA FM" else "RASPA FM"
		off.Text = if key then "X    APAGAR RADIO" else "APAGAR RADIO"
		station.Visible = true
		off.Visible = true
		Actions:BindActionAtPriority("RadioChoice", function(_, state, input)
			if state == Enum.UserInputState.Begin then
				choose(input.KeyCode == Enum.KeyCode.DPadRight)
			end
			return Enum.ContextActionResult.Sink
		end, false, 3100, Enum.KeyCode.ButtonX, Enum.KeyCode.X, Enum.KeyCode.DPadRight)
	end

	local function control(_, state, input)
		if Input:GetFocusedTextBox() then
			return Enum.ContextActionResult.Pass
		end
		local key = input.KeyCode
		if state == Enum.UserInputState.Begin then
			if key == Enum.KeyCode.Period then
				choose(true)
			else
				open(key)
			end
		elseif held == key and (state == Enum.UserInputState.End or state == Enum.UserInputState.Cancel) then
			close()
		end
		return Enum.ContextActionResult.Sink
	end

	badge.Activated:Connect(function()
		if station.Visible then
			close()
		else
			open(nil)
		end
	end)
	station.Activated:Connect(function()
		choose(true)
	end)
	off.Activated:Connect(function()
		choose(false)
	end)
	Input.WindowFocusReleased:Connect(close)
	Input.TextBoxFocused:Connect(close)
	sound.Loaded:Connect(refresh)

	local function setSeat(part: BasePart?)
		if seat == part then
			return
		end
		seat = part
		gui.Enabled = part ~= nil
		Actions:UnbindAction("RadioMenu")
		if part then
			Actions:BindActionAtPriority(
				"RadioMenu",
				control,
				false,
				3100,
				Enum.KeyCode.DPadLeft,
				Enum.KeyCode.Q,
				Enum.KeyCode.Period
			)
			choose(true)
		else
			close()
			enabled = false
			sound:Stop()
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
			setSeat(if ancestor and h.Health > 0 then part else nil)
		end
		h:GetPropertyChangedSignal("SeatPart"):Connect(update)
		h.Died:Connect(update)
		update()
	end
	player.CharacterRemoving:Connect(function()
		setSeat(nil)
	end)
	player.CharacterAdded:Connect(watch)
	if player.Character then
		task.spawn(watch, player.Character)
	end
	task.spawn(function()
		while gui.Parent do
			task.wait(4)
			if enabled then
				refresh()
			end
		end
	end)
end

return Radio
