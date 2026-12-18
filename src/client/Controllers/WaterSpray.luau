local Splash = require(game:GetService("ReplicatedStorage").Shared.Physics.Splash)
local random = Random.new()
local function emitter(parent, texture)
	local p = Instance.new("ParticleEmitter")
	p.Texture = "rbxassetid://" .. texture
	p.Rate = 0
	p.Lifetime = NumberRange.new(0.35, 0.7)
	p.Color = ColorSequence.new(Color3.fromRGB(186, 221, 232), Color3.new(1, 1, 1))
	p.Transparency = NumberSequence.new(0.12, 1)
	p.SpreadAngle = Vector2.new(48, 48)
	p.Acceleration = Vector3.new(0, -56, 0)
	p.Parent = parent
	return p
end
local function new(gui)
	local pool, lens = {}, {}
	local index = 0
	local attachment, dense, mist, ring, froth
	local function init()
		attachment = Instance.new("Attachment")
		attachment.Name = "WaterSpray"
		attachment.Parent = workspace.Terrain
		dense = emitter(attachment, "16829556885")
		mist = emitter(attachment, "17082061238")
		ring = emitter(attachment, "16811365086")
		ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		ring.Speed = NumberRange.new(0.08)
		ring.Acceleration = Vector3.zero
		ring.Rotation = NumberRange.new(0, 360)
		ring.SpreadAngle = Vector2.zero
		froth = ring:Clone()
		froth.Texture = "rbxassetid://16808075391"
		froth.Size = NumberSequence.new(3, 6)
		froth.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.54),
			NumberSequenceKeypoint.new(1, 1),
		})
		froth.Lifetime = NumberRange.new(0.32, 0.55)
		froth.Parent = attachment
	end
	local function crest(point)
		if not attachment then
			init()
		end
		attachment.WorldPosition = point
		froth:Emit(1)
	end
	local function wet(power)
		for _ = 1, math.ceil(3 + power * 3) do
			if #lens >= 22 then
				break
			end
			local image = Instance.new("ImageLabel")
			image.BackgroundTransparency = 1
			image.Image = "rbxassetid://17082061238"
			image.ImageTransparency = 0.27
			local size = random:NextInteger(42, 125)
			image.Size = UDim2.fromOffset(size, size)
			image.Position = UDim2.fromScale(random:NextNumber(-0.06, 0.94), random:NextNumber(-0.1, 0.84))
			image.Rotation = random:NextInteger(-180, 180)
			image.Parent = gui
			table.insert(
				lens,
				{ image = image, age = 0, life = random:NextNumber(0.55, 1.65), start = image.Position }
			)
		end
	end
	local function emit(origin, mass, velocity, kind, quality, foam)
		if not attachment then
			init()
		end
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		local power = Splash.intensity(mass, velocity.Y, speed)
		local small = kind == "stroke" or kind == "wake"
		if small then
			power = math.min(power * 0.3, 0.8)
		end
		local radius = if small then 0.4 else 0.32 + power * 0.55
		local lift = if small then 6 else 10 + power * 6
		attachment.WorldPosition = origin + Vector3.yAxis * 0.15
		dense.Size = NumberSequence.new(radius * 1.4, radius * 3.6)
		dense.Speed = NumberRange.new(lift * 0.32, lift * 0.8)
		dense:Emit(if small then 1 else math.ceil(3 + power * 4))
		mist.Size = NumberSequence.new(radius * 2, radius * 5)
		mist.Speed = NumberRange.new(lift * 0.65, lift * 1.2)
		mist:Emit(if small then 2 else math.ceil(5 + power * 5))
		if foam then
			ring.Size = NumberSequence.new(radius * 1.7, radius * 6)
			ring:Emit(1)
		end
		if
			kind == "face"
			or (kind == "Car" and (workspace.CurrentCamera.CFrame.Position - origin).Magnitude < 8)
		then
			wet(power)
		end
		-- Gotas balísticas locales. Se reciclan en orden de emisión.
		local cap = Splash.limit(quality)
		local count = if small then 3 else math.min(cap, math.ceil(9 + power * 13))
		for _ = 1, count do
			index = index % cap + 1
			local drop = pool[index]
			if not drop then
				local ball = Instance.new("Part")
				ball.Shape = Enum.PartType.Ball
				ball.Name = "WaterDrop"
				ball.Anchored = true
				ball.CanCollide = false
				ball.CanQuery = false
				ball.CanTouch = false
				ball.CastShadow = false
				ball.Color = Color3.fromRGB(204, 235, 244)
				ball.Reflectance = 0.23
				ball.Material = Enum.Material.Glass
				drop = { ball = ball }
				pool[index] = drop
			end
			local angle = random:NextNumber(0, math.pi * 2)
			local radial = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local diameter = random:NextNumber(0.055, 0.16) * (1 + power * 0.1)
			drop.ball.Size = Vector3.one * diameter
			drop.origin = origin + radial * radius * random:NextNumber(0.1, 1)
			drop.v = radial * random:NextNumber(0.2, 0.77) * lift
				+ Vector3.yAxis * lift * random:NextNumber(0.52, 1.32)
				+ Vector3.new(velocity.X, 0, velocity.Z) * 0.08
			drop.age = 0
			drop.ball.Position = drop.origin
			drop.ball.Transparency = 0.15
			drop.ball.Parent = workspace
		end
	end
	local function step(dt)
		for _, drop in pool do
			if not drop.ball.Parent then
				continue
			end
			drop.age += dt
			local t = drop.age
			local offset = drop.v * t - Vector3.yAxis * (43 * t * t)
			if offset.Y < 0 or t > 1.25 then
				drop.ball.Parent = nil
			else
				drop.ball.Position = drop.origin + offset
				drop.ball.Transparency = 0.16 + 0.5 * t
			end
		end
		for i = #lens, 1, -1 do
			local d = lens[i]
			d.age += dt
			local progress = math.min(1, d.age / d.life)
			d.image.Position = d.start + UDim2.fromOffset(0, progress ^ 2 * 54)
			d.image.ImageTransparency = 0.27 + 0.73 * progress
			if progress >= 1 then
				d.image:Destroy()
				table.remove(lens, i)
			end
		end
	end
	local function clear()
		if attachment then
			attachment:Destroy()
			attachment = nil
		end
		for _, d in pool do
			d.ball:Destroy()
		end
		for _, d in lens do
			d.image:Destroy()
		end
		table.clear(pool)
		table.clear(lens)
		index = 0
	end
	return { crest = crest, emit = emit, step = step, clear = clear }
end
return { new = new }
