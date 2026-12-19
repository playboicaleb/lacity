--!strict
-- El mismo porcentaje en dos paquetes distintos no garantiza las mismas medidas.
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

local bodyParts = { "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }

function AvatarService.standardize(desc: HumanoidDescription): boolean
	local changed = false
	for key, value in AvatarService.SCALES do
		if (desc :: any)[key] ~= value then
			(desc :: any)[key] = value
			changed = true
		end
	end
	-- El ID 0 selecciona la pieza R15 de Roblox. Se conserva Face y el vestuario.
	for _, key in bodyParts do
		if (desc :: any)[key] ~= 0 then
			(desc :: any)[key] = 0
			changed = true
		end
	end
	return changed
end

function AvatarService.normalize(humanoid: Humanoid)
	local desc = humanoid:GetAppliedDescription()
	if AvatarService.standardize(desc) then
		humanoid:ApplyDescriptionResetAsync(desc)
	end
end

function AvatarService.start()
	local function watch(player: Player)
		local last: Model? = nil
		local function loaded(character: Model)
			if last == character or player.Character ~= character then
				return
			end
			last = character
			local h = character:WaitForChild("Humanoid", 10)
			if not h or not h:IsA("Humanoid") or h.RigType ~= Enum.HumanoidRigType.R15 then
				warn("[Avatar] Se esperaba un personaje R15", player.UserId)
				return
			end
			for attempt = 1, 3 do
				if player.Character ~= character or not h.Parent then
					return
				end
				local ok, err = pcall(AvatarService.normalize, h)
				if ok then
					return
				end
				warn("[Avatar] Error al aplicar el cuerpo R15", player.UserId, attempt, err)
				if attempt < 3 then
					task.wait(attempt)
				end
			end
		end
		player.CharacterAppearanceLoaded:Connect(loaded)
		if player.Character and player:HasAppearanceLoaded() then
			task.spawn(loaded, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return AvatarService
