--!strict
local Dial = {}
-- BEGIN RADIO STUDIO CATALOG
Dial.VOLUME = 0.42
Dial.stations = {
	{
		name = "RASPA FM",
		songs = {
			{
				track = "AstroBoy",
				artist = "Devis V",
				audio = "rbxassetid://92041593562967",
				duration = 136.75102040816327,
				gain = 2.2,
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
				duration = 161.3293424,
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
		name = "RAGE",
		songs = {
			{
				track = "average",
				artist = "m4ks",
				audio = "rbxassetid://98336475569397",
				duration = 123.21523809523809,
			},
			{
				track = "feels like summer time",
				artist = "Foe$antana",
				audio = "rbxassetid://138173920368950",
				duration = 0,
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
				duration = 129.00266666666667,
			},
			{
				track = "Polo Sport",
				artist = "Stefon, santiagoenchufe",
				audio = "rbxassetid://127231848593474",
				duration = 114.0564172335601,
			},
			{
				track = "FANTA",
				artist = "6aru",
				audio = "rbxassetid://93079809666405",
				duration = 96.59733333333334,
			},
		},
	},
	{
		name = "LATE NIGHT FM",
		songs = {
			{
				track = "Old Nav",
				artist = "Young Caleb",
				audio = "rbxassetid://102252479049299",
				duration = 175.15102040816328,
			},
			{
				track = "Poles 1469",
				artist = "Pierre Bourne",
				audio = "rbxassetid://92042216365018",
				duration = 59.06285714285714,
			},
			{
				track = "olvidarte, quise",
				artist = "Vera",
				audio = "rbxassetid://75293005977932",
				duration = 183.52945833333334,
			},
		},
	},
	{
		name = "HOUSE FM",
		songs = {
			{
				track = "Mar de Leva",
				artist = "D.Lacrux, Gian Varela, Samy y Sandra Sandoval",
				shortArtist = "Samy y Sandra",
				audio = "rbxassetid://112573922001443",
				duration = 159.83352083333332,
			},
			{
				track = "House Nation",
				artist = "Woodcamp",
				audio = "rbxassetid://73371616928369",
				duration = 169.00266666666667,
			},
			{
				track = "Jet Set",
				artist = "Can U",
				audio = "rbxassetid://79685748270767",
				duration = 186.29369614512473,
			},
			{
				track = "Step by Step",
				artist = "Royal Intention",
				audio = "rbxassetid://102999289833471",
				duration = 181.48716553287983,
			},
		},
	},
}
-- END RADIO STUDIO CATALOG

-- gain multiplica el volumen base de la radio para una pista concreta (1 por defecto).
type Song = {
	track: string,
	artist: string,
	shortArtist: string?,
	audio: string,
	duration: number,
	startAt: number?,
	endAt: number?,
	gain: number?,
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
	-- Una misma canción nunca suena dos veces seguidas, tampoco entre una ronda y la
	-- siguiente (ni al dar la vuelta a las 128 rondas). Si el primer tema de una ronda repite
	-- el último de la anterior, se cambia por otro de esa ronda, mejor de otro artista.
	local total = #order
	for base = n, total, n do
		local previous = order[(base - 1) % total + 1]
		local first = base % total + 1
		if order[first].audio == previous.audio then
			local pick = 0
			-- Al dar la vuelta, no tocar el último tema de la primera ronda (ya revisado).
			local limit = if base == total and n > 2 then n - 2 else n - 1
			for k = 1, limit do
				local candidate = order[first + k]
				if candidate.audio ~= previous.audio then
					if candidate.artist ~= previous.artist then
						pick = k
						break
					elseif pick == 0 then
						pick = k
					end
				end
			end
			if pick > 0 then
				order[first], order[first + pick] = order[first + pick], order[first]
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

function Dial.endTime(song: Song): number
	return math.min(song.duration, song.endAt or song.duration)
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
	return if start >= 0 and start < Dial.endTime(item) then item else nil
end

-- duration mide el archivo completo. Solo el tramo emitido cuenta para el reloj.
local function airtime(song: Song): number
	return Dial.endTime(song) - (song.startAt or 0)
end

local schedules: { [number]: { order: { Song }, duration: number, size: number } } = {}
function Dial.rebuild()
	for index, station in ipairs(Dial.stations) do
		local total = 0
		local songs = {}
		for _, song in ipairs(station.songs) do
			local item = Dial.playable(song)
			if item then
				total += airtime(item)
				table.insert(songs, item)
			end
		end
		-- La misma semilla y el mismo reloj en todos los servidores.
		schedules[index] = { order = Dial.schedule(songs, 7319 + index), duration = total, size = #songs }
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
