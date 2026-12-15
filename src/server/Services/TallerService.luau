--!strict
-- Taller del juego (solo desarrolladores, atributo SkyDev): sobre tu propio coche montas
-- alerones de la tienda (Config/Addons), los mueves, escalas y giras, quitas o pones grupos de
-- piezas (Hood, BumperFront, Wing...) y cambias la pintura. El montaje vive en atributos del
-- coche; el panel lo copia como texto para pasarlo a la configuración del juego.
local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Net = require(ReplicatedStorage.Shared.Net)
local Addons = require(ReplicatedStorage.Shared.Config.Addons)

local TallerService = {}

local JUNK =
	{ "Script", "LocalScript", "ModuleScript", "Sound", "Decal", "Texture", "SurfaceGui", "BillboardGui" }
local templates: { [string]: Model } = {}
local status: Folder

local function clean(root: Instance)
	for _, d in root:GetDescendants() do
		for _, c in JUNK do
			if d:IsA(c) then
				d:Destroy()
				break
			end
		end
	end
	for _, d in root:GetDescendants() do
		if d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("Constraint") then
			d:Destroy()
		end
	end
end

-- deja el alerón con su ancho a lo largo de X, el pivote en el centro de la base
local function prepare(asset: Instance): Model?
	local model = Instance.new("Model")
	for _, d in asset:GetDescendants() do
		if d:IsA("BasePart") then
			local part = d:Clone()
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.Massless = true
			part.CFrame = d.CFrame
			part.Parent = model
		end
	end
	if #model:GetChildren() == 0 then
		model:Destroy()
		return nil
	end
	clean(model)
	local cf, size = model:GetBoundingBox()
	local turn = if size.Z > size.X then CFrame.Angles(0, math.pi / 2, 0) else CFrame.identity
	model.WorldPivot = CFrame.new(cf.Position - Vector3.new(0, size.Y / 2, 0)) * turn
	model:SetAttribute("Width", math.max(size.X, size.Z))
	return model
end

local function loadAddons()
	local folder = Instance.new("Folder")
	folder.Name = "TallerAddons"
	folder.Parent = ServerStorage
	for _, a in Addons do
		task.spawn(function()
			-- si Caleb aún no lo consiguió en la tienda, se reintenta cada 2 minutos
			local ok, asset = pcall(InsertService.LoadAsset, InsertService, a.id)
			if not ok then
				status:SetAttribute(a.key, false)
				warn("[Taller] alerón", a.key, a.id, "no disponible todavía:", asset)
			end
			for _ = 1, 30 do
				if ok then
					break
				end
				task.wait(120)
				ok, asset = pcall(InsertService.LoadAsset, InsertService, a.id)
			end
			local model = ok and prepare(asset) or nil
			if ok then
				(asset :: Instance):Destroy()
			end
			if model then
				model.Name = a.key
				model.Parent = folder
				templates[a.key] = model
			else
				warn("[Taller] no se pudo cargar el alerón", a.key, a.id, if ok then "sin piezas" else "")
			end
			status:SetAttribute(a.key, model ~= nil)
		end)
	end
end

local function carOf(player: Player): Model?
	local char = player.Character
	local h = char and char:FindFirstChildOfClass("Humanoid")
	local seat = h and h.SeatPart
	local node: Instance? = seat
	while node and not node:GetAttribute("ArcadeCar") do
		node = node.Parent
	end
	if node and node:IsA("Model") and node:GetAttribute("OwnerUserId") == player.UserId then
		return node
	end
	for _, m in workspace:GetChildren() do
		if
			m:IsA("Model")
			and m:GetAttribute("ArcadeCar")
			and m:GetAttribute("OwnerUserId") == player.UserId
		then
			return m
		end
	end
	return nil
end

local function bodyParts(car: Model): { BasePart }
	local body = car:FindFirstChild("Body")
	local out = {}
	if body then
		for _, d in body:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(out, d)
			end
		end
	end
	return out
end

