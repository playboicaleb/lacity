--!strict
-- Mezcla los clips del avatar, sin sustituir Animate ni sus saltos.
local Stride = {}
function Stride.bind(h: Humanoid, character: Model): () -> ()
	local walk: AnimationTrack? = nil
	local run: AnimationTrack? = nil
	local retry = 0
	local function clip(group: string, name: string): AnimationTrack?
		local animate = character:FindFirstChild("Animate")
		local folder = animate and animate:FindFirstChild(group)
		local anim = folder and folder:FindFirstChild(name)
		local animator = h:FindFirstChildOfClass("Animator")
		if not animator or not anim or not anim:IsA("Animation") then
			return nil
		end
		local ok, track = pcall(function()
			return animator:LoadAnimation(anim)
		end)
		if not ok then
			return nil
		end
		track.Priority = Enum.AnimationPriority.Movement
		track.Looped = true
		return track
	end
	local function blend(t: AnimationTrack, weight: number, rate: number, ground: boolean)
		if not ground then
			if t.IsPlaying then
				t:Stop(0.12)
			end
			return
		end
		if not t.IsPlaying then
			t:Play(0.14, 0.001, rate)
		end
		t:AdjustWeight(math.max(0.001, weight), 0.09)
		t:AdjustSpeed(rate)
	end
	local conn = game:GetService("RunService").PreAnimation:Connect(function()
		if not walk or not run then
			if os.clock() < retry then
				return
			end
			retry = os.clock() + 1
			walk = walk or clip("walk", "WalkAnim")
			run = run or clip("run", "RunAnim")
		end
		local root = h.RootPart
		if not root or not walk or not run then
			return
		end
		local v = root.AssemblyLinearVelocity
		local actual = math.min(h.WalkSpeed, Vector3.new(v.X, 0, v.Z).Magnitude)
		local ground = not h.Sit
			and h:GetState() == Enum.HumanoidStateType.Running
			and actual > 1
			and h.MoveDirection.Magnitude > 0.02
		local alpha = math.clamp((actual - 7.8) / 5.5, 0, 1)
		blend(walk, 1 - alpha, math.clamp(actual / 5.82, 0.45, 1.34), ground)
		blend(run, alpha, math.clamp(actual / 13.5, 0.76, 1.63), ground)
	end)
	return function()
		conn:Disconnect()
		for _, track in { walk, run } do
			track:Stop(0.12)
			track:Destroy()
		end
	end
end
return Stride
