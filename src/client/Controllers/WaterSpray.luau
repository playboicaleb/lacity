local storage = game:GetService("ReplicatedStorage")
local Splash = require(storage.Shared.Physics.Splash)
local function new()
	local trail, events = {}, {}
	local attachment, mist
	local function emit(origin, mass, velocity, kind, quality)
		local t = workspace:GetServerTimeNow()
		local horizontal = velocity * Vector3.new(1, 0, 1)
		local boat = kind == "wake"
		if boat or kind == "stroke" then
			if horizontal.Magnitude < 2 then
				return
			end
			local last = trail[1]
			if last and (boat ~= last.boat or (origin - last.pos).Magnitude > 18 or t - last.t > 0.65) then
				table.clear(trail)
			end
			table.insert(
				trail,
				1,
				{ pos = origin, t = t, side = horizontal.Unit:Cross(Vector3.yAxis), boat = boat }
			)
			if #trail > 33 then
				table.remove(trail)
			end
			return
		end
		local power = Splash.intensity(mass, velocity.Y, horizontal.Magnitude)
		if kind == "face" then
			power = math.min(0.38, power * 0.35)
		end
		table.insert(
			events,
			1,
			{ pos = origin, t = t, power = power, seed = t % 6, life = 1.1 + 0.38 * power }
		)
		if #events > 3 then
			table.remove(events)
		end
		-- Sólo rocío fino sobre el borde. La lámina y la estela viven en WaterFoam.
		if not attachment then
			attachment = Instance.new("Attachment")
			attachment.Name = "WaterMist"
			attachment.Parent = workspace.Terrain
			mist = Instance.new("ParticleEmitter")
			mist.Texture = "rbxassetid://17082061238"
			mist.Rate = 0
			mist.Color = ColorSequence.new(Color3.fromRGB(209, 232, 228))
			mist.Transparency = NumberSequence.new(0.43, 1)
			mist.SpreadAngle = Vector2.new(54, 54)
			mist.Acceleration = Vector3.new(0, -62, 0)
			mist.Lifetime = NumberRange.new(0.22, 0.55)
			mist.Parent = attachment
		end
		attachment.WorldPosition = origin
		mist.Speed = NumberRange.new(6 + power * 2, 11 + power * 5)
		mist.Size = NumberSequence.new(0.45 + power * 0.32, 0.85 + power * 0.6)
		mist:Emit(math.min(Splash.limit(quality), math.ceil(4 + power * 5)))
	end
	-- La cabeza sigue la popa en cada dibujo. El resto conserva su posición mundial.
	local function follow(origin, side, time)
		local last = trail[1]
		if last and (not last.live or (origin - last.pos).Magnitude > 18 or time - last.t > 0.65) then
			table.clear(trail)
		end
		local head = trail[1]
		if not head or time - head.start >= 0.13 then
			head = { live = true, boat = true, start = time }
			table.insert(trail, 1, head)
			if #trail > 33 then
				table.remove(trail)
			end
		end
		head.t, head.pos, head.side = time, origin, side
	end
	local function step()
		local t = workspace:GetServerTimeNow()
		for i = #events, 1, -1 do
			if t - events[i].t > events[i].life then
				table.remove(events, i)
			end
		end
		while #trail > 0 do
			local oldest = trail[#trail]
			if t - oldest.t < (if oldest.boat then 4.2 else 1.9) then
				break
			end
			table.remove(trail)
		end
	end
	local function clear()
		if attachment then
			attachment:Destroy()
			attachment = nil
		end
		table.clear(events)
		table.clear(trail)
	end
	return { follow = follow, emit = emit, step = step, clear = clear, trail = trail, events = events }
end
return { new = new }
