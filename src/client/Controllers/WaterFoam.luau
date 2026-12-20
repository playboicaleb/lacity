-- Una sola malla local. Bandas con topología fija para rompiente, dos estelas y tres impactos.
local storage = game:GetService("ReplicatedStorage")
local assets = game:GetService("AssetService")
local water = require(storage.Shared.Physics.WaterLab)
local beach = require(storage.Shared.Physics.Breakers)
local texture = require(storage.Shared.Physics.SeaFoam)
local pixels = nil
local baking = false
local V = Vector3.new
-- `city` (opcional): { level, height(x, z, t) } para estelas y coronas en la playa de la ciudad.
-- La franja de orilla y el arrecife son del laboratorio; en la ciudad la orilla es CoastFoam.
local function new(city)
	local mesh, part, shore, wakes, rings, reef
	local token, count, image = 0, 0, nil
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
		if image then
			image:Destroy()
			image = nil
		end
		count = 0
	end
	local function start(quality)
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
				local coast = band(quality * 16 + 64, 4, 17)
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
				task.spawn(function()
					if not pixels and not baking then
						baking = true
						pixels = texture.bake(function()
							game:GetService("RunService").Heartbeat:Wait()
						end)
						baking = false
					end
					while baking and token == id do
						game:GetService("RunService").Heartbeat:Wait()
					end
					if token ~= id then
						return
					end
					local size = Vector2.one * texture.size
					pcall(function()
						image = assets:CreateEditableImage({ Size = size })
						if image then
							image:WritePixelsBuffer(Vector2.zero, size, pixels)
							-- selene: allow(undefined_variable)
							surface.TextureContent = Content.fromObject(image)
						end
					end)
				end)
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
		local level = if city then city.level else water.level
		local center = V(root.Position.X, level, root.Position.Z)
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
			if city then
				return level + city.height(x, z, t) + 0.11
			end
			local _, h = water.sample(s, x, z, t)
			return water.level + h + 0.11
		end
		if not city and s.Engine == 2 and math.abs(center.Z - 200) < 156 then
			shore.visible = true
			local clock = t * s.Speed / 3
			local cx = math.round(center.X / 3) * 3
			for i = 0, shore.n do
				local x = cx + 3 * (i - shore.n / 2)
				local edge = beach.front(x, clock, s.Height)
				local spread, strength = beach.froth(x, clock)
				strength *= math.min(1, i / 8, (shore.n - i) / 8)
				for j = 0, 4 do
					local z = edge - spread * (1 - j / 4) - 0.02
					local y = water.level + beach.runup(z, edge) + 0.045
					local point = shore[i][j]
					mesh:SetUV(point.uv, Vector2.new(texture.uv(x, z, clock)))
					put(point, x, y, z, strength * ({ 0, 0.25, 0.65, 1, 0.08 })[j + 1])
				end
			end
		else
			hide(shore)
		end
		if not city and s.Engine == 2 and center.X < -235 and math.abs(center.Z - 90) < 160 then
			reef.visible = true
			local cx = math.clamp(math.round(center.X / 4) * 4, -600, -480)
			for i = 0, reef.n do
				local x = cx + (i - 35) * 4
				local edge = 96 + 5 * math.noise(x / 19, 5.7)
				local pulse = math.clamp((beach.front(x, t, 4) - 200.5) / 8, 0, 1)
				local strength = math.min(1, i / 6, (reef.n - i) / 6) * (0.65 + pulse * 0.34)
				for j = 0, 4 do
					local z = edge - (1 - j / 4) * (9 + 7 * pulse)
					mesh:SetUV(reef[i][j].uv, Vector2.new(texture.uv(x, z, t)))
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
					local point = strip[i][j]
					local u, v = texture.uv(a.X, a.Z, t)
					mesh:SetUV(point.uv, Vector2.new(u, v))
					put(point, a.X, y, a.Z, weight)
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
		-- Para las fotos de la nube (tools/eyes/agua).
		handles = function()
			return mesh, part
		end,
	}
end
return { new = new }
