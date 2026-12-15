--!strict
-- Tamaño de avatar único (R15 estándar): altura, anchura, profundidad y cabeza al 100 %,
-- sin proporciones Rthro. Cada jugador conserva ropa, pelo, cara y accesorios.
-- Así los coches (taller AC) se calibran para un solo tamaño y caben todos.

local Players = game:GetService("Players")

local AvatarService = {}

AvatarService.SCALES = {
	HeightScale = 1,
	WidthScale = 1,
	DepthScale = 1,
	HeadScale = 1,
	ProportionScale = 0,
	BodyTypeScale = 0,
}

local function normalize(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") or humanoid.RigType ~= Enum.HumanoidRigType.R15 then
		return
	end
	local ok, desc = pcall(humanoid.GetAppliedDescription, humanoid)
	if not ok or not desc then
		return
	end
	local changed = false
	for key, value in AvatarService.SCALES do
		if math.abs((desc :: any)[key] - value) > 0.001 then
			(desc :: any)[key] = value
			changed = true
		end
	end
	if changed then
		pcall(humanoid.ApplyDescription, humanoid, desc)
	end
end

function AvatarService.start()
	local function watch(player: Player)
		player.CharacterAppearanceLoaded:Connect(normalize)
		if player.Character and player:HasAppearanceLoaded() then
			task.spawn(normalize, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return AvatarService
