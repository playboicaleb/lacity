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
