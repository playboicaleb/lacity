--!strict
local cfg = require(script.Parent.Config.Movement)
local Agile = {}
function Agile.new()
	return {
		speed = 0, -- aceleración desde reposo
		energy = 1,
		delay = 0,
		tired = false,
		previous = Vector3.zero,
		fast = false,
		locked = false,
		lastPos = nil :: Vector3?, -- lo usa SprintService para medir la velocidad
	}
end
export type State = typeof(Agile.new())

function Agile.step(
	s: State,
	dt: number,
	velocity: Vector3,
	forward: Vector3,
	ground: boolean,
	seated: boolean
): number
	local going = not seated and velocity.Magnitude > 0.02
	local target = if s.fast then (if s.tired then 14 else cfg.Sprint) else cfg.Walk
	if going then
		local dir = velocity.Unit
		if s.previous:Dot(dir) < -0.4 then
			s.speed = math.min(s.speed, cfg.Reverse)
		end
		s.previous = dir
		if s.locked then
			local dot = dir:Dot(forward)
			target = math.min(target, if dot < -0.3 then 8 elseif dot < 0.45 then 13 else cfg.Sprint)
		end
		s.speed = math.max(cfg.Start, s.speed)
	else
		target = 0
		s.previous = Vector3.zero
	end
	s.speed += math.clamp(target - s.speed, -cfg.Brake * dt, cfg.Acceleration * dt)
	local actual = if going then math.min(velocity.Magnitude, s.speed) else 0
	if s.fast and not s.tired and ground and actual > 14 then
		s.energy = math.max(0, s.energy - dt / cfg.Effort)
		s.delay = cfg.Delay
		if s.energy <= 1e-6 then
			s.energy = 0
			s.tired = true
		end
	else
		local recovery = if seated then 9 elseif not going then 8 elseif actual > 12 then 15 else 11
		s.energy = math.min(1, s.energy + math.max(0, dt - s.delay) / recovery)
		s.delay = math.max(0, s.delay - dt)
		if s.energy >= cfg.Resume then
			s.tired = false
		end
	end
	return math.max(cfg.Start, s.speed)
end
return Agile
