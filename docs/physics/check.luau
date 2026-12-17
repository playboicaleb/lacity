local core = require("../../src/shared/Physics/Core")
local materials = require("../../src/shared/Physics/Materials")
assert(core.meters(29) == 10)
for _, speed in { -30, 0, 30, 100, 240 } do
	assert(math.abs(core.kmh(core.studsPerSecond(speed)) - speed) < 1e-9)
end
assert(core.force(12, 3) == 36 and core.impulse(12, -4) == -48)
local count = 0
for name, p in materials.profiles do
	count += 1
	assert(table.isfrozen(p) and p.grip >= 0 and p.rolling >= 0)
	assert(materials.resolve(p.native, name == "WetAsphalt") == p)
end
assert(count == 13 and materials.resolve("Unknown") == nil)
assert(materials.resolve("Asphalt", true).grip < materials.resolve("Asphalt").grip)
print("OK: units, force, impulse, 13 surfaces")
assert(core.contactDelta(10, 10, 20) == 10)
assert(core.contactDelta(10, 40, 20) == 16)
assert(core.contactDelta(40, 10, 20) == 4)
assert(core.contactDelta(10, 10, -2) == 0)
print("OK: contact mass, closing, separation")

-- Contacto OpenChassis aislado, sin red ni simulación del mundo Roblox.
local tire = require("../../src/shared/Vendor/TireContact")
local c = tire.newContact()
c.radiusMeters = 0.4
c.vLongMs = 12
c.vLatMs = 2
c.lateralSlip = 0.8
c.optimalSlipRatio = 0.14
c.slipDenomMs = 12
c.stiffnessB = 9
c.shapeC = 1.55
c.curveE = 0.7
c.gripN = 2500
c.longSlipWeight = 1
c.latSlipWeight = 1
c.latCapN = 4000
c.stopCapN = 4000
for _, hz in { 30, 60, 120 } do
	for _, drive in { -500, 0, 500 } do
		c.driveTorqueNm = drive
		local omega = tire.solveWheel(c, 30, 1 / hz)
		local fx, fy = tire.force(c, omega)
		assert(fx * drive >= 0 and fy < 0)
		assert(fx * fx + fy * fy <= c.gripN ^ 2 + 0.001)
		assert(math.abs(tire.residual(c, 30, omega, 0, 1 / hz)) < 0.001)
	end
end
print("OK: OpenChassis TireContact, 9 cases")

local landing = require("../../src/shared/Physics/Landing")
assert(not landing.hard(6, 55, 0))
assert(not landing.hard(12, 92, 0))
assert(not landing.hard(28, 50, 0))
assert(not landing.hard(28, 100, 5))
assert(landing.hard(29, 100, 0.4))
print("OK: 5 landing cases")

local curb = require("../../src/shared/Physics/Curb")
for _, tall in { false, true } do
	assert(curb.clearance(tall) > curb.height)
end
assert(curb.lift(1, 0.65, 0.8) > 0 and curb.lift(1, 0.65, 0.8) < 0.8)
assert(curb.lift(1, 0.65, 0) == 0 and curb.lift(1, 0.65, 2) == 0)
print("OK: curb clearance, wheel arc, flat road and wall")
