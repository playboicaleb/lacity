--!strict
-- Anchos en studs. La reserva lateral queda fuera de los carriles.
local Profiles = {}
Profiles.avenida = { lanes = 6, lane = 12, median = 10, parking = 9, walk = 22, radius = 20 }
Profiles.secundaria = { lanes = 4, lane = 11.5, median = 0, parking = 0, walk = 16, radius = 16 }
Profiles.residencial = { lanes = 2, lane = 11, median = 0, parking = 4, walk = 10, radius = 12 }
Profiles.playa = { lanes = 2, lane = 12, median = 0, parking = 8, walk = 20, radius = 16 }
Profiles.cuesta = { lanes = 2, lane = 12, median = 0, parking = 0, walk = 12, radius = 14 }
Profiles.curb = 0.55
Profiles.crossing = 14
Profiles.transition = 40
Profiles.landmark = 260

function Profiles.select(kind: string, y: number, slope: number, pilot: boolean)
	if pilot then
		return Profiles.avenida
	end
	if kind == "trunk" or y < 24 then
		return Profiles.playa
	end
	if kind == "primary" then
		return Profiles.secundaria
	end
	if slope > 0.055 then
		return Profiles.cuesta
	end
	if kind == "secondary" then
		return Profiles.secundaria
	end
	return Profiles.residencial
end

function Profiles.inside(x: number, z: number)
	-- Incluir la boca oeste contigua al cruce 6. Sus dos brazos casi paralelos
	-- necesitan la misma sección hasta el siguiente nodo para no tapar la acera.
	return x >= -2540 and x <= -1380 and math.abs(z + 1892) <= 540
end
return Profiles
