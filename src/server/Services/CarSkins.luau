--!strict
-- Carrocerías de la tienda para los coches: se cargan con InsertService (el modelo tiene que
-- estar en el inventario de Calepi19), se limpian y se guardan como plantillas.
-- Limpieza: fuera scripts, interfaces, sonidos, asientos, uniones y físicas del A-Chassis;
-- fuera logos, matrículas y piezas con nombre de marca. Lo que queda es solo lo que se ve.
-- Orientación: se calcula con las cuatro ruedas (FL, FR, RL, RR), que todos los A-Chassis traen.

local AssetLoader = require(script.Parent.AssetLoader)

local Cars = require(game:GetService("ReplicatedStorage").Shared.Config.Cars)

export type Skin = {
	model: Model, -- plantilla limpia; WorldPivot = centro de las ruedas, mirando al frente
	size: Vector3, -- ancho, alto, largo de la carrocería
	wheelRadius: number,
	bottom: number, -- distancia del centro de las ruedas al suelo
	seat: CFrame, -- asiento del conductor original, respecto al centro de las ruedas
	floor: number?, -- suelo de la cabina medido por el taller, respecto al centro de las ruedas
}

local CarSkins = {}
local skins: { [string]: Skin } = {}

-- piezas o imágenes que suelen llevar marcas reales
local BRAND = { "logo", "badge", "emblem", "plate", "bugatti", "lambo" }
-- marcas en nombres de piezas que sí se ven (neumáticos, frenos): solo se renombran
local RENAME = { "goodyear", "pirelli", "michelin", "brembo", "bugatti", "lambo" }
local function has(name: string, words: { string }): boolean
	local n = name:lower()
	for _, word in words do
		if n:find(word, 1, true) then
			return true
		end
	end
	return false
end
local function branded(name: string): boolean
	return has(name, BRAND)
end

-- piezas que sí deben brillar (faros, pilotos, intermitentes)
local LIGHTS = {
	"light",
	"lamp",
	"led",
	"drl",
	"indicator",
	"signal",
	"brake",
	"reverse",
	"tail",
	"head",
	"luz",
	"faro",
}
local PAINT_MAX = 0.84 -- tope de brillo de la pintura: el blanco puro se "quemaba" al sol con Future

-- pintura y materiales más creíbles (referencia visual GTA 6): sin neón en la carrocería,
-- reflejo moderado y blancos un poco por debajo del máximo
local function paint(d: BasePart)
	if d.Material == Enum.Material.Neon and not has(d.Name, LIGHTS) then
		d.Material = Enum.Material.SmoothPlastic
	end
	if d.Reflectance > 0.15 then
		d.Reflectance = 0.15
	elseif d.Material == Enum.Material.SmoothPlastic and d.Reflectance < 0.05 then
		d.Reflectance = 0.05 -- un poco de barniz: la pintura reflejaba como plástico mate
	end
	if d.Material ~= Enum.Material.Neon then
		local c = d.Color
		local m = math.max(c.R, c.G, c.B)
		if m > PAINT_MAX then
			local k = PAINT_MAX / m
			d.Color = Color3.new(c.R * k, c.G * k, c.B * k)
		end
	end
end

CarSkins.removed = {} :: { string } -- lo que se quitó por marca (para revisarlo en el análisis)

-- clases que no son parte de lo que se ve
local JUNK = {
	"LuaSourceContainer",
	"LayerCollector",
	"GuiObject",
	"Sound",
	"SoundEffect",
	"JointInstance",
	"Constraint",
	"WeldConstraint",
	"NoCollisionConstraint",
	"BodyMover",
	"Humanoid",
	"Camera",
	"RemoteEvent",
	"RemoteFunction",
	"BindableEvent",
	"ValueBase",
	"Attachment",
	"ProximityPrompt",
	"ClickDetector",
	"InputContext",
	"InputAction",
	"InputBinding",
}

local function isJunk(d: Instance): boolean
	for _, c in JUNK do
		local ok, yes = pcall(d.IsA, d, c)
		if ok and yes then
			return true
		end
	end
	return false
end

local function wheel(car: Model, name: string): BasePart?
	local wheels = car:FindFirstChild("Wheels")
	local w = wheels and wheels:FindFirstChild(name)
	if w and w:IsA("BasePart") then
		return w
	end
	return nil
end

