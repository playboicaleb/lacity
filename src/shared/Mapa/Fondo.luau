--!strict
-- Lee la rejilla del suelo de MapaService ("x0,z0,celda,columnas,filas|W12L30;...") y la junta en
-- rectángulos grandes (pocas piezas en el ViewportFrame: importa en el iPhone).

export type Rect = { x: number, z: number, w: number, d: number, k: string } -- centro y tamaño en studs
export type Ground = { x0: number, z0: number, cell: number, cols: number, rows: number, rects: { Rect } }

local Fondo = {}

function Fondo.parse(value: string, skip: { [string]: boolean }?): Ground?
	local head, body = value:match("^([^|]+)|(.*)$")
	if not head then
		return nil
	end
	local x0, z0, cell, cols, rows = head:match("(-?%d+),(-?%d+),(%d+),(%d+),(%d+)")
	if not x0 then
		return nil
	end
	local g: Ground = {
		x0 = tonumber(x0) :: number,
		z0 = tonumber(z0) :: number,
		cell = tonumber(cell) :: number,
		cols = tonumber(cols) :: number,
		rows = tonumber(rows) :: number,
		rects = {},
	}
	local ignore = skip or {}
	-- tramos abiertos: clave "columna:largo:clase" -> fila de inicio
	local open: { [string]: { number } } = {}
	local function close(key: string, info: { number }, endRow: number)
		local c0, len, r0 = info[1], info[2], info[3]
		local k = key:sub(-1)
		table.insert(g.rects, {
			x = g.x0 + (c0 + len / 2) * g.cell,
			z = g.z0 + (r0 + (endRow - r0) / 2) * g.cell,
			w = len * g.cell,
			d = (endRow - r0) * g.cell,
			k = k,
		})
	end
	local r = 0
	for row in (body .. ";"):gmatch("([^;]*);") do
		local now: { [string]: { number } } = {}
		local c = 0
		for k, n in row:gmatch("(%a)(%d+)") do
			local len = tonumber(n) :: number
			if not ignore[k] then
				local key = c .. ":" .. len .. ":" .. k
				local prev = open[key]
				if prev then
					now[key] = prev
					open[key] = nil
				else
					now[key] = { c, len, r }
				end
			end
			c += len
		end
		for key, info in open do
			close(key, info, r)
		end
		open = now
		r += 1
	end
	for key, info in open do
		close(key, info, r)
	end
	return g
end

return Fondo
