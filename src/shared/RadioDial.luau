--!strict
local Dial = {}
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
			},
		},
	},
}

function Dial.nowPlaying(index: number, now: number)
	local songs = Dial.stations[index].songs
	local total = 0
	for _, song in ipairs(songs) do
		total += song.duration
	end
	local offset = now % total
	local start = 0
	for _, song in ipairs(songs) do
		if offset < start + song.duration then
			return song, offset - start
		end
		start += song.duration
	end
	return songs[1], 0
end

function Dial.new()
	local lastCar: Instance? = nil
	local index = 1
	local random = Random.new()
	local function enter(car: Instance)
		if car ~= lastCar then
			lastCar = car
			index = random:NextInteger(1, #Dial.stations)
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
