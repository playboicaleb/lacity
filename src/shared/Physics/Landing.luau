--!strict
-- Distancias en studs. Exigir altura y velocidad de la misma caída.
local function hard(drop: number, down: number, gap: number): boolean
	return drop >= 16 and down >= 75 and gap <= 1.5
end

return table.freeze({ hard = hard })
