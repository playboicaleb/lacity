--!strict
-- Cada turno de emisión tiene su propio Sound. Solo se conserva la precarga
-- del siguiente turno, aunque la emisora tenga una sola canción.
local Playback = {}
type Song = { audio: string, track: string, gain: number? }

function Playback.new(create: (Song) -> Sound)
	local active: Sound? = nil
	local queued: Sound? = nil
	local started = false
	local previousTarget, previousPosition = -1, -1
	local progressAt, loadingAt, retryAt = 0, 0, 0
	local silentAt: number? = nil

	local function release()
		if active then
			active:Destroy()
			active = nil
		end
		started = false
		silentAt = nil
		previousPosition = -1
	end

	local function stop()
		release()
		if queued then
			queued:Destroy()
			queued = nil
		end
		previousTarget = -1
	end

	local function update(
		song: Song,
		target: number,
		remaining: number,
		nextSong: Song?,
		clock: number
	): string?
		if not active or active.SoundId ~= song.audio or target + 0.5 < previousTarget then
			release()
			if queued and queued.SoundId == song.audio then
				active, queued = queued, nil
			else
				active = create(song)
			end
			loadingAt, retryAt = clock, clock
		end
		previousTarget = target
		if queued and (not nextSong or queued.SoundId ~= nextSong.audio) then
			queued:Destroy()
			queued = nil
		end
		if nextSong and not queued then
			queued = create(nextSong)
		end
		local sound = active :: Sound
		local ready = sound.IsLoaded and sound.TimeLength > target
		if ready and started then
			if sound.TimePosition ~= previousPosition then
				progressAt = clock
			end
			if sound.PlaybackLoudness > 0 or sound.Volume <= 0 then
				silentAt = nil
			else
				silentAt = silentAt or clock
			end
			local silent = silentAt ~= nil and clock - silentAt >= 4 and remaining > 3
			local stalled = clock - progressAt >= 2 or not sound.IsPlaying
			if (silent or stalled) and clock >= retryAt then
				-- Stop/Play sobre el mismo objeto puede mantener el reloj sin audio.
				release()
				sound = create(song)
				active = sound
				loadingAt, retryAt = clock, clock + 8
				ready = sound.IsLoaded and sound.TimeLength > target
			end
		end
		if not ready then
			if clock - loadingAt >= 10 then
				release()
				active = create(song)
				loadingAt = clock
				return "Reconectando · " .. song.track
			end
			return if clock - loadingAt >= 4 or retryAt > clock
				then "Reconectando · " .. song.track
				else "Sintonizando…"
		end
		if not started or not sound.IsPlaying then
			sound:Play()
			sound.TimePosition = target
			started = true
			progressAt = clock
		elseif math.abs(sound.TimePosition - target) > 0.5 then
			sound.TimePosition = target
		end
		previousPosition = sound.TimePosition
		return nil
	end
	return { update = update, stop = stop }
end

return Playback
