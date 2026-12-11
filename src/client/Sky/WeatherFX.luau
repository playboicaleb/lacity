--!strict
-- Efectos locales del clima: lluvia alrededor de la cámara y relámpagos.
-- La lluvia necesita una textura de gotas (SkyConfig.Assets.RainTexture); sin ella no se dibuja.

local Workspace = game:GetService("Workspace")

local WeatherFX = {}

local rainPart: Part? = nil
local emitter: ParticleEmitter? = nil
local flash = 0 -- 0-1, se apaga solo
local nextStrike = 0

local function ensureRain(texture: string)
	if rainPart or texture == "" then
		return
	end
	local p = Instance.new("Part")
	p.Name = "RainVolume"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = Vector3.new(160, 1, 160)
	local e = Instance.new("ParticleEmitter")
	e.Texture = texture
	e.EmissionDirection = Enum.NormalId.Bottom
	e.Speed = NumberRange.new(90, 110)
	e.Lifetime = NumberRange.new(0.7, 0.9)
	e.Size = NumberSequence.new(0.6)
	e.Transparency = NumberSequence.new(0.45)
	e.LightInfluence = 1
	e.LightEmission = 0.05
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Rate = 0
	e.Parent = p
	p.Parent = Workspace.CurrentCamera
	rainPart, emitter = p, e
end

function WeatherFX.flashing(): boolean
	return flash > 0.001
end

-- devuelve la intensidad del relámpago (0-1) para sumarla a la exposición
function WeatherFX.update(out: any, quality: any, dt: number, rainTexture: string): number
	local rain = out.Rain :: number
	if rain > 0.01 then
		ensureRain(rainTexture)
	end
	if rainPart and emitter then
		local cam = Workspace.CurrentCamera
		local pos = cam.CFrame.Position + cam.CFrame.LookVector * 30 + Vector3.new(0, 55, 0)
		rainPart.CFrame = CFrame.new(pos)
		emitter.Rate = quality.rainRate * rain
		-- el viento inclina la lluvia
		emitter.Acceleration = (out.Wind :: Vector3) * 2
	end
	-- relámpagos: destellos breves y al azar, más seguidos cuanto más fuerte la tormenta
	local l = out.Lightning :: number
	flash = math.max(0, flash - dt * 4)
	if l > 0.3 then
		local now = os.clock()
		if now >= nextStrike then
			if nextStrike > 0 then
				flash = 0.6 + math.random() * 0.4
			end
			nextStrike = now + (6 + math.random() * 18) / l
		end
	else
		nextStrike = 0
	end
	return flash
end

return WeatherFX
