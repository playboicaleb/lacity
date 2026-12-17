-- Solo el servidor decide cuándo empieza y termina el ragdoll.
local player = game:GetService("Players").LocalPlayer
local function watch(character)
	local h = character:WaitForChild("Humanoid", 10)
	if not h or character ~= player.Character then
		return
	end
	local active = false
	local function update()
		if h.Health <= 0 or player.Character ~= character then
			return
		end
		if character:GetAttribute("R15Fallen") then
			active = true
			h:ChangeState(Enum.HumanoidStateType.Physics)
		elseif active then
			active = false
			h:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
	character:GetAttributeChangedSignal("R15Fallen"):Connect(update)
	update()
end
local function start()
	player.CharacterAdded:Connect(watch)
	if player.Character then
		task.spawn(watch, player.Character)
	end
end
return { start = start }
