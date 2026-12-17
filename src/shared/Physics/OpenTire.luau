-- Adaptador para TireContact de OpenChassis. Longitud en metros y masa en unidades
-- de Roblox en todo el cálculo. Volver a studs únicamente para aplicar la fuerza.
local Tire = require(script.Parent.Parent.Vendor.TireContact)
local Core = require(script.Parent.Core)
local function new(radius)
	local c = Tire.newContact()
	c.radiusMeters = Core.meters(radius)
	c.optimalSlipRatio = 0.14
	c.stiffnessB = 9
	c.shapeC = 1.55
	c.curveE = 0.7
	c.longSlipWeight = 1
	c.latSlipWeight = 1
	local omega = 0
	return function(dt, mass, velocity, lateral, drive, grip, rolling, recontact)
		if recontact then
			omega = math.clamp(Core.meters(velocity) / c.radiusMeters, -Tire.MAX_OMEGA, Tire.MAX_OMEGA)
		end
		c.vLongMs = Core.meters(velocity)
		c.vLatMs = Core.meters(lateral)
		c.slipDenomMs = math.max(math.abs(c.vLongMs), 4)
		c.lateralSlip = math.atan(c.vLatMs / c.slipDenomMs) / 0.19
		c.gripN = Core.meters(grip)
		c.rollN = -c.vLongMs * mass * 0.024 * rolling
		c.latCapN = math.abs(c.vLatMs) * mass * 0.48 / dt
		c.stopCapN = math.abs(c.vLongMs) * mass / dt
		c.inertiaKgm2 = 0.08 * mass * c.radiusMeters ^ 2
		c.spinDampingNms = 0.1 * c.inertiaKgm2
		local torque = Core.meters(drive) * c.radiusMeters
		local braking = drive * velocity < 0 and math.abs(velocity) > 1
		c.driveTorqueNm = if braking then 0 else torque
		c.brakeTorqueNm = if braking then math.abs(torque) else 0
		omega = Tire.solveWheel(c, omega, dt)
		local fx, fy = Tire.force(c, omega)
		return fx * Core.studsPerMeter, fy * Core.studsPerMeter
	end
end
return { new = new }
