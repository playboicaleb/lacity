--!strict
local Dial = {}
Dial.VOLUME = 0.42
-- Duraciones medidas en Roblox, en segundos. La emisión no depende del tiempo de carga local.
Dial.stations = {
	{
		name = "RASPA FM",
		songs = {
			{
				track = "Milán",
				artist = "Young Caleb",
				audio = "rbxassetid://94370401634465",
				duration = 155.29666666666665,
				gain = 2.2,
			},
			{
				track = "AstroBoy",
				artist = "Devis V",
				audio = "rbxassetid://92041593562967",
				duration = 0, -- Esperar la medición del servidor antes de emitir.
				gain = 2.2,
			},
			{
				track = "Old Nav",
				artist = "Young Caleb",
				audio = "rbxassetid://102252479049299",
				duration = 175.15102040816328,
			},
		},
	},
	{
		name = "ROBLOX CLASICS FM",
		songs = {
			{
				track = "Raining Tacos",
				artist = "Parry Gripp",
				audio = "rbxassetid://142376088",
				duration = 94.90285714285714,
			},
			{
				track = "Crab Rave",
				artist = "Noisestorm",
				audio = "rbxassetid://5410086218",
				duration = 161.32934240,
			},
			{
				track = "Relaxed Scene",
				artist = "Themes International",
				audio = "rbxassetid://1848354536",
				duration = 97.02496598639456,
				gain = 1.5,
			},
			{
				track = "Life",
				artist = "Tobu",
				audio = "rbxassetid://111531789034719",
				duration = 204.43269841269841,
			},
			{
				track = "Infectious",
				artist = "Tobu",
				audio = "rbxassetid://79451196298919",
				duration = 300.0146485260771,
			},
			{
				track = "Candyland (Remix)",
				artist = "Tobu",
				audio = "rbxassetid://112791021679473",
				duration = 206.7187528,
			},
			{
				track = "Alone",
				artist = "",
				audio = "rbxassetid://71081898119547",
				duration = 182.237125,
				startAt = 15,
			},
		},
	},
	{
		name = "RED",
		songs = {
			{
				track = "Talkative",
				artist = "Playboi Carti",
				audio = "rbxassetid://82657217102757",
				duration = 0,
			},
			{
				track = "Going Outta Style",
				artist = "Playboi Carti",
				audio = "rbxassetid://81620533051484",
				duration = 103.39845804988663,
				gain = 2.2, -- El archivo viene bajo: sube el volumen solo de esta pista.
			},
		},
	},
	{
		name = "EL UNDER",
		songs = {
			{
				track = "Freezer",
				artist = "Talented Broke Boys",
				audio = "rbxassetid://111213470830732",
				duration = 154.64596371882087,
			},
			{
				track = "El Sol Brilla",
				artist = "Polimá Westcoast",
				audio = "rbxassetid://103649716056872",
				duration = 0, -- Esperar la medición del servidor antes de emitir.
			},
		},
	},
}

-- gain multiplica el volumen base de la radio para una pista concreta (1 por defecto).
-- plays (skits, cuñas): veces que suena en cada ronda, repartidas lo más separadas posible
-- entre las canciones. Sin plays, la pista entra en la mezcla normal una vez por ronda.
type Song = {
	track: string,
	artist: string,
	audio: string,
	duration: number,
	startAt: number?,
	gain: number?,
	plays: number?,
}
local ROUNDS = 128
local ARTIST_DISTANCE = 3

