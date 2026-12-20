--!strict
-- El archivo GLB conserva el prefijo de cada conjunto al fusionar por material.
local Workshop = {}
local profiles = {
	LC01 = { 16, 8, 4.55, 9.6, 1.24, 1, 0.79 },
	LC02 = { 17.6, 8.5, 4.52, 10.5, 1.32, 0.67, 0.79 },
	LC03 = { 17.5, 8, 4.98, 10.6, 1.31, 1.94, 0.79 },
	LC04 = { 16.7, 8.25, 4.66, 10, 1.26, 0.86, 0.79 },
	LC05 = { 17.6, 7.85, 5.42, 10.6, 1.22, -0.5, 1.16 },
	LC06 = { 18, 7.9, 5.58, 10.85, 1.28, -0.5, 1.16 },
	LC07 = { 18.3, 8.4, 6.35, 11.2, 1.56, -0.5, 1.78 },
	LC08 = { 21.4, 8.55, 6.52, 13.1, 1.61, -1.5, 1.78 },
} :: { [string]: { number } }

local PAINT = Color3.fromRGB(176, 18, 24) -- color de fábrica si el coche no trae otro
local GLASS = Color3.fromRGB(24, 30, 36)

function Workshop.prepare(source: Model)
	local profile = source:GetAttribute("Profile") or source.Name
	local spec = profiles[profile]
	if not spec then
		return nil
	end
	local body = Instance.new("Model")
	body.Name = source.Name
	local hubs = Instance.new("Folder")
	hubs.Name = "Wheels"
	hubs.Parent = body
	local nodes: { [string]: BasePart } = {}
	local tint = source:GetAttribute("Paint")
	local paint = if typeof(tint) == "Color3" then tint else PAINT
	for _, item in source:GetDescendants() do
		if item:IsA("MeshPart") then
			local part = item:Clone()
			for _, c in part:GetChildren() do
				if not c:IsA("SurfaceAppearance") then
					c:Destroy()
				end
			end
			part.Anchored = false
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Massless = true
			-- taller AC: letra final p = pintura (se tiñe), g = cristal; luego se quita del nombre
			local base, finish = part.Name:match("^(.-_%d+)([pg])$")
			-- l + color = luz del diseño LaCity (faros, pilotos, firmas LED)
			local lit, hex = part.Name:match("^(.-_%d+)l(%x%x%x%x%x%x)$")
			if lit then
				part.Name = lit
				part:SetAttribute("Finish", "l")
				local look = part:FindFirstChildWhichIsA("SurfaceAppearance")
				if look then
					look:Destroy()
				end
				part.Material = Enum.Material.Neon
				part.Color = Color3.fromHex(hex)
				part.CastShadow = false
			elseif base then
				part.Name = base
				part:SetAttribute("Finish", finish)
				if finish == "g" then
					local look = part:FindFirstChildWhichIsA("SurfaceAppearance")
					if look then
						look:Destroy()
					end
					part.Material = Enum.Material.Glass
					part.Color = GLASS
					part.Transparency = 0.55
					part.CastShadow = false
				else
					local look = part:FindFirstChildWhichIsA("SurfaceAppearance")
					if look then
						look.Color = paint
					end
					part.Color = paint
				end
			elseif part.Name == "Roof_1" then
				part.Transparency = 0.67
			end
			part.Parent = body
			nodes[part.Name] = part
		end
	end
	for _, key in { "FL_1", "FR_1", "RL_1", "RR_1", "Steering_1", "Interior_1", "Roof_1" } do
		if not nodes[key] then
			body:Destroy()
			warn("Falta " .. key .. " en " .. source.Name)
			return nil
		end
	end
	local f = (nodes.FL_1.Position + nodes.FR_1.Position) / 2
	local r = (nodes.RL_1.Position + nodes.RR_1.Position) / 2
	local right = nodes.FR_1.Position - nodes.FL_1.Position
	if right:Cross(f - r).Magnitude < 0.00001 then
		body:Destroy()
		return nil
	end
	local origin = CFrame.lookAt((f + r) / 2, f, right:Cross(f - r).Unit)
	body.WorldPivot = origin
	-- los coches del taller AC traen su batalla en studs (escala ajustada al avatar)
	local wheelbase = source:GetAttribute("Wheelbase")
	body:ScaleTo((if typeof(wheelbase) == "number" then wheelbase else spec[4]) / (f - r).Magnitude)
	for _, key in { "FL", "FR", "RL", "RR" } do
		local hub = nodes[key .. "_1"]
		hub.Name = key
		hub.Parent = hubs
		for name, part in nodes do
			if part ~= hub and name:sub(1, 3) == key .. "_" then
				part.Parent = hub
			end
		end
	end
	body:SetAttribute("Workshop", true)
	body:SetAttribute("FourSeats", profile >= "LC05")
	-- el ajuste de asiento del taller (SeatOffset/EyeOffset) se aplica también a los coches a escala real:
	-- antes se ignoraba cuando el coche traía Wheelbase y el maniquí aprobado no llegaba al juego
	local offset = source:GetAttribute("SeatOffset")
	if typeof(wheelbase) == "number" or typeof(offset) == "Vector3" then
		local fitted = Workshop.measured(
			body,
			nodes,
			if typeof(wheelbase) == "number" then wheelbase else spec[4],
			source
		)
		if typeof(offset) == "Vector3" then
			fitted.seat += offset
			body:SetAttribute("EyeOffset", source:GetAttribute("EyeOffset"))
		end
		return fitted
	end
	return {
		model = body,
		size = Vector3.new(spec[2], spec[3], spec[1]),
		bottom = spec[5],
		wheelRadius = spec[5],
		seat = CFrame.new(-spec[2] * 0.224, spec[7] - spec[5], spec[6]),
	}
