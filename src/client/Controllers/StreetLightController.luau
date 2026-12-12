--!strict
-- Farolas que alumbran de noche. Los faroles de la tienda no traen luz (de día no hace falta y
-- cientos de luces hunden los FPS en el iPhone), así que el cliente tiene un grupo fijo de
-- focos y, de noche, los coloca en las farolas más cercanas a la cámara (etiqueta "StreetLamp",
-- la pone LibraryService.prop). El coste es siempre el mismo, haya las farolas que haya.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local StreetLightController = {}

local POOL = 28 -- focos a la vez
local RADIUS = 600 -- studs: más lejos no se nota
local COLOR = Color3.fromRGB(255, 196, 138) -- sodio cálido
local NIGHT_START, NIGHT_END = 17.6, 6.4 -- horas del reloj de Roblox

type Light = { att: Attachment, spot: SpotLight, glow: PointLight }

local heads: { [Instance]: Vector3 } = {}

local function head(lamp: Instance): Vector3?
	local cached = heads[lamp]
	if cached then
		return cached
	end
	if not lamp:IsA("Model") or not lamp:IsDescendantOf(workspace) then
		return nil
	end
	-- la cabeza cuelga sobre la calzada: centro de la caja en planta, un poco bajo la parte de arriba
	local cf, size = lamp:GetBoundingBox()
	local pos = cf.Position + Vector3.new(0, size.Y / 2 - 1.2, 0)
	heads[lamp] = pos
	return pos
end

local function isNight(): boolean
	local t = Lighting.ClockTime
	return t >= NIGHT_START or t < NIGHT_END
end

function StreetLightController.start()
	CollectionService:GetInstanceRemovedSignal("StreetLamp"):Connect(function(lamp)
		heads[lamp] = nil
	end)
	local lights: { Light } = {}
	for i = 1, POOL do
		local att = Instance.new("Attachment")
		att.Name = "StreetLight" .. i
		att.Parent = workspace.Terrain
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Bottom
		spot.Angle = 120
		spot.Range = 48
		spot.Brightness = 2.6
		spot.Color = COLOR
		spot.Shadows = false
		spot.Enabled = false
		spot.Parent = att
		-- brillo suave alrededor de la bombilla, para que la farola se vea encendida
		local glow = Instance.new("PointLight")
		glow.Range = 9
		glow.Brightness = 1.4
		glow.Color = COLOR
		glow.Shadows = false
		glow.Enabled = false
		glow.Parent = att
		table.insert(lights, { att = att, spot = spot, glow = glow })
	end

	task.spawn(function()
		while true do
			local night = isNight()
			local used = 0
			if night then
				local cam = workspace.CurrentCamera.CFrame.Position
				local near = {}
				for _, lamp in CollectionService:GetTagged("StreetLamp") do
					local p = head(lamp)
					if p then
						local d = (p - cam).Magnitude
						if d < RADIUS then
							table.insert(near, { p = p, d = d })
						end
					end
				end
				table.sort(near, function(a, b)
					return a.d < b.d
				end)
				used = math.min(#near, POOL)
				for i = 1, used do
					local l = lights[i]
					l.att.WorldPosition = near[i].p
					l.spot.Enabled = true
					l.glow.Enabled = true
				end
			end
			for i = used + 1, POOL do
				lights[i].spot.Enabled = false
				lights[i].glow.Enabled = false
			end
			task.wait(if night then 0.5 else 5)
		end
	end)
end

return StreetLightController
