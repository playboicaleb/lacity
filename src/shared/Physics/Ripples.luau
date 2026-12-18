--!strict
-- Ondas finas del mar para el normal map de El Guest. Solo cálculo, sin Roblox:
-- se prueba con `luau tools/ocean/ripples.luau`.
-- La textura se repite sin costuras cada TILE studs y el bucle de FRAMES dura
-- PERIOD segundos exactos, así que todas las ondas cierran ciclo a la vez.
local Ripples = {}

Ripples.SIZE = 128
Ripples.FRAMES = 64
Ripples.PERIOD = 4
Ripples.TILE = 36

local STUD = 0.28 -- metros por stud
local G = 9.81
local SLOPE = 0.9 -- suma de pendientes si todas coinciden (raro)

-- Vectores enteros (ciclos por repetición) para que el borde coincida.
-- Viento dominante hacia +X, como el oleaje de Physics/Ocean.
local directions = {
	{ 3, 1 },
	{ 2, -3 },
	{ 5, 2 },
	{ -2, 5 },
	{ 7, -2 },
	{ 6, 5 },
	{ 9, 4 },
	{ 11, -3 },
	{ 4, -12 },
	{ 15, 6 },
}

export type Wave = { kx: number, ky: number, cycles: number, amp: number, phase: number }

-- Dispersión de aguas profundas redondeada a ciclos enteros por PERIOD.
function Ripples.waves(): { Wave }
	local list = {}
	local total = 0
	for i, d in directions do
		local k = math.sqrt(d[1] * d[1] + d[2] * d[2])
		local length = Ripples.TILE * STUD / k
		local omega = math.sqrt(G * 2 * math.pi / length)
		local cycles = math.max(1, math.floor(omega * Ripples.PERIOD / (2 * math.pi) + 0.5))
		-- Pendiente de cada onda decreciente con la frecuencia.
		local slope = k ^ -0.35
		total += slope
		-- Fases fijas para que todos los clientes vean la misma textura.
		table.insert(list, { kx = d[1], ky = d[2], cycles = cycles, amp = slope / k, phase = i * 2.399 })
	end
	local scale = SLOPE / total * Ripples.TILE / (2 * math.pi)
	for _, w in list do
		w.amp *= scale
	end
	return list
end

-- Fotograma `frame` (0..FRAMES-1) como RGBA8 listo para WritePixelsBuffer.
-- `tables` guarda seno y coseno espaciales por onda y se reutiliza entre fotogramas.
export type Tables = { sin: { buffer }, cos: { buffer }, waves: { Wave } }

function Ripples.tables(): Tables
	local size = Ripples.SIZE
	local waves = Ripples.waves()
	local sins, coss = {}, {}
	for _, w in waves do
		local s = buffer.create(size * size * 4)
		local c = buffer.create(size * size * 4)
		for y = 0, size - 1 do
			for x = 0, size - 1 do
				local a = 2 * math.pi * (w.kx * x + w.ky * y) / size + w.phase
				local o = (y * size + x) * 4
				buffer.writef32(s, o, math.sin(a))
				buffer.writef32(c, o, math.cos(a))
			end
		end
		table.insert(sins, s)
		table.insert(coss, c)
	end
	return { sin = sins, cos = coss, waves = waves }
end

-- `yield` permite repartir el cálculo entre fotogramas del juego.
function Ripples.frame(t: Tables, frame: number, yield: (() -> ())?): buffer
	local size = Ripples.SIZE
	local out = buffer.create(size * size * 4)
	local n = #t.waves
	local gx, gy, cb, sb = table.create(n, 0), table.create(n, 0), table.create(n, 0), table.create(n, 0)
	for i, w in t.waves do
		local b = 2 * math.pi * w.cycles * frame / Ripples.FRAMES
		-- Derivada respecto a la posición en studs: A·k·cos(a + b).
		local k = 2 * math.pi / Ripples.TILE
		gx[i], gy[i] = w.amp * k * w.kx, w.amp * k * w.ky
		cb[i], sb[i] = math.cos(b), math.sin(b)
	end
	for y = 0, size - 1 do
		for x = 0, size - 1 do
			local o = (y * size + x) * 4
			local dx, dy = 0, 0
			for i = 1, n do
				local c = buffer.readf32(t.cos[i], o) * cb[i] - buffer.readf32(t.sin[i], o) * sb[i]
				dx += gx[i] * c
				dy += gy[i] * c
			end
			local inv = 1 / math.sqrt(dx * dx + dy * dy + 1)
			buffer.writeu8(out, o, math.floor((-dx * inv * 0.5 + 0.5) * 255 + 0.5))
			buffer.writeu8(out, o + 1, math.floor((-dy * inv * 0.5 + 0.5) * 255 + 0.5))
			buffer.writeu8(out, o + 2, math.floor((inv * 0.5 + 0.5) * 255 + 0.5))
			buffer.writeu8(out, o + 3, 255)
		end
		if yield and y % 16 == 15 then
			yield()
		end
	end
	return out
end

-- Fotograma compartido entre clientes a partir del reloj del servidor.
function Ripples.index(now: number): number
	return math.floor((now % Ripples.PERIOD) / Ripples.PERIOD * Ripples.FRAMES) % Ripples.FRAMES
end

return Ripples
