--!strict
-- Velocidades en studs/s. El servidor mide la componente normal del impacto.
local Damage = {}

function Damage.loss(closing: number, drop: number): number
	local impact = math.min(closing, drop)
	if impact >= 135 then
		return 40
	end
	if impact >= 85 then
		return 24
	end
	if impact >= 48 then
		return 10
	end
	return 0
end

function Damage.performance(health: number): (number, number)
	if health <= 15 then
		return 0.3, 0.35
	end
	if health < 40 then
		return 0.6, 0.75
	end
	if health < 70 then
		return 0.9, 1
	end
	return 1, 1
end

return Damage
