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
	if engine == 4 then
		continue
	end -- Infinite Ocean necesita servicios de Studio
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

local swim = require("../../src/shared/Physics/Swimmer")
assert(swim.contact(-1, true, false, false))
assert(swim.contact(2, false, false, true))
assert(not swim.contact(2, false, true, true))
assert(not swim.contact(4, false, false, true))
for _, fps in { 15, 30, 60, 120 } do
	local dt = 1 / fps
	assert(swim.vertical(0, 50, 2, dt, 0) <= 7)
	assert(swim.vertical(0, 0, 2, dt, 0) > 0)
	assert(swim.vertical(0, 0, 2, dt, -1) < 0)
	assert(swim.vertical(-8, 0, 0, dt, 1) > 0)
end
print("OK: contacto, salto, cresta, inmersion y ascenso")

local spray = require("../../src/shared/Physics/Splash")
assert(spray.crossed(2, -5) and spray.crossed(0.2, 0))
assert(not spray.crossed(-1, -2) and not spray.crossed(-2, 1))
assert(spray.intensity(20, -14, 8) > spray.intensity(5, -14, 8))
assert(spray.intensity(20, -30, 8) > spray.intensity(20, -14, 8))
assert(spray.intensity(5, 0, 70) > spray.intensity(5, 0, 10))
assert(spray.intensity(0, 0, 0) == 0 and spray.intensity(1e5, 500, 500) == 5)
for q, limit in { 24, 40, 64, 88 } do
	assert(spray.limit(q) == limit)
end
assert(water.preset(2).Engine == 2)
print("OK: impacto, masa, velocidad, limites y Gerstner en playa")

local beach = require("../../src/shared/Physics/Breakers")
local gerstner = water.preset(2)
local low, high = math.huge, -math.huge
for i = 1, 360 do
	local t = 1780000000 + i / 30
	local z = beach.front(0, t, gerstner.Height)
	low, high = math.min(low, z), math.max(high, z)
	assert(water.height(gerstner, 0, z + 0.2, t) == 0)
	assert(water.height(gerstner, 0, z - 0.2, t) > beach.sand(z - 0.2))
	assert(water.height(gerstner, 0, 70, t) > 0)
end
assert(high - low > 5)
assert(beach.crown(0, 2) == 0 and beach.crown(1.5, 5) == 0)
assert(beach.crown(0.3, 4) > beach.crown(0.3, 1))
print("OK: avance y retroceso, orilla, columna de impacto", low, high)

local foam = require("../../src/shared/Physics/SeaFoam")
local pixels = foam.bake()
assert(buffer.len(pixels) == foam.size * foam.size * 4)
for i = 0, 64 do
	local f = i / 64
	assert(math.abs(foam.density(f, 0) - foam.density(f, 1)) < 1e-6)
	assert(math.abs(foam.density(0, f) - foam.density(1, f)) < 1e-6)
end
local gap, difference, step = math.huge, 0, 0
local samples = 0
for x = -600, 600, 12 do
	for i = 0, 119 do
		local t = 1780000000 + i / 30
		local edge = beach.front(x, t, 3)
		local nextEdge = beach.front(x, t + 1 / 30, 3)
		step = math.max(step, math.abs(nextEdge - edge))
		difference += math.abs(edge - beach.front(x, t + 2 * math.pi / 1.26, 3))
		gap = math.min(gap, water.height(gerstner, x, i - 80, t))
		samples += 1
	end
end
assert(gap >= 0.2 and step < 1 and difference / samples > 0.5)
print(
	"OK: muestras, separación mínima, variación media por ciclo anterior, paso máximo",
	samples,
	gap,
	difference / samples,
	step
)

-- Mismo punto del mundo justo antes y después de recentrar en ambos sentidos.
local axis = require("../../src/shared/Physics/WaterGrid")
for _, n in { 12, 18, 24, 32 } do
	for k = -n + 1, n do
		local a, fadeA, detailA = axis(k, n, 1.5)
		local b, fadeB, detailB = axis(k - 1, n, -1.5)
		assert(math.abs(a - (3 + b)) < 1e-9 and fadeA == fadeB and detailA == detailB)
	end
	for step = -15, 15 do
		local previousX = -math.huge
		for k = -n, n do
			local x, fade, detail = axis(k, n, step / 10)
			assert(x > previousX and fade >= 0 and fade <= 1)
			if math.abs(k) == n then
				assert(fade == 0)
			elseif math.abs(k) <= n * 0.5 then
				assert(x == k * 3 and detail == 1 and fade == 1)
			end
			previousX = x
		end
	end
end
print("WaterGrid OK")
