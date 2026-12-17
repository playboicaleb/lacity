--!strict
-- La longitud es la del mapa. Masa en unidades de Roblox, tiempo en segundos.
local Core = { studsPerMeter = 2.9 }

function Core.meters(studs: number): number
	return studs / Core.studsPerMeter
end

function Core.kmh(studsPerSecond: number): number
	return Core.meters(studsPerSecond) * 3.6
end

function Core.studsPerSecond(kmh: number): number
	return kmh / 3.6 * Core.studsPerMeter
end

-- Componentes por eje. El llamador pasa AssemblyMass y, para peso, workspace.Gravity.
function Core.force(mass: number, acceleration: number): number
	return mass * acceleration
end

function Core.impulse(mass: number, deltaVelocity: number): number
	return mass * deltaVelocity
end

-- Cambio de velocidad de un choque inelástico unidimensional.
function Core.contactDelta(mass: number, otherMass: number, closing: number): number
	if mass <= 0 or otherMass <= 0 or closing <= 0 then
		return 0
	end
	return closing / (1 + mass / otherMass)
end

return table.freeze(Core)
