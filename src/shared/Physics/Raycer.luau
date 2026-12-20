-- Raycer, Copyright (c) 2026 Ransomwave, MIT (docs/physics/licenses/Raycer.txt)
-- Adaptado de getDriveAcceleration y stepVehicle para soportes LaCity.
local Materials = require(script.Parent.Materials)
local Curb = require(script.Parent.Curb)
local Core = require(script.Parent.Core)
local Suspension = require(script.Parent.Suspension)
local reverseSpeed = 54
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
	local travel = if tall then 1.35 else 1.15
	local clearance = chassis:GetAttribute("RideClearance") or Curb.clearance(tall)
	local config = {
		MAX_SPEED = spec.top,
		ACCELERATION = spec.acc,
		BRAKE_DECELERATION = 138,
		REVERSE_SPEED = reverseSpeed,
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
		-- Roblox integra la fuerza durante los subpasos físicos, sin un golpe por fotograma.
		local anchor = Instance.new("Attachment")
		anchor.Name = "Suspension" .. name
		anchor.Parent = chassis
		local force = Instance.new("VectorForce")
		force.RelativeTo = Enum.ActuatorRelativeTo.World
		force.ApplyAtCenterOfMass = false
		force.Attachment0 = anchor
		force.Force = Vector3.zero
		force.Parent = anchor
		table.insert(wheels, {
			anchor = anchor,
			force = force,
			visual = 0,
			grounded = false,
			point = Vector3.new(p.X, travel - chassis.Size.Y / 2 - clearance + radius, p.Z),
			radius = radius,
			front = front,
			joint = joint,
			solve = if hybrid then require(script.Parent.OpenTire).new(radius) else nil,
		})
	end
	local center = Instance.new("Attachment")
	center.Name = "AirAssist"
	center.Parent = chassis
	local lift = Instance.new("VectorForce")
	lift.RelativeTo = Enum.ActuatorRelativeTo.World
	lift.Attachment0 = center
	lift.ApplyAtCenterOfMass = true
	lift.Force = Vector3.zero
	lift.Parent = center
	local params = RaycastParams.new()
	params.IgnoreWater = true
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = { model, character }
	local steer = 0
	local airTime = math.huge
	local omega = 2 * math.pi * (if tall then 2.55 else 3.05)
	local function step(dt, throttle, input, power, limit, pedals, overlap)
		-- Usar el tiempo físico antes de acotar los controles. A 10 Hz el
		-- amortiguador anterior mantenía durante 100 ms la fuerza de un paso corto.
		local stiffness, damping = Suspension.gains(omega, dt)
		dt = math.clamp(dt, 0.001, 0.2)
		local frame = chassis.CFrame
		local up = frame.UpVector
		local speed = frame.LookVector:Dot(chassis.AssemblyLinearVelocity)
		local mass = chassis.AssemblyMass
		lift.Force = Vector3.zero
		if mass == math.huge or model:GetAttribute("Flooded") then
			for _, w in wheels do
				w.force.Force = Vector3.zero
			end
			return 0
		end
		local wheelMass = mass / 4
		local peak = math.max(math.abs(throttle), math.abs(input))
		if not pedals and peak > 0 then
			local scale = math.min(math.sqrt(throttle ^ 2 + input ^ 2), 1) / peak
			throttle *= scale
			input *= scale
		end
		steer += math.clamp(input - steer, -3 * dt, 3 * dt)
		local angle = -steer * math.rad(math.clamp(13 * spec.turn, 23, 36)) / (1 + (speed / 63) ^ 2)
		local pressure = if pedals then math.abs(throttle) else 1
		config.MAX_SPEED = math.max(1, spec.top * limit * pressure)
		config.REVERSE_SPEED = math.max(1, reverseSpeed * limit * pressure)
		config.ACCELERATION = spec.acc * power
		local drive = Core.force(wheelMass, getDriveAcceleration(config, throttle, speed, dt))
		-- El freno sujeta el morro y las ruedas traseras pierden agarre lateral.
		-- Limitar la ayuda de giro a maniobras lentas y con ruedas apoyadas.
		local both = overlap or 0
		local slide = both * math.clamp((65 - math.abs(speed)) / 40, 0, 1)
		local yaw = chassis.AssemblyAngularVelocity:Dot(up)
		local turn = math.clamp(steer + yaw / 2.4, -1, 1) * slide
		local count = 0
		for _, w in wheels do
			local hit = if up.Y > 0.35
				then workspace:Raycast(frame * w.point, -up * (2 * travel + w.radius), params)
				else nil
			local force = Vector3.zero
			local offset = -travel
			local grounded = hit ~= nil
				and hit.Instance.Anchored
				and hit.Normal.Y > 0.35
				and hit.Normal:Dot(up) > 0.35
			if grounded then
				local normal = hit.Normal
				local velocity = chassis:GetVelocityAtPosition(hit.Position)
					- hit.Instance:GetVelocityAtPosition(hit.Position)
				offset = travel + w.radius - hit.Distance
				-- Leer el borde en la dirección de rodadura sin aplicar otra fuerza.
				-- Un apoyo más alto comprime el mismo muelle, también al retroceder.
				if
					math.abs(speed) < 65
					and (math.abs(speed) > 0.4 or math.abs(throttle) > 0.05)
					and normal.Y > 0.8
				then
					local forward = CFrame.fromAxisAngle(up, if w.front then angle else 0)
						:VectorToWorldSpace(frame.LookVector)
					local direction = if math.abs(speed) > 0.4 then math.sign(speed) else math.sign(throttle)
					local advance = math.min(0.65 * w.radius, 1.1)
					local edge = workspace:Raycast(
						frame * w.point + forward * (direction * advance),
						-up * hit.Distance,
						params
					)
					if edge and edge.Instance.Anchored and edge.Normal.Y > 0.8 then
						local rise = (edge.Position - hit.Position):Dot(normal)
						offset = math.min(travel, offset + Curb.lift(w.radius, advance, rise))
					end
				end
				local load = wheelMass
					* math.clamp(
						workspace.Gravity + stiffness * offset - damping * normal:Dot(velocity),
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
						surface.rolling,
						not w.grounded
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
				if both > 0 and load > 0 then
					local along = (frame.LookVector - normal * frame.LookVector:Dot(normal)).Unit
					local across = along:Cross(normal)
					local lateral = tire:Dot(across)
					if not w.front then
						lateral *= 1 - 0.88 * slide
					end
					-- Par opuesto en los dos ejes, sin girar el chasis directamente.
					local side = (if w.front then 1 else -1) * turn * 36 * power
					local braking = math.clamp(speed * 6, -95, 95) * both
					local push = if w.front then -1 else 1
					local traction = push * slide * math.min(42, config.ACCELERATION)
					tire = along * (tire:Dot(along) + wheelMass * (traction - braking))
						+ across * (lateral + wheelMass * side)
					local grip = load * surface.grip
					if tire.Magnitude > grip then
						tire = tire.Unit * grip
					end
				end
				force = normal * load + tire
				w.anchor.Position = frame:PointToObjectSpace(hit.Position)
				count += 1
			end
			w.grounded = grounded
			w.force.Force = force
			if w.joint then
				w.visual += (math.clamp(offset, -0.24, 0.24) - w.visual) * (1 - math.exp(-26 * dt))
				w.joint:SetAttribute("LabTravel", w.visual)
			end
		end
		-- Recortar solo el giro excesivo para conservar contravolante, balanceo e inercia en los saltos.
		local spin = chassis.AssemblyAngularVelocity
		local spinSpeed = spin.Magnitude
		local capped = 4.5
		local scraping = up.Y <= 0.35
			and workspace:Blockcast(frame + Vector3.yAxis, chassis.Size * 0.95, -Vector3.yAxis * 1.8, params)
		-- La caja del chasis tiene el morro plano: de punta se sostiene sola, cosa que un coche
		-- real no hace. Si queda de morro o de cola contra el suelo, dejar de frenar el giro,
		-- empujarlo hacia las ruedas y frenar el deslizamiento.
		local onEnd = math.abs(frame.LookVector.Y) > 0.7
		if scraping and scraping.Normal.Y > 0.35 and onEnd then
			local velocity = chassis.AssemblyLinearVelocity
			local tangent = velocity - scraping.Normal * velocity:Dot(scraping.Normal)
			chassis.AssemblyLinearVelocity = velocity - tangent * (1 - math.exp(-6 * dt))
			local axis = up:Cross(Vector3.yAxis)
			axis = if axis.Magnitude > 0.05 then axis.Unit else frame.RightVector
			if spin:Dot(axis) < 2.5 then
				chassis.AssemblyAngularVelocity = spin + axis * (7 * dt)
			end
		elseif scraping and scraping.Normal.Y > 0.35 then
			local velocity = chassis.AssemblyLinearVelocity
			local tangent = velocity - scraping.Normal * velocity:Dot(scraping.Normal)
			chassis.AssemblyLinearVelocity = velocity - tangent * (1 - math.exp(-2.8 * dt))
			chassis.AssemblyAngularVelocity = spin * math.exp(-3.6 * dt)
		elseif spinSpeed > capped then
			local excess = (spinSpeed - capped) * (1 - math.exp(-10 * dt))
			chassis.AssemblyAngularVelocity = spin * (1 - excess / spinSpeed)
		end
		if count >= 2 then
			airTime = 0
		elseif count == 0 then
			airTime += dt
			if up.Y > 0.35 then
				local assist = 0.3 * (1 - math.clamp((airTime - 0.45) / 0.55, 0, 1))
				lift.Force = Vector3.yAxis * (mass * workspace.Gravity * assist)
			end
		end
		return count
	end
	local function destroy()
		center:Destroy()
		for _, w in wheels do
			w.anchor:Destroy()
			if w.joint and w.joint.Parent then
				w.joint:SetAttribute("LabTravel", nil)
			end
		end
	end
	return step, destroy
end
return { new = new }
