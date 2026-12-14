--!strict
local Dial = {}
Dial.stations = {
	{ name = "RASPA FM", track = "Milán", artist = "Young Caleb", audio = "rbxassetid://94370401634465" },
	{ name = "PRUEBA FM", track = "Sin audio", artist = "", audio = "" },
}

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
