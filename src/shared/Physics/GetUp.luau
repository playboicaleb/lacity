--!strict
-- Levantarse del ragdoll como una persona: boca abajo (apoyar las manos, rodillas,
-- una pierna delante) o boca arriba (sentarse, recoger las piernas, ponerse en
-- cuclillas). Ángulos en grados sobre las Motor6D del R15 estándar (AGENTS.md, regla 11);
-- y = bajada del cuerpo respecto a la HumanoidRootPart, que ya está de pie.
-- Poses comprobadas con un dibujo de perfil (suelo a 3 studs bajo la raíz).
local DURATION = 1.9
local KEYS = {
	down = {
		{
			t = 0.0,
			y = -1.97,
			Root = { -90, 0, 0 },
			LeftShoulder = { 10, 0, -8 },
			RightShoulder = { 10, 0, 8 },
			LeftElbow = { 15, 0, 0 },
			RightElbow = { 15, 0, 0 },
		},
		{
			t = 0.45,
			y = -0.83,
			Root = { -55, 0, 0 },
			LeftShoulder = { 55, 0, 0 },
			RightShoulder = { 55, 0, 0 },
			LeftElbow = { 10, 0, 0 },
			RightElbow = { 10, 0, 0 },
			LeftHip = { 30, 0, 0 },
			RightHip = { 30, 0, 0 },
			LeftKnee = { -60, 0, 0 },
			RightKnee = { -60, 0, 0 },
		},
		{
			flat = true,
			t = 0.85,
			y = -0.78,
			Root = { -35, 0, 0 },
			Waist = { 10, 0, 0 },
			LeftShoulder = { 35, 0, 0 },
			RightShoulder = { 35, 0, 0 },
			LeftHip = { 100, 0, 0 },
			RightHip = { 100, 0, 0 },
			LeftKnee = { -110, 0, 0 },
			RightKnee = { -110, 0, 0 },
		},
		{
			flat = true,
			t = 1.2,
			y = -0.94,
			Root = { -5, 0, 0 },
			Waist = { -10, 0, 0 },
			LeftShoulder = { 10, 0, 0 },
			RightShoulder = { 25, 0, 0 },
			RightElbow = { 30, 0, 0 },
			LeftHip = { 0, 0, 0 },
			LeftKnee = { -90, 0, 0 },
			RightHip = { 95, 0, 0 },
			RightKnee = { -95, 0, 0 },
		},
		{
			flat = true,
			t = 1.55,
			y = -0.07,
			Root = { -8, 0, 0 },
			Waist = { -12, 0, 0 },
			LeftShoulder = { 5, 0, 0 },
			RightShoulder = { 15, 0, 0 },
			LeftHip = { 25, 0, 0 },
			LeftKnee = { -50, 0, 0 },
			RightHip = { 45, 0, 0 },
			RightKnee = { -50, 0, 0 },
		},
		{ t = 1.9, y = 0.00 },
	},
	up = {
		{ t = 0.0, y = -2.03, Root = { 90, 0, 0 } },
		{
			t = 0.4,
			y = -2.15,
			Root = { 30, 0, 0 },
			Waist = { -10, 0, 0 },
			LeftHip = { 65, 0, 0 },
			RightHip = { 65, 0, 0 },
			LeftShoulder = { -35, 0, -15 },
			RightShoulder = { -35, 0, 15 },
		},
		{
			flat = true,
			t = 0.8,
			y = -1.66,
			Root = { -5, 0, 0 },
			Waist = { -25, 0, 0 },
			LeftHip = { 115, 0, 0 },
			RightHip = { 115, 0, 0 },
			LeftKnee = { -120, 0, 0 },
			RightKnee = { -120, 0, 0 },
			LeftShoulder = { 45, 0, 0 },
			RightShoulder = { 45, 0, 0 },
			LeftElbow = { 20, 0, 0 },
			RightElbow = { 20, 0, 0 },
		},
		{
			flat = true,
			t = 1.2,
			y = -1.09,
			Root = { -25, 0, 0 },
			Waist = { -15, 0, 0 },
			LeftHip = { 110, 0, 0 },
			RightHip = { 110, 0, 0 },
			LeftKnee = { -110, 0, 0 },
			RightKnee = { -110, 0, 0 },
			LeftShoulder = { 55, 0, 0 },
			RightShoulder = { 55, 0, 0 },
		},
		{
			flat = true,
			t = 1.55,
			y = -0.18,
			Root = { -10, 0, 0 },
			Waist = { -8, 0, 0 },
			LeftHip = { 40, 0, 0 },
			RightHip = { 40, 0, 0 },
			LeftKnee = { -45, 0, 0 },
			RightKnee = { -45, 0, 0 },
			LeftShoulder = { 15, 0, 0 },
			RightShoulder = { 15, 0, 0 },
		},
		{ t = 1.9, y = 0.00 },
	},
}
local JOINTS = {
	"Root",
	"Waist",
	"Neck",
	"LeftShoulder",
	"RightShoulder",
	"LeftElbow",
	"RightElbow",
	"LeftHip",
	"RightHip",
	"LeftKnee",
	"RightKnee",
	"LeftAnkle",
	"RightAnkle",
}
local ZERO = { 0, 0, 0 }

-- Con el pie apoyado, el tobillo compensa el giro de la pierna para que la planta quede plana.
local function angles(key: any, joint: string): { number }
	local value = key[joint]
	if value then
		return value
	end
	if key.flat and (joint == "LeftAnkle" or joint == "RightAnkle") then
		local side = if joint == "LeftAnkle" then "Left" else "Right"
		local sum = (key.Root or ZERO)[1] + (key[side .. "Hip"] or ZERO)[1] + (key[side .. "Knee"] or ZERO)[1]
		return { math.clamp(-sum, -45, 45), 0, 0 }
	end
	return ZERO
end

local function smooth(x: number): number
	return x * x * (3 - 2 * x)
end

-- Devuelve la Transform de cada articulación en el instante t, o nil al terminar.
local function pose(face: string, t: number): { [string]: CFrame }?
	local list = KEYS[face] or KEYS.down
	if t >= DURATION then
		return nil
	end
	local a, b = list[1], list[#list]
	for i = 1, #list - 1 do
		if t < list[i + 1].t then
			a, b = list[i], list[i + 1]
			break
		end
	end
	local k = smooth(math.clamp((t - a.t) / math.max(b.t - a.t, 1e-3), 0, 1))
	local result = {}
	for _, joint in JOINTS do
		local p, q = angles(a, joint), angles(b, joint)
		local rx = math.rad(p[1] + (q[1] - p[1]) * k)
		local ry = math.rad(p[2] + (q[2] - p[2]) * k)
		local rz = math.rad(p[3] + (q[3] - p[3]) * k)
		local cf = CFrame.Angles(rx, ry, rz)
		if joint == "Root" then
			cf = CFrame.new(0, a.y + (b.y - a.y) * k, 0) * cf
		end
		result[joint] = cf
	end
	return result
end

return table.freeze({ DURATION = DURATION, pose = pose, JOINTS = JOINTS })