-- Cada fila recibe como máximo un tema de cada artista. Al leer las filas
-- seguidas, el artista más frecuente queda espaciado lo mejor posible.
function Dial.schedule(songs: { Song }, seed: number): { Song }
	local counts: { [string]: number } = {}
	local rows = 0
	for _, song in ipairs(songs) do
		counts[song.artist] = (counts[song.artist] or 0) + 1
		rows = math.max(rows, counts[song.artist])
	end
	local n = #songs
	if n <= 1 then
		return table.clone(songs)
	end
	local sorted = table.clone(songs)
	table.sort(sorted, function(a, b)
		if counts[a.artist] ~= counts[b.artist] then
			return counts[a.artist] > counts[b.artist]
		end
		if a.artist ~= b.artist then
			return a.artist < b.artist
		end
		return a.audio < b.audio
	end)
	local order: { Song } = {}
	for row = 1, rows do
		for i = row, n, rows do
			table.insert(order, sorted[i])
		end
	end
	-- Incluir los vecinos de la última ronda al mezclar la primera.
	for i = n + 1, ROUNDS * n do
		order[i] = order[i - n]
	end
	local random = Random.new(seed)
	local enough = n >= rows * ARTIST_DISTANCE
	local function fits(pos: number)
		local artist = order[pos].artist
		for d = 1, ARTIST_DISTANCE - 1 do
			if
				order[(pos - 1 + d) % #order + 1].artist == artist
				or order[(pos - 1 - d) % #order + 1].artist == artist
			then
				return false
			end
		end
		return true
	end
	for base = 0, #order - n, n do
		for i = base + n, base + 2, -1 do
			local j = random:NextInteger(base + 1, i)
			local a, b = order[i], order[j]
			if a.artist == b.artist then
				order[i], order[j] = b, a
			elseif enough or (counts[a.artist] == 1 and counts[b.artist] == 1) then
				order[i], order[j] = b, a
				if not fits(i) or not fits(j) then
					order[i], order[j] = a, b
				end
			end
		end
	end
	return order
end

function Dial.statusKey(audio: string): string
	return "Unavailable_" .. string.sub(audio, #"rbxassetid://" + 1)
end

function Dial.durationKey(audio: string): string
	return "Duration_" .. string.sub(audio, #"rbxassetid://" + 1)
end

function Dial.playable(song: Song): Song?
	if script:GetAttribute(Dial.statusKey(song.audio)) then
		return nil
	end
	local item = song
	if song.duration == 0 then
		local duration = script:GetAttribute(Dial.durationKey(song.audio))
		if type(duration) ~= "number" or duration <= 0 then
			return nil
		end
		item = table.clone(song)
		item.duration = duration
	end
	local start = item.startAt or 0
	return if start >= 0 and start < item.duration then item else nil
end

-- duration mide el archivo completo. Solo el tramo emitido cuenta para el reloj.
local function airtime(song: Song): number
	return song.duration - (song.startAt or 0)
end

-- Mete cada extra (skit) plays veces en cada ronda de n canciones, a distancias iguales
-- (n / plays) y con un desfase al azar por ronda para que no caiga siempre en el mismo hueco.
-- Sin canciones suficientes las repeticiones quedan cerca; con muchas, muy separadas.
function Dial.interleave(order: { Song }, n: number, extras: { Song }, seed: number): { Song }
	local random = Random.new(seed)
	local result: { Song } = {}
	for base = 0, #order - n, n do
		local slots: { { Song } } = {}
		for i = 0, n - 1 do
			slots[i] = {}
		end
		for _, extra in ipairs(extras) do
			local plays = extra.plays or 1
			local shift = random:NextNumber()
			for k = 0, plays - 1 do
				local slot = math.floor((k + shift) * n / plays) % n
				table.insert(slots[slot], extra)
			end
		end
		for i = 0, n - 1 do
			for _, extra in ipairs(slots[i]) do
				table.insert(result, extra)
			end
			table.insert(result, order[base + i + 1])
		end
	end
	return result
end

local schedules: { [number]: { order: { Song }, duration: number, size: number } } = {}
function Dial.rebuild()
	for index, station in ipairs(Dial.stations) do
		local total = 0
		local songs = {}
		local extras = {}
		for _, song in ipairs(station.songs) do
			local item = Dial.playable(song)
			if item and item.plays then
				table.insert(extras, item)
			elseif item then
				total += airtime(item)
				table.insert(songs, item)
			end
		end
		-- La misma semilla y el mismo reloj en todos los servidores.
		local order = Dial.schedule(songs, 7319 + index)
		local size = #songs
		if #extras > 0 and size > 0 then
			order = Dial.interleave(order, size, extras, 9157 + index)
			for _, extra in ipairs(extras) do
				total += airtime(extra) * (extra.plays or 1)
				size += extra.plays or 1
			end
		end
		schedules[index] = { order = order, duration = total, size = size }
	end
end
Dial.rebuild()

function Dial.nowPlaying(index: number, now: number): (Song?, number)
	local schedule = schedules[index]
	local n = schedule.size
	if n == 0 then
		return nil, 0
	end
	local round = math.floor(now / schedule.duration)
	local base = (round % (#schedule.order / n)) * n
	local offset = now % schedule.duration
	for i = base + 1, base + n do
		local song = schedule.order[i]
		if offset < airtime(song) then
			return song, (song.startAt or 0) + offset
		end
		offset -= airtime(song)
	end
	local following = schedule.order[(base + n) % #schedule.order + 1]
	return following, following.startAt or 0
end

function Dial.new()
	local lastCar: Instance? = nil
	local index = 1
	local random = Random.new()
	local function enter(car: Instance)
		if car ~= lastCar or schedules[index].size == 0 then
			lastCar = car
			local available = {}
			for i, schedule in ipairs(schedules) do
				if schedule.size > 0 then
					table.insert(available, i)
				end
			end
			if #available > 0 then
				index = available[random:NextInteger(1, #available)]
			end
		end
		return index
	end
	local function tune(station: number)
		index = station
		return index
	end
	local function step(direction: number)
		return tune((index - 1 + direction) % #Dial.stations + 1)
	end
	return { enter = enter, step = step, tune = tune }
end

return Dial