end

-- Medidas reales del modelo (coches del taller AC): tamaño por su caja, radio por la rueda y
-- asiento del conductor detrás del volante, en vez de los valores fijos del perfil.
-- Proporciones de una persona sentada, en batallas (≈2,56 m en un deportivo):
-- Del volante al centro del asiento, en studs del AVATAR (R15 estándar de 5,5 studs ≈ 3,1 studs/m).
-- Los coches van a 4,8 studs/m, así que medirlo en batallas dejaba el volante a ~3 studs y los
-- brazos del R15 (≈2 studs) no llegaban: el personaje no parecía conducir.
local REACH = 2.05
local CUSHION = 0.1 -- altura del cojín sobre el suelo (≈0,25 m) si el taller no la midió
local SEAT_HALF = 0.2 -- medio grosor del VehicleSeat: su cara de arriba queda en el cojín medido
function Workshop.measured(body: Model, nodes: { [string]: BasePart }, wheelbase: number, source: Instance?)
	local origin = body.WorldPivot
	local radius = nodes.FL_1.Size.Y / 2
	local cf, size = body:GetBoundingBox()
	local box = origin:ToObjectSpace(cf)
	local wheel = origin:PointToObjectSpace(nodes.Steering_1.Position)
	body:SetAttribute("Measured", true)
	-- el taller mide en la malla el cojín del conductor y el suelo de la cabina: con una altura fija
	-- el R15 quedaba hundido en los coches altos (Urus) y los pies salían por debajo del coche
	local cushion = source and source:GetAttribute("SeatHeight")
	local floor = source and source:GetAttribute("FloorHeight")
	local seatY = if typeof(cushion) == "number"
		then -radius + cushion - SEAT_HALF
		else -radius + CUSHION * wheelbase
	return {
		model = body,
		size = Vector3.new(size.X, box.Position.Y + size.Y / 2 + radius, size.Z),
		bottom = radius,
		wheelRadius = radius,
		seat = CFrame.new(wheel.X, seatY, wheel.Z + REACH),
		floor = if typeof(floor) == "number" then -radius + floor else nil,
	}
end

local pieces = {
	Front = { "BumperFront", "LampFL", "LampFR" },
	Rear = { "BumperRear", "LampRL", "LampRR", "Wing" },
	Left = { "MirrorL", "SillL" },
	Right = { "MirrorR", "SillR" },
} :: { [string]: { string } }
function Workshop.shed(model: Model, chassis: BasePart, zone: string, amount: number)
	local body = model:FindFirstChild("Body")
	if not body or not body:GetAttribute("Workshop") then
		return
	end
	local chosen = pieces[zone]
	for i, key in chosen do
		if amount < (if i == 1 then 24 else 48) or model:GetAttribute("Lost" .. key) then
			continue
		end
		model:SetAttribute("Lost" .. key, true)
		local debris = Instance.new("Model")
		debris.Name = key
		local root: BasePart? = nil
		for _, w in chassis:GetChildren() do
			if
				w:IsA("WeldConstraint")
				and w.Part1
				and w.Part1.Parent == body
				and w.Part1.Name:match("^([^_]+)_") == key
			then
				local part = w.Part1
				w:Destroy()
				part.Parent = debris
				if root then
					local link = Instance.new("WeldConstraint")
					link.Part0 = root
					link.Part1 = part
					link.Parent = root
				else
					root = part
				end
			end
		end
		if root then
			root.Massless = false
			debris.Parent = workspace
			root:SetNetworkOwner(nil)
			root.AssemblyLinearVelocity = chassis.AssemblyLinearVelocity * 0.45 + Vector3.yAxis * 9
			root.AssemblyAngularVelocity = Vector3.new(3, 1, 2)
			game:GetService("Debris"):AddItem(debris, 2)
		else
			debris:Destroy()
		end
	end
end
return Workshop
