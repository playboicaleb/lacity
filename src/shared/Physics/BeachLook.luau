--!strict
-- Apariencia de Playa compartida entre la ciudad y Water Lab.
local Beach = {}
Beach.color = Color3.fromRGB(23, 101, 99)
Beach.reflectance = 0.48
Beach.transparency = 0.62
local cool = Color3.fromRGB(141, 193, 178)
local sky = Color3.fromRGB(185, 206, 214)
local gold = Color3.fromRGB(255, 240, 209)

function Beach.shade(
	base: Color3,
	sun: Vector3,
	view: Vector3,
	x: number,
	z: number,
	h: number,
	time: number,
	shoal: number,
	detail: number
): (Color3, number)
	local grazing = (1 - math.clamp(view.Y / math.max(0.1, view.Magnitude), 0, 1)) ^ 4
	local sheen = 0
	if sun.Y > 0 and view.Y > 0 then
		local half = sun + view.Unit
		local slope = math.noise(x / 12, z / 12, time % 1024 * 0.5) * 0.18 * detail
		local alignment = (half.Y + half.X * slope - half.Z * slope * 0.65) / math.max(0.001, half.Magnitude)
		sheen = math.clamp(alignment, 0, 1) ^ 90
	end
	local color = base:Lerp(cool, 0.13 + 0.48 * shoal + 0.10 * math.min(1, h))
		:Lerp(sky, grazing * 0.46)
		:Lerp(gold, sheen * 0.58)
	local opacity = if h <= 0
		then 0
		else math.clamp(0.5 + grazing * 0.35 + sheen * 0.23 - 0.2 * shoal, 0.24, 0.94)
	return color, opacity
end

return Beach
