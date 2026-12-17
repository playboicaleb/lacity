--!strict
-- Misma altura que el bordillo de la ciudad. El parachoques debe librarlo
-- antes de que el centro de la rueda llegue al borde.
local Curb = { height = 0.8 }
function Curb.clearance(tall: boolean): number
	return Curb.height + (if tall then 0.55 else 0.32)
end

-- Altura adicional del apoyo según el arco del neumático en el borde.
function Curb.lift(radius: number, advance: number, rise: number): number
	if radius <= 0 or advance >= radius or rise <= 0 or rise > Curb.height + 0.15 then
		return 0
	end
	local arc = radius - math.sqrt(radius * radius - advance * advance)
	return math.max(0, rise - arc)
end
return table.freeze(Curb)
