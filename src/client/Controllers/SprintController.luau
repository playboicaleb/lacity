--!strict
local Stride = require(script.Parent.Stride)
local Actions = game:GetService("ContextActionService")
local Input = game:GetService("UserInputService")
local Gui = game:GetService("GuiService")
local player = game:GetService("Players").LocalPlayer
local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
local SprintController = {}
local ACTION = "LaCitySprint"
local PAD_ACTION = "LaCitySprintPad"
-- Stick izquierdo a fondo durante este tiempo = correr (no depende de botones que iOS o los
-- controles nativos pueden quedarse).
local STICK_FULL = 0.9
local STICK_RELEASE = 0.55
local STICK_DELAY = 0.3

function SprintController.start()
	local remote = Net.get("Sprint")
	local requested = false
	local auto = false -- correr automático por stick a fondo
	local fullSince: number? = nil
	local cleanup: (() -> ())? = nil
	local gui = Instance.new("ScreenGui")
	gui.Name = "Energy"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromOffset(138, 5)
	bar.Position = UDim2.new(0.5, -69, 1, -64)
	bar.BackgroundColor3 = Color3.fromRGB(18, 35, 53)
	bar.BorderSizePixel = 0
	bar.Visible = false
	bar.Parent = gui
	local fill = Instance.new("Frame")
	fill.BorderSizePixel = 0
	fill.Parent = bar
	local label = Instance.new("TextLabel")
	label.Name = "GamepadSprint"
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -70)
	label.Size = UDim2.fromOffset(168, 24)
	label.BackgroundColor3 = bar.BackgroundColor3
	label.BackgroundTransparency = 0.2
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextSize = 14
	label.Font = Enum.Font.GothamBold
	label.Visible = false
	label.Parent = gui
	local pad: Enum.UserInputType? = nil
	local current: Humanoid? = nil
	local listeners: { RBXScriptConnection } = {}
	local function feedback()
		local h = current
		label.Visible = (requested or auto) and pad ~= nil and h ~= nil
		if not label.Visible or not h then
			return
		end
		if not h:GetAttribute("SprintRequested") then
			label.Text = "Sprint…"
		elseif h:GetAttribute("Tired") then
			label.Text = "Recuperando energía"
		else
			label.Text = "Sprint activado"
		end
	end
	local function send()
		if player.Character and current then
			remote:FireServer(
				player.Character,
				requested or auto,
				current:GetAttribute("OrbitLocked") == true
			)
		end
	end
	local function set(enabled: boolean, controller: Enum.UserInputType?)
		if requested == enabled then
			return
		end
		requested = enabled
		pad = if enabled then controller else nil
		feedback()
		Actions:SetTitle(ACTION, if enabled then "Andar" else "Correr")
		send()
	end
	local function setAuto(enabled: boolean)
		if auto == enabled then
			return
		end
		auto = enabled
		if enabled and not pad then
			pad = Enum.UserInputType.Gamepad1
		elseif not enabled and not requested then
			pad = nil
		end
		feedback()
		send()
	end
	local function reset()
		fullSince = nil
		setAuto(false)
		set(false)
	end
	local function canRun(): boolean
		local h = current
		return h ~= nil
			and h.Health > 0
			and not h.Sit
			and h.SeatPart == nil
			and not h.PlatformStand
			and not Gui.MenuIsOpen
			and Input:GetFocusedTextBox() == nil
	end
	-- Mando: L3, cruceta arriba o B alternan correr. Van por ContextActionService con prioridad
	-- alta para que los controles nativos no se queden la pulsación (antes se leían en InputBegan
	-- y en el mando de Caleb no llegaban). Además, el stick a fondo corre solo.
	local function padHandle(_: string, state: Enum.UserInputState, input: InputObject)
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Pass
		end
		if not canRun() then
			return Enum.ContextActionResult.Pass
		end
		if input.KeyCode == Enum.KeyCode.DPadUp and Gui.SelectedObject then
			return Enum.ContextActionResult.Pass
		end
		set(not requested, input.UserInputType)
		return Enum.ContextActionResult.Sink
	end
	Input.InputChanged:Connect(function(key)
		if key.KeyCode ~= Enum.KeyCode.Thumbstick1 then
			return
		end
		local amount = Vector2.new(key.Position.X, key.Position.Y).Magnitude
		if amount >= STICK_FULL then
			fullSince = fullSince or os.clock()
		elseif amount < STICK_RELEASE then
			fullSince = nil
			setAuto(false)
		end
	end)
	game:GetService("RunService").Heartbeat:Connect(function()
		if fullSince and not auto and os.clock() - fullSince >= STICK_DELAY and canRun() then
			setAuto(true)
		end
	end)
	Input.GamepadDisconnected:Connect(function(device)
		if device == pad then
			reset()
		end
	end)
	local function handle(_: string, state: Enum.UserInputState, input: InputObject)
		local h = current
		if not h or h.Health <= 0 or h.Sit or h.PlatformStand or Input:GetFocusedTextBox() then
			reset()
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Cancel then
			if not pad then
				reset()
			end
			return Enum.ContextActionResult.Pass
		end
		local hold = input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift
		if state == Enum.UserInputState.Begin then
			set(hold or not requested)
		elseif hold and state == Enum.UserInputState.End and not pad then
			reset()
		end
		return Enum.ContextActionResult.Sink
	end

	local function detach()
		reset()
		Actions:UnbindAction(ACTION)
		Actions:UnbindAction(PAD_ACTION)
		for _, listener in listeners do
			listener:Disconnect()
		end
		table.clear(listeners)
		if cleanup then
			cleanup()
			cleanup = nil
		end
		bar.Visible = false
		current = nil
	end
	local function watch(character: Model)
		local h = character:WaitForChild("Humanoid", 10)
		if not h or not h:IsA("Humanoid") or player.Character ~= character then
			return
		end
		detach()
		current = h
		cleanup = Stride.bind(h, character)
		local function energy()
			feedback()
			local amount = h:GetAttribute("Energy") or 100
			bar.Visible = amount < 100
			fill.Size = UDim2.fromScale(amount / 100, 1)
			fill.BackgroundColor3 = if h:GetAttribute("Tired")
				then Color3.fromRGB(255, 160, 79)
				else Color3.fromRGB(62, 217, 182)
		end
		energy()
		table.insert(listeners, h:GetAttributeChangedSignal("OrbitLocked"):Connect(send))
		for _, key in { "Energy", "Tired", "SprintRequested" } do
			table.insert(listeners, h:GetAttributeChangedSignal(key):Connect(energy))
		end
		local function refresh()
			reset()
			Actions:UnbindAction(ACTION)
			Actions:UnbindAction(PAD_ACTION)
			if h.Health > 0 and not h.Sit and not h.PlatformStand then
				Actions:BindAction(ACTION, handle, true, Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift)
				Actions:BindActionAtPriority(
					PAD_ACTION,
					padHandle,
					false,
					Enum.ContextActionPriority.High.Value + 10,
					Enum.KeyCode.ButtonL3,
					Enum.KeyCode.DPadUp,
					Enum.KeyCode.ButtonB
				)
				Actions:SetTitle(ACTION, "Correr")
				Actions:SetPosition(ACTION, UDim2.new(1, -150, 1, -100))
			end
		end
		table.insert(listeners, h:GetPropertyChangedSignal("Sit"):Connect(refresh))
		table.insert(listeners, h:GetPropertyChangedSignal("PlatformStand"):Connect(refresh))
		table.insert(listeners, h.Died:Connect(detach))
		refresh()
	end
	Gui.MenuOpened:Connect(reset)
	Input.WindowFocusReleased:Connect(reset)
	Input.TextBoxFocused:Connect(reset)
	player.CharacterRemoving:Connect(detach)
	player.CharacterAdded:Connect(watch)
	if player.Character then
		task.spawn(watch, player.Character)
	end
end
return SprintController
