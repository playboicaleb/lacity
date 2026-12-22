-- luau tools/eyes/test_profiles.luau
local mesh = require("../../src/server/Services/RoadMesh")
local profiles = require("../../src/server/Services/StreetProfiles")
local net = { x = {}, z = {}, nbr = {}, plateR = {}, h = {} }
for i, pt in
	{
		{ -2000, -2050 },
		{ -1600, -2050 },
		{ -2000, -1700 },
		{ -2000, -2350 },
		{ -1600, -1700 },
		{ -1600, -2350 },
	}
do
	net.x[i], net.z[i] = pt[1], pt[2]
	net.h[i] = 70 + i
	net.plateR[i] = 0
	net.nbr[i] = {}
end
for _, e in { { 1, 2 }, { 1, 3 }, { 1, 4 }, { 2, 5 }, { 2, 6 } } do
	local a, b = e[1], e[2]
	table.insert(net.nbr[a], { b, 300, 0, 56, 1 })
	table.insert(net.nbr[b], { a, 300, 0, 56, 1 })
end
local function build(p)
	return mesh.build(
		{ net = net },
		{ roads = { { k = "primary" } } },
		8,
		{},
		{ x = -1800, z = -2050, width = 112, walk = 16 },
		p
	)
end
local function check(m, hw, walk)
	local n = 0
	for _, s in m.segs do
		if s.boulevard then
			assert(s.hwA == hw and s.hwB == hw and s.walkWidth == walk)
			n += 1
		end
	end
	assert(n > 0)
	for _, q in m.quads do
		for _, pt in q.p do
			for _, v in pt do
				assert(math.abs(v) < 1e5)
			end
		end
	end
end
check(build(nil), 56, 16)
local alt = build(profiles)
check(alt, 50, 22)
check(build(nil), 56, 16)
assert(#alt.tris > #build(nil).tris)
print("T1: sección, curvas y reversibilidad OK")

-- La siguiente boca del acceso oeste cae fuera de la imagen del inspector.
-- Excluirla vuelve a superponer calzadas de 78 y 40 sobre la misma acera.
assert(profiles.inside(-2504.34, -2127.89))
assert(not profiles.inside(-3000, -1900))
for _, profile in
	{ profiles.avenida, profiles.secundaria, profiles.residencial, profiles.playa, profiles.cuesta }
do
	assert(profile.lane >= 11 and profile.lane <= 13)
	assert(profile.radius >= 12 and profile.radius <= 22)
end
assert(profiles.select("trunk", 60, 0, false) == profiles.playa)
assert(profiles.select("residential", 65, 0.08, false) == profiles.cuesta)
assert(profiles.select("residential", 65, 0, false) == profiles.residencial)

-- Cruce con salidas casi paralelas. Una acaba a 13 studs de la boca y la otra sigue en cuesta.
local fork = {
	x = { -2200, -2255, -2365, -2040 },
	z = { -2000, -2000, -2005, -2000 },
	h = { 60, 58, 74, 62 },
	plateR = { 0, 0, 0, 0 },
	nbr = { {}, {}, {}, {} },
}
for i = 2, 4 do
	table.insert(fork.nbr[1], { i, 160, 0, 78, i - 1 })
	table.insert(fork.nbr[i], { 1, 160, 0, 78, i - 1 })
end
local roads = { { k = "trunk" }, { k = "trunk" }, { k = "trunk" } }
local m = mesh.build({ net = fork }, { roads = roads }, 8, {}, nil, profiles)
local slopes = {}
for _, seg in m.segs do
	if seg.s0 == 0 then
		slopes[seg.road] = (seg.b[2] - seg.a[2]) / seg.s1
	end
end
assert(math.abs(slopes[1] - slopes[2]) < 0.001, "desnivel en la boca compartida")
