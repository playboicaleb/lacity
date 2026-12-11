--!strict
-- Hora y clima compartidos. El servidor guarda unos pocos atributos en ReplicatedStorage.SkyState
-- y cada cliente calcula la hora exacta con el reloj del servidor (workspace:GetServerTimeNow()),
-- así todos ven el mismo cielo sin enviar la hora cada fotograma.
--   ClockAnchor  hora del juego en el instante TimeAnchor
--   TimeAnchor   segundos del servidor
--   Rate         horas de juego por segundo real
--   Paused       true = el tiempo no avanza
--   WeatherFrom / WeatherTo / WeatherStart / WeatherDuration   transición de clima
--   Ovr_*        ajustes manuales del panel de pruebas (vacío = automático)

local SkyClock = {}

function SkyClock.clock(state: Instance, now: number): number
	local anchor = (state:GetAttribute("ClockAnchor") :: number?) or 12
	if state:GetAttribute("Paused") then
		return anchor % 24
	end
	local t0 = (state:GetAttribute("TimeAnchor") :: number?) or now
	local rate = (state:GetAttribute("Rate") :: number?) or 0
	return (anchor + (now - t0) * rate) % 24
end

-- devuelve los dos climas y cuánto se ha avanzado de uno a otro (0-1)
function SkyClock.weather(state: Instance, now: number): (string, string, number)
	local from = (state:GetAttribute("WeatherFrom") :: string?) or "Clear"
	local to = (state:GetAttribute("WeatherTo") :: string?) or from
	local start = (state:GetAttribute("WeatherStart") :: number?) or 0
	local dur = (state:GetAttribute("WeatherDuration") :: number?) or 1
	local t = if dur > 0 then math.clamp((now - start) / dur, 0, 1) else 1
	return from, to, t
end

return SkyClock
