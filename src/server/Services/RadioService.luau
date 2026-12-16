--!strict
-- El servidor decide la disponibilidad. Una conexión lenta de un jugador no retira canciones.
local Content = game:GetService("ContentProvider")
local Shared = game:GetService("ReplicatedStorage").Shared
local Dial = require(Shared.RadioDial)
local Net = require(Shared.Net)
local RadioService = {}

local function available(audio: string): (boolean, number)
	local probe = Instance.new("Sound")
	probe.SoundId = audio
	probe.Parent = game:GetService("SoundService")
	local success = false
	local ok = pcall(function()
		Content:PreloadAsync({ probe }, function(_, status)
			success = status == Enum.AssetFetchStatus.Success
		end)
	end)
	local loaded = ok and success and probe.IsLoaded and probe.TimeLength > 0
	local duration = probe.TimeLength
	probe:Destroy()
	return loaded, duration
end

-- Emisora compartida del coche: la elige solo quien va al volante y la oyen todos dentro.
local function carRadio(player: Player, station: unknown)
	if typeof(station) ~= "number" or station ~= station // 1 or station < 0 or station > #Dial.stations then
		return
	end
	local char = player.Character
	local h = char and char:FindFirstChildOfClass("Humanoid")
	local seat = h and h.SeatPart
	if not (seat and seat:IsA("VehicleSeat") and seat.Occupant == h) then
		return
	end
	local car: Instance? = seat
	while car and not car:GetAttribute("ArcadeCar") do
		car = car.Parent
	end
	if car then
		car:SetAttribute("RadioStation", station)
	end
end

function RadioService.start()
	Net.get("CarRadio").OnServerEvent:Connect(carRadio)
	local probes: { [string]: boolean } = {}
	for _, station in ipairs(Dial.stations) do
		for _, song in ipairs(station.songs) do
			if probes[song.audio] then
				continue
			end
			probes[song.audio] = true
			task.spawn(function()
				local key = Dial.statusKey(song.audio)
				while true do
					local ok, duration = available(song.audio)
					for attempt = 1, 2 do
						if ok then
							break
						end
						task.wait(5 * attempt)
						ok, duration = available(song.audio)
					end
					if ok then
						Shared.RadioDial:SetAttribute(Dial.durationKey(song.audio), duration)
					end
					if (Shared.RadioDial:GetAttribute(key) == true) ~= not ok then
						Shared.RadioDial:SetAttribute(key, if ok then nil else true)
						warn(
							("[Radio] %s | %s | %s - %s | %s"):format(
								if ok then "Restaurada" else "Fuera de emisión tras 3 fallos",
								station.name,
								song.artist,
								song.track,
								song.audio
							)
						)
					end
					task.wait(if ok then 1800 else 300)
				end
			end)
		end
	end
end

return RadioService
