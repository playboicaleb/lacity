--!strict
-- Coeficientes relativos de ensayo. No sobrescriben las propiedades nativas.
local function surface(native: string, grip: number, rolling: number)
	return table.freeze({ native = native, grip = grip, rolling = rolling })
end

local profiles = table.freeze({
	Asphalt = surface("Asphalt", 1, 1),
	WetAsphalt = surface("Asphalt", 0.72, 1.1),
	Concrete = surface("Concrete", 0.96, 1),
	Sand = surface("Sand", 0.5, 4),
	Grass = surface("Grass", 0.65, 2),
	Dirt = surface("Ground", 0.7, 2),
	Gravel = surface("Pebble", 0.75, 1.8),
	Metal = surface("Metal", 0.8, 1),
	Wood = surface("Wood", 0.85, 1),
	Glass = surface("Glass", 0.55, 1),
	Water = surface("Water", 0, 0),
	Plastic = surface("Plastic", 0.8, 1),
	Rubber = surface("Rubber", 1.1, 1.2),
})
local aliases = { Ground = "Dirt", Pebble = "Gravel", SmoothPlastic = "Plastic" }

local function resolve(native: string, wet: boolean?)
	if native == "Asphalt" and wet then
		return profiles.WetAsphalt
	end
	return profiles[aliases[native] or native]
end
return table.freeze({ profiles = profiles, resolve = resolve })