local function mount(car: Model)
	local old = car:FindFirstChild("Addon")
	if old then
		old:Destroy()
	end
	local key = car:GetAttribute("AddonKey")
	local template = typeof(key) == "string" and templates[key] or nil
	local body = car:FindFirstChild("Body")
	local chassis = car.PrimaryPart
	if not (template and body and body:IsA("Model") and chassis) then
		return
	end
	local cf, size = body:GetBoundingBox()
	local offset = car:GetAttribute("AddonOffset")
	local scale = car:GetAttribute("AddonScale")
	local turn = car:GetAttribute("AddonTurn")
	local addon = template:Clone()
	addon.Name = "Addon"
	local width = (template:GetAttribute("Width") :: number?) or 1
	addon:ScaleTo(
		math.clamp(size.X * 0.82 / width * (if typeof(scale) == "number" then scale else 1), 0.05, 50)
	)
	-- de partida: sobre la tapa trasera (en los superdeportivos, ≈60 % de la altura)
	local base = Vector3.new(0, -size.Y / 2 + size.Y * 0.62, size.Z / 2 * 0.84)
	addon:PivotTo(
		cf
			* CFrame.new(base + (if typeof(offset) == "Vector3" then offset else Vector3.zero))
			* CFrame.Angles(0, if typeof(turn) == "number" then math.rad(turn) else 0, 0)
	)
	for _, p in addon:GetChildren() do
		if p:IsA("BasePart") then
			p.Anchored = false
			local w = Instance.new("WeldConstraint")
			w.Part0 = chassis
			w.Part1 = p
			w.Parent = p
		end
	end
	addon.Parent = car
end

local function hide(car: Model)
	local hidden = {}
	for g in string.gmatch(tostring(car:GetAttribute("Hidden") or ""), "[^,]+") do
		hidden[g] = true
	end
	for _, p in bodyParts(car) do
		local group = p.Name:match("^([^_]+)_")
		if p:GetAttribute("BaseT") == nil then
			p:SetAttribute("BaseT", p.Transparency)
		end
		p.Transparency = if group and hidden[group] then 1 else p:GetAttribute("BaseT") :: number
	end
end

local function paint(car: Model, color: Color3)
	car:SetAttribute("Paint", color)
	for _, p in bodyParts(car) do
		if p:GetAttribute("Finish") == "p" then
			p.Color = color
			local look = p:FindFirstChildWhichIsA("SurfaceAppearance")
			if look then
				look.Color = color
			end
		end
	end
end

local function onTaller(player: Player, action: unknown, value: unknown)
	if not player:GetAttribute("SkyDev") or typeof(action) ~= "string" then
		return
	end
	local car = carOf(player)
	if not car then
		return
	end
	if action == "addon" then
		if value == nil or value == "" then
			car:SetAttribute("AddonKey", nil)
		elseif typeof(value) == "string" and templates[value] then
			if car:GetAttribute("AddonKey") ~= value then
				car:SetAttribute("AddonOffset", Vector3.zero)
				car:SetAttribute("AddonScale", 1)
				car:SetAttribute("AddonTurn", 0)
			end
			car:SetAttribute("AddonKey", value)
		end
		mount(car)
	elseif action == "move" and typeof(value) == "Vector3" and value.Magnitude <= 2 then
		local o = car:GetAttribute("AddonOffset")
		local moved = (if typeof(o) == "Vector3" then o else Vector3.zero) + value
		if moved.Magnitude <= 15 then
			car:SetAttribute("AddonOffset", moved)
			mount(car)
		end
	elseif action == "scale" and typeof(value) == "number" and value > 0.5 and value < 2 then
		local s = car:GetAttribute("AddonScale")
		car:SetAttribute("AddonScale", math.clamp((if typeof(s) == "number" then s else 1) * value, 0.2, 4))
		mount(car)
	elseif action == "turn" then
		local t = car:GetAttribute("AddonTurn")
		car:SetAttribute("AddonTurn", ((if typeof(t) == "number" then t else 0) + 180) % 360)
		mount(car)
	elseif action == "group" and typeof(value) == "string" and #value <= 24 then
		local list = {}
		local found = false
		for g in string.gmatch(tostring(car:GetAttribute("Hidden") or ""), "[^,]+") do
			if g == value then
				found = true
			else
				table.insert(list, g)
			end
		end
		if not found then
			table.insert(list, value)
		end
		car:SetAttribute("Hidden", table.concat(list, ","))
		hide(car)
	elseif action == "paint" and typeof(value) == "Color3" then
		paint(car, value)
	end
end

function TallerService.start()
	status = Instance.new("Folder")
	status.Name = "TallerAddons"
	status.Parent = ReplicatedStorage
	Net.get("Taller").OnServerEvent:Connect(onTaller)
	loadAddons()
end

-- para la prueba en servidor (tools/cloud): monta sin jugador
TallerService.mount = mount
TallerService.templates = templates
return TallerService
