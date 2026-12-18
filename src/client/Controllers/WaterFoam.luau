-- Una sola malla local. Bandas con topología fija para rompiente, dos estelas y tres impactos.
local storage = game:GetService("ReplicatedStorage")
local assets = game:GetService("AssetService")
local water = require(storage.Shared.Physics.WaterLab)
local beach = require(storage.Shared.Physics.Breakers)
local texture = require(storage.Shared.Vendor.InfiniteOcean.SurfaceTexture)
local V = Vector3.new
local function new()
	local mesh, part, shore, wakes, rings, reef
	local token, count, usedTexture = 0, 0, false
	local function clear()
		token += 1
		if part then
			part:Destroy()
			part = nil
		end
		if mesh then
			mesh:Destroy()
			mesh = nil
		end
		if usedTexture then
			texture.Stop()
			usedTexture = false
		end
		count = 0
	end
	local function start(engine, quality)
		clear()
		local id = token
		task.spawn(function()
			local m
			local ok, err = pcall(function()
				m = assert(assets:CreateEditableMesh())
				local vertices = 0
				local function band(n, rows, repeatCount)
					local strip = { n = n, rows = rows }
					local function triangle(a, b, c)
						local f = m:AddTriangle(a.id, b.id, c.id)
						m:SetFaceColors(f, { a.color, b.color, c.color })
						m:SetFaceUVs(f, { a.uv, b.uv, c.uv })
					end
					for i = 0, n do
						local col = {}
						strip[i] = col
						for j = 0, rows do
							vertices += 1
							local point = {
								id = m:AddVertex(
									V(
										(i / n - 0.5) * 480,
										if (i + j) % 2 == 0 then 16 else -16,
										(j / rows - 0.5) * 480
									)
								),
								color = m:AddColor(Color3.fromRGB(222, 241, 232), 0),
								uv = m:AddUV(Vector2.new(i / n * repeatCount, j / rows)),
							}
							col[j] = point
							if i > 0 and j > 0 then
								local prev = strip[i - 1]
								triangle(prev[j - 1], prev[j], col[j - 1])
								triangle(prev[j], point, col[j - 1])
							end
						end
					end
					return strip
				end
				local coast = band(quality * 16 + 44, 4, 21)
				local rock = band(70, 4, 25)
				local paths = { band(32, 3, 12), band(32, 3, 12) }
				local circles = { band(32, 4, 7), band(32, 4, 7), band(32, 4, 7) }
				-- selene: allow(undefined_variable)
				local surface = assets:CreateMeshPartAsync(Content.fromObject(m))
				if token ~= id then
					surface:Destroy()
					m:Destroy()
					return
				end
				surface.Name = "WaterLabFoam"
				surface.Anchored = true
				surface.CanCollide = false
				surface.CanQuery = false
				surface.CanTouch = false
				surface.CastShadow = false
				pcall(function()
					surface.DoubleSided = true
				end)
				surface.Color = Color3.new(1, 1, 1)
				surface.Transparency = 0.08
				surface.TextureID = "rbxassetid://16808075391"
				if engine ~= 4 then
					usedTexture = true
					texture.SetSmooth(false)
					pcall(function()
						local content = texture.Get()
						-- selene: allow(undefined_variable)
						if content ~= Content.none then
							surface.TextureContent = content
						end
					end)
				end
				shore, wakes, rings, reef = coast, paths, circles, rock
				part, mesh, count = surface, m, vertices
			end)
			if not ok then
				if m then
					m:Destroy()
				end
				warn("Water Lab: espuma sin malla", err)
			end
		end)
	end
	local function draw(root, s, t, trail, events, enabled)
		if not part then
			return
		end
		if not enabled then
			part.Parent = nil
			return
		end
		local center = V(root.Position.X, water.level, root.Position.Z)
		local function put(v, x, y, z, opacity)
			mesh:SetPosition(v.id, V(x, y, z) - center)
			mesh:SetColorAlpha(v.color, math.clamp(opacity, 0, 1))
		end
		local function hide(strip)
			if not strip.visible then
				return
			end
			for i = 0, strip.n do
				for j = 0, strip.rows do
					mesh:SetColorAlpha(strip[i][j].color, 0)
				end
			end
			strip.visible = false
		end
		local function height(x, z)
			local _, h = water.sample(s, x, z, t)
			return water.level + h + 0.11
		end
		if s.Engine == 2 and math.abs(center.Z - 200) < 156 then
			shore.visible = true
			local clock = t * s.Speed / 3
			local cx = math.round(center.X / 4) * 4
			for i = 0, shore.n do
				local x = cx + 4 * (i - shore.n / 2)
				local edge = beach.front(x, clock, s.Height)
				local spread = 5 + math.noise(x / 16, clock % 1024 * 0.27) * 4
				local strength = math.min(1, i / 8, (shore.n - i) / 8)
					* (0.74 + 0.32 * math.sin(x * 0.12 + clock))
				for j = 0, 4 do
					local z = edge - spread * (1 - j / 4) - 0.02
					local y = water.level + beach.surface(x, z, clock, s.Height, 0) + 0.075
					put(shore[i][j], x, y, z, strength * ({ 0, 0.28, 0.78, 1, 0.14 })[j + 1])
				end
			end
		else
			hide(shore)
		end
		if s.Engine == 2 and center.X < -235 and math.abs(center.Z - 90) < 160 then
			reef.visible = true
			local cx = math.clamp(math.round(center.X / 4) * 4, -600, -480)
			for i = 0, reef.n do
				local x = cx + (i - 35) * 4
				local edge = 96 + 5 * math.sin((x + 740) * 0.08)
				local pulse = 0.5 + 0.5 * math.sin(t * 1.65 + 0.12 * x)
				local strength = math.min(1, i / 6, (reef.n - i) / 6) * (0.65 + pulse * 0.34)
				for j = 0, 4 do
					local z = edge - (1 - j / 4) * (9 + 7 * pulse)
					put(reef[i][j], x, height(x, z) + pulse ^ 4 * (j / 4) ^ 6 * 2.1, z, strength * j * 0.25)
				end
			end
		else
			hide(reef)
		end
		for side, strip in wakes do
			if #trail < 2 then
				hide(strip)
				continue
			end
			strip.visible = true
			for i = 0, strip.n do
				local mark = trail[math.min(i + 1, #trail)]
				local age = t - mark.t
				local boat = mark.boat
				local decay = math.clamp(1 - age / (if boat then 4.2 else 1.9), 0, 1)
				local width = if boat then 3.8 + age * 1.6 else 1.6 + age * 0.85
				local offset = if boat then 2.9 + age * 4 else 0.48 + age * 1.25
				local pos = mark.pos + mark.side * ((if side == 1 then 1 else -1) * offset)
				local y = height(pos.X, pos.Z)
				for j = 0, 3 do
					local a = pos + mark.side * ((j / 3 - 0.5) * width)
					local weight = if j == 0
							or j == 3
							or i >= #trail - 1
						then 0
						else decay ^ 0.8 * (if boat then 1 else 0.64)
					put(strip[i][j], a.X, y, a.Z, weight)
				end
			end
		end
		for k, strip in rings do
			local event = events[k]
			if not event then
				hide(strip)
				continue
			end
			strip.visible = true
			local age = t - event.t
			local power = event.power
			local rise = beach.crown(age, power)
			local radius = 0.7 + power * 0.45 + (2 + power) * age
			local fade = math.max(0, 1 - age / event.life)
			for i = 0, strip.n do
				local a = 2 * math.pi * i / strip.n
				local lobe = math.sin(7 * a + event.seed) * 0.27 + math.cos(13 * a) * 0.21
				local x, z = math.cos(a), math.sin(a)
				local r = radius * (1 + lobe * 0.19)
				local y = height(event.pos.X + x * r, event.pos.Z + z * r)
				for j = 0, 4 do
					local distance = r * (0.54 + j * 0.2)
					local up = if j == 3 then rise * (0.8 + lobe) elseif j == 2 then rise * 0.38 else 0
					local weight = if j == 0 or j == 4 then 0 else fade
					put(strip[i][j], event.pos.X + x * distance, y + up, event.pos.Z + z * distance, weight)
				end
			end
		end
		part.CFrame = CFrame.new(center)
		part.Parent = workspace
	end
	return {
		start = start,
		draw = draw,
		clear = clear,
		count = function()
			return count
		end,
	}
end
return { new = new }
