--!strict
local Actions = game:GetService("ContextActionService")
local Input = game:GetService("UserInputService")
local player = game:GetService("Players").LocalPlayer
local Net = require(game:GetService("ReplicatedStorage").Shared.Net)
local SprintController = {}
local ACTION = "LaCitySprint"

function SprintController.start()
	local remote = Net.get("Sprint")
	local requested = false
	local current: Humanoid? = nil
	local listeners: { RBXScriptConnection } = {}
	local function set(enabled: boolean)
		if requested == enabled then
			return
		end
		requested = enabled
		Actions:SetTitle(ACTION, if enabled then "Andar" else "Correr")
		if player.Character then
			remote:FireServer(player.Character, enabled)
		end
	end
	local function reset()
		set(false)
	end
	local function handle(_: string, state: Enum.UserInputState, input: InputObject)
		local h = current
		if not h or h.Health <= 0 or h.Sit or h.PlatformStand or Input:GetFocusedTextBox() then
			reset()
			return Enum.ContextActionResult.Pass
		end
		local hold = input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift
		if state == Enum.UserInputState.Begin then
			set(hold or not requested)
		elseif state == Enum.UserInputState.Cancel or (hold and state == Enum.UserInputState.End) then
			reset()
		end
		return Enum.ContextActionResult.Sink
	end

	local function detach()
		reset()
		Actions:UnbindAction(ACTION)
		for _, listener in listeners do
			listener:Disconnect()
		end
		table.clear(listeners)
		current = nil
	end
	local function watch(character: Model)
		local h = character:WaitForChild("Humanoid", 10)
		if not h or not h:IsA("Humanoid") or player.Character ~= character then
			return
		end
		detach()
		current = h
		local function refresh()
			reset()
			Actions:UnbindAction(ACTION)
			if h.Health > 0 and not h.Sit and not h.PlatformStand then
				Actions:BindAction(
					ACTION,
					handle,
					true,
					Enum.KeyCode.LeftShift,
					Enum.KeyCode.RightShift,
					Enum.KeyCode.ButtonL3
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
	Input.WindowFocusReleased:Connect(reset)
	Input.TextBoxFocused:Connect(reset)
	player.CharacterRemoving:Connect(detach)
	player.CharacterAdded:Connect(watch)
	if player.Character then
		task.spawn(watch, player.Character)
	end
end
return SprintController