local function prepare(key: string, assetId: number): Skin?
	local ok, result = AssetLoader.load(assetId)
	if not ok then
		warn(("[CarSkins] No se pudo cargar %s (%d): %s"):format(key, assetId, tostring(result)))
		return nil
	end
	local car = (result :: Model):FindFirstChildWhichIsA("Model")
	if not car then
		warn("[CarSkins] El paquete no trae un Model: " .. key)
		return nil
	end
	local fl, fr, rl, rr = wheel(car, "FL"), wheel(car, "FR"), wheel(car, "RL"), wheel(car, "RR")
	if not (fl and fr and rl and rr) then
		warn("[CarSkins] Sin ruedas FL/FR/RL/RR, no se puede orientar: " .. key)
		return nil
	end
	-- marco del coche a partir de las ruedas
	local front = (fl.Position + fr.Position) / 2
	local rear = (rl.Position + rr.Position) / 2
	local center = (front + rear) / 2
	local forward = (front - rear).Unit
	local right = ((fr.Position - fl.Position) + (rr.Position - rl.Position)).Unit
	right = (right - forward * right:Dot(forward)).Unit
	local up = right:Cross(forward)
	local frame = CFrame.fromMatrix(center, right, up)
	local wheelRadius = math.max(fl.Size.Y, fl.Size.Z) / 2

	-- asiento del conductor original (antes de borrarlo)
	local seat = CFrame.new(-1.5, 0, 0)
	local drive = car:FindFirstChild("DriveSeat", true)
	if drive and drive:IsA("BasePart") then
		seat = CFrame.new(frame:PointToObjectSpace(drive.Position))
	end

	-- limpieza
	for _, d in car:GetDescendants() do
		if d.Parent == nil then
			continue
		end
		if isJunk(d) or d:IsA("VehicleSeat") or d:IsA("Seat") then
			d:Destroy()
		elseif (d:IsA("Decal") or d:IsA("Texture")) and branded(d:GetFullName()) then
			table.insert(CarSkins.removed, key .. " " .. d:GetFullName())
			d:Destroy()
		elseif d:IsA("BasePart") and branded(d.Name) and d.Size.Magnitude < 4 then
			table.insert(CarSkins.removed, ("%s %s %s"):format(key, d:GetFullName(), tostring(d.Size)))
			d:Destroy()
		elseif has(d.Name, RENAME) then
			d.Name = d.ClassName
		end
	end
	-- las piezas sueltas lejos del coche (cámaras, ayudas) se van; las demás quedan sin física
	for _, d in car:GetDescendants() do
		if d:IsA("BasePart") then
			-- (las piezas invisibles se quedan: las ruedas del A-Chassis son invisibles y llevan
			-- dentro las llantas y neumáticos)
			local hidden = d.Transparency >= 1 and not d:FindFirstChildWhichIsA("BasePart", true)
			if frame:PointToObjectSpace(d.Position).Magnitude > 22 or hidden then
				d:Destroy()
				continue
			end
			paint(d)
			d.Anchored = false
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.Massless = true
		end
	end
	-- carpetas vacías fuera
	for _, d in car:GetDescendants() do
		if (d:IsA("Folder") or d:IsA("Model")) and d.Parent and #d:GetDescendants() == 0 then
			d:Destroy()
		end
	end
	car.PrimaryPart = nil
	car.WorldPivot = frame
	local box, size = car:GetBoundingBox() -- orientado como el marco de las ruedas
	local offset = frame:PointToObjectSpace(box.Position)
	local spec = Cars.MODELS[key]
	car.Name = if spec then (spec.brand or "") .. " " .. spec.name else key
	car.WorldPivot = frame
	car.Parent = nil
	return {
		model = car,
		size = Vector3.new(
			size.X - math.abs(offset.X) * 2,
			offset.Y + size.Y / 2 + wheelRadius,
			size.Z - math.abs(offset.Z) * 2
		),
		wheelRadius = wheelRadius,
		bottom = wheelRadius,
		seat = seat,
	}
end

function CarSkins.load()
	local workshop = require(script.Parent.WorkshopBody)
	local folder = game:GetService("ServerStorage"):FindFirstChild("Workshop")
	-- coches del taller AC subidos como Model: se cargan y se dejan en ServerStorage/Workshop
	for key, id in Cars.WORKSHOP_ASSETS do
		local ok, asset = AssetLoader.load(id)
		if ok and asset then
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = "Workshop"
				folder.Parent = game:GetService("ServerStorage")
			end
			local old = folder:FindFirstChild(key)
			if old then
				old:Destroy()
			end
			asset.Name = key
			local spec = Cars.MODELS[key] :: any
			if spec and spec.wheelbase then
				asset:SetAttribute("Wheelbase", spec.wheelbase)
			end
			if spec and spec.cabin then
				local c = spec.cabin
				asset:SetAttribute("SeatOffset", Vector3.new(c[1], c[2], c[3]))
				asset:SetAttribute("EyeOffset", c[4])
			end
			-- cojín y suelo de la cabina medidos por el taller en la malla (studs sobre el suelo)
			if spec and spec.seat then
				asset:SetAttribute("SeatHeight", spec.seat[1])
				asset:SetAttribute("FloorHeight", spec.seat[2])
			end
			if spec and spec.paint then
				asset:SetAttribute("Paint", spec.paint)
			end
			asset:SetAttribute("Profile", spec and spec.profile or key)
			asset.Parent = folder
		else
			warn("Taller AC: no se pudo cargar", key, id, asset)
		end
	end
	if folder then
		for _, source in folder:GetChildren() do
			local key = source.Name
			if source:IsA("Model") and Cars.MODELS[key] and not table.find(Cars.MENU, key) then
				local ok, skin = pcall(workshop.prepare, source)
				if ok and skin then
					skins[key] = skin
					table.insert(Cars.MENU, key)
					game:GetService("ReplicatedStorage"):SetAttribute(key, true)
				else
					warn("Error de taller", key, skin)
				end
			end
		end
	end
	for key, spec in Cars.MODELS do
		if spec.asset then
			task.spawn(function()
				local skin = prepare(key, spec.asset :: number)
				if skin then
					skins[key] = skin
					print(("[CarSkins] %s listo (%d piezas)"):format(key, #skin.model:GetDescendants()))
				end
			end)
		end
	end
end

function CarSkins.get(key: string): Skin?
	return skins[key]
end

-- espera a que la carrocería esté cargada (máx. unos segundos)
function CarSkins.wait(key: string, timeout: number?): Skin?
	local t = 0
	while not skins[key] and t < (timeout or 10) do
		t += task.wait(0.2)
	end
	return skins[key]
end

return CarSkins
