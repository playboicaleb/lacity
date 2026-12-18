local water = require("../../src/shared/Physics/WaterLab")
for i in water.presets do
	local s = water.preset(i)
	for key, max in water.limits do
		assert(s[key] >= 1 and s[key] <= max)
	end
end
local s = water.preset(3)
local previous = 0
for engine, name in water.engines do
	s.Engine = engine
	local start = os.clock()
	local sum = 0
	for i = 1, 50000 do
		local h = water.height(s, i % 128, -i % 110, 1780000000 + i / 60)
		assert(h >= 0 and h < 10)
		sum += h
	end
	assert(water.height(s, 0, 250, 123) == 0)
	assert(if engine == 1 then sum == 0 else sum > 0 and sum ~= previous)
	previous = sum
	print(name, math.round((os.clock() - start) * 1000), "ms / 50000", sum)
end
