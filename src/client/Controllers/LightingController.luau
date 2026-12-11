--!strict
-- Luces dinámicas según la hora: mezcla los momentos del día de Config/Lighting.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.Lighting)

local LightingController = {}

local CLASS = {
	Bloom = "BloomEffect",
	ColorCorrection = "ColorCorrectionEffect",
	SunRays = "SunRaysEffect",
	Atmosphere = "Atmosphere",
}

local function lerp(a: any, b: any, t: number): any
	if typeof(a) == "number" then
		return a + (b - a) * t
	elseif typeof(a) == "Color3" then
		return (a :: Color3):Lerp(b, t)
	end
	return if t < 0.5 then a else b
end

local function target(group: string): Instance?
	if group == "Lighting" then
		return Lighting
	elseif group == "Clouds" then
		return workspace.Terrain:FindFirstChildOfClass("Clouds")
	end
	local class = CLASS[group]
	local inst = Lighting:FindFirstChildOfClass(class)
	if not inst then
		inst = Instance.new(class)
		inst.Parent = Lighting
	end
	return inst
end

function LightingController.apply(clock: number)
	local keys = Config.Keyframes
	local n = #keys
	-- buscar entre qué dos momentos estamos (dando la vuelta a medianoche)
	local a, b = keys[n], keys[1]
	for i = 1, n do
		if clock < keys[i].hour then
			a, b = keys[(i - 2) % n + 1], keys[i]
			break
		end
		a, b = keys[i], keys[i % n + 1]
	end
	local span = (b.hour - a.hour) % 24
	local t = if span > 0 then ((clock - a.hour) % 24) / span else 0
	t = t * t * (3 - 2 * t) -- suavizado
	for group, props in a.preset do
		local inst = target(group)
		if inst then
			for prop, va in props do
				local vb = (b.preset :: any)[group][prop]
				pcall(function()
					(inst :: any)[prop] = lerp(va, vb, t)
				end)
			end
		end
	end
end

function LightingController.start()
	-- quitar desenfoques de pantalla que pueda traer algún modelo
	for _, d in Lighting:GetChildren() do
		if d:IsA("BlurEffect") or d:IsA("DepthOfFieldEffect") then
			d:Destroy()
		end
	end
	local acc = 1
	RunService.RenderStepped:Connect(function(dt)
		acc += dt
		if acc >= 0.25 then
			acc = 0
			LightingController.apply(Lighting.ClockTime)
		end
	end)
end

return LightingController
