-- Raycer, Copyright (c) 2026 Ransomwave, MIT (docs/physics/licenses/Raycer.txt)
-- Adaptado de getDriveAcceleration y stepVehicle para soportes LaCity.
local Materials = require(script.Parent.Materials)
local Core = require(script.Parent.Core)
local function getDriveAcceleration(config, throttle: number, speed: number, dt: number): number
	if throttle > 0 then
		if speed < -1 then
			return config.BRAKE_DECELERATION * throttle
		end
		return config.ACCELERATION
			* throttle
			* math.clamp((config.MAX_SPEED - speed) / (config.MAX_SPEED * 0.15), 0, 1)
	elseif throttle < 0 then
		if speed > 1 then
			return config.BRAKE_DECELERATION * throttle
		end
		return config.ACCELERATION
			* throttle
			* math.clamp((config.REVERSE_SPEED + speed) / (config.REVERSE_SPEED * 0.15), 0, 1)
	end
	return -math.sign(speed) * math.min(config.COAST_DECELERATION, math.abs(speed) / dt)
end

local function new(chassis, spec, character)
	local model = chassis.Parent
	local tall = spec.profile == "LC07" or spec.profile == "LC08" or chassis.Size.Y > 2.6
	local travel = if tall then 1.12 else 0.85
	local clearance = travel * 0.78
	local config = {
		MAX_SPEED = spec.top,
		ACCELERATION = spec.acc,
		BRAKE_DECELERATION = 138,
		REVERSE_SPEED = 36,
		COAST_DECELERATION = 10,
	}
	local wheels = {}
	local hybrid = model:GetAttribute("PhysicsEngine") == "open-tire"
	for _, name in { "FL", "FR", "RL", "RR" } do
		local joint = chassis:FindFirstChild("Wheel" .. name)
		local front = string.sub(name, 1, 1) == "F"
		local side = if string.sub(name, 2) == "L" then -1 else 1
		local p = if joint
			then joint.C0.Position
			else Vector3.new(
				side * chassis.Size.X * 0.42,
				0,
				(if front then -1 else 1) * (spec.wheelbase or chassis.Size.Z * 0.62) / 2
			)
		local radius = if joint then joint:GetAttribute("Radius") or 1 else 1
		table.insert(wheels, {
			point = Vector3.new(p.X, travel - chassis.Size.Y / 2 - clearance + radius, p.Z),
			radius = radius,
			front = front,
			joint = joint,
			solve = if hybrid then require(script.Parent.OpenTire).new(radius) else nil,
		})
	end
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = { model, character }
	local steer = 0
	local omega = 2 * math.pi * (if tall then 2.55 else 3.05)
	return function(dt, throttle, input, power, limit)
		dt = math.clamp(dt, 0.001, 0.05)
		local frame = chassis.CFrame
		local up = frame.UpVector
		local speed = frame.LookVector:Dot(chassis.AssemblyLinearVelocity)
		local mass = chassis.AssemblyMass
		if mass == math.huge then
			return 0
		end
		local wheelMass = mass / 4
		local peak = math.max(math.abs(throttle), math.abs(input))
		if peak > 0 then
			local scale = math.min(math.sqrt(throttle ^ 2 + input ^ 2), 1) / peak
			throttle *= scale
			input *= scale
		end
		steer += math.clamp(input - steer, -3 * dt, 3 * dt)
		local angle = -steer * math.rad(math.clamp(13 * spec.turn, 23, 36)) / (1 + (speed / 63) ^ 2)
		config.MAX_SPEED = math.max(1, spec.top * limit)
		config.ACCELERATION = spec.acc * power
		local drive = Core.force(wheelMass, getDriveAcceleration(config, throttle, speed, dt))
		local count = 0
		-- Muestrear antes de aplicar impulsos para no sesgar el eje siguiente.
		for _, w in wheels do
			local hit = workspace:Raycast(frame * w.point, -up * (2 * travel + w.radius), params)
			w.impulse = nil
			local offset = -travel
			if hit and hit.Instance.Anchored and hit.Normal:Dot(up) > 0.35 and up.Y > 0 then
				local normal = hit.Normal
				local velocity = chassis:GetVelocityAtPosition(hit.Position)
					- hit.Instance:GetVelocityAtPosition(hit.Position)
				offset = travel + w.radius - hit.Distance
				local load = wheelMass
					* math.clamp(
						workspace.Gravity + omega ^ 2 * offset - 1.36 * omega * normal:Dot(velocity),
						0,
						workspace.Gravity * 3.5
					)
				local forward = CFrame.fromAxisAngle(up, if w.front then angle else 0)
					:VectorToWorldSpace(frame.LookVector)
				forward = (forward - normal * forward:Dot(normal)).Unit
				local right = forward:Cross(normal)
				local surface = Materials.resolve(hit.Material.Name) or Materials.profiles.Concrete
				local slip = right:Dot(velocity)
				local tire
				if w.solve then
					local longitudinal, lateral = w.solve(
						dt,
						wheelMass,
						forward:Dot(velocity),
						slip,
						drive,
						load * surface.grip,
						surface.rolling
					)
					tire = forward * longitudinal + right * lateral
				else
					local lateral = -slip * wheelMass * math.min(if w.front then 13 else 11, 0.48 / dt)
					tire = right * lateral + forward * (drive - speed * wheelMass * 0.024 * surface.rolling)
					local grip = load
						* surface.grip
						* (if w.front then 0.96 else 0.94 - 0.17 * math.min(math.abs(slip) / 32, 1))
					if tire.Magnitude > grip then
						tire = tire.Unit * grip
					end
				end
				w.impulse = (normal * load + tire) * dt
				w.contact = hit.Position
				count += 1
			end
			if w.joint then
				w.joint:SetAttribute("LabTravel", offset - clearance)
			end
		end
		for _, w in wheels do
			if w.impulse then
				chassis:ApplyImpulseAtPosition(w.impulse, w.contact)
			end
		end
		return count
	end
end
return { new = new }
