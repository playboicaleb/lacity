--!strict
-- Ragdoll propio (sin módulos de terceros): al atropellarte, caer de muy alto o morir, las
-- articulaciones del personaje se cambian por rótulas con límites (BallSocketConstraint) y el
-- cuerpo cae con física. A los pocos segundos te levantas.
-- El servidor decide y cambia las articulaciones (se replica a todos); el cliente dueño del
-- personaje pone el Humanoid en estado Physics y aplica el empujón (él simula su cuerpo).
-- Funciona con Motor6D clásicos y con AnimationConstraint (Avatar Joint Upgrade de R15).

local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared

local Net = require(Shared.Net)

local RagdollService = {}

local DURATION = { car = 3, fall = 2.5, hit = 2 }
local MAX_IMPULSE = 260 -- cambio de velocidad máximo (studs/s) que acepta del cliente

type Saved = { joints: { Instance }, created: { Instance }, collide: { [BasePart]: boolean } }
local active: { [Model]: Saved } = {}
local lastRequest: { [Player]: number } = {}

local function socket(parent: Instance, a0: Attachment, a1: Attachment, created: { Instance })
	local bs = Instance.new("BallSocketConstraint")
	bs.Name = "RagdollSocket"
	bs.Attachment0 = a0
	bs.Attachment1 = a1
	bs.LimitsEnabled = true
	bs.UpperAngle = 50
	bs.TwistLimitsEnabled = true
	bs.TwistLowerAngle = -40
	bs.TwistUpperAngle = 40
	bs.Parent = parent
	table.insert(created, bs)
end

function RagdollService.isRagdolled(character: Model): boolean
	return active[character] ~= nil
end

function RagdollService.unragdoll(character: Model)
	local saved = active[character]
	if not saved then
		return
	end
	active[character] = nil
	for _, inst in saved.created do
		inst:Destroy()
	end
	for _, joint in saved.joints do
		(joint :: any).Enabled = true
	end
	for part, value in saved.collide do
		part.CanCollide = value
	end
	local player = Players:GetPlayerFromCharacter(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if player and humanoid and humanoid.Health > 0 then
		Net.get("Ragdoll"):FireClient(player, false)
	end
end

-- duration nil = para siempre (muerte)
function RagdollService.ragdoll(character: Model, duration: number?, impulse: Vector3?)
	if active[character] then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.SeatPart then
		return
	end
	local saved: Saved = { joints = {}, created = {}, collide = {} }
	for _, joint in character:GetDescendants() do
		if joint:IsA("Motor6D") and joint.Name ~= "Root" and joint.Name ~= "RootJoint" and joint.Enabled then
			local p0, p1 = joint.Part0, joint.Part1
			if p0 and p1 then
				local a0 = Instance.new("Attachment")
				a0.Name = "RagdollA0"
				a0.CFrame = joint.C0
				a0.Parent = p0
				local a1 = Instance.new("Attachment")
				a1.Name = "RagdollA1"
				a1.CFrame = joint.C1
				a1.Parent = p1
				table.insert(saved.created, a0)
				table.insert(saved.created, a1)
				socket(p1, a0, a1, saved.created)
				joint.Enabled = false
				table.insert(saved.joints, joint)
			end
		elseif joint:IsA("AnimationConstraint") and joint.Enabled then
			local a0, a1 = joint.Attachment0, joint.Attachment1
			local p1 = a1 and a1.Parent
			if
				a0
				and a1
				and p1
				and p1.Name ~= "HumanoidRootPart"
				and (a0.Parent :: Instance).Name ~= "HumanoidRootPart"
			then
				socket(p1, a0, a1, saved.created)
				joint.Enabled = false
				table.insert(saved.joints, joint)
			end
		end
	end
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			saved.collide[part] = part.CanCollide
			part.CanCollide = true
		end
	end
	active[character] = saved

	local player = Players:GetPlayerFromCharacter(character)
	if player then
		Net.get("Ragdoll"):FireClient(player, true, impulse)
	end
	if duration then
		task.delay(duration, function()
			if character.Parent then
				RagdollService.unragdoll(character)
			end
		end)
	end
end

function RagdollService.start()
	local function setup(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if not humanoid then
			return
		end
		humanoid.BreakJointsOnDeath = false
		humanoid.RequiresNeck = false
		humanoid.Died:Connect(function()
			RagdollService.ragdoll(character, nil, nil)
		end)
		character.Destroying:Connect(function()
			active[character] = nil
		end)
	end
	local function track(player: Player)
		player.CharacterAdded:Connect(setup)
		if player.Character then
			task.spawn(setup, player.Character)
		end
	end
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)

	-- el cliente avisa de su propio atropello o caída (solo puede tumbarse a sí mismo)
	Net.get("RagdollRequest").OnServerEvent:Connect(function(player, reason, impulse)
		local now = os.clock()
		if now - (lastRequest[player] or 0) < 1 or typeof(reason) ~= "string" or not DURATION[reason] then
			return
		end
		lastRequest[player] = now
		local push: Vector3? = nil
		if typeof(impulse) == "Vector3" and impulse.Magnitude == impulse.Magnitude then
			push = if impulse.Magnitude > MAX_IMPULSE then impulse.Unit * MAX_IMPULSE else impulse
		end
		local character = player.Character
		if character then
			RagdollService.ragdoll(character, DURATION[reason], push)
		end
	end)
end

return RagdollService
