-- Cabina medida y pintura de los coches del catálogo (Chiron V001, Urus V003).
do
	local services = game:GetService("ServerScriptService").Server.Services
	local CarSkins = require(services.CarSkins)
	local VehicleService = require(services.VehicleService)
	CarSkins.load()
	for _, key in { "V001", "V003" } do
		local skin = CarSkins.wait(key, 40)
		print("[Cabina]", key, "skin", skin ~= nil)
		if skin then
			print("  rueda", skin.wheelRadius, "asiento", skin.seat.Position, "suelo", skin.floor)
			local ok, car = pcall(VehicleService.makeCar, key, CFrame.new(0, 500, 0))
			print("  makeCar", ok, if ok then "" else car)
			if ok and car then
				local seat = car:FindFirstChild("DriveSeat", true)
				print(
					"  CabinFloor",
					seat and seat:GetAttribute("CabinFloor"),
					"GripCenter",
					seat and seat:GetAttribute("GripCenter")
				)
				for _, d in car:GetDescendants() do
					if d:IsA("MeshPart") and (d:GetAttribute("Finish") == "p" or d.Name:match("^Logo")) then
						local sa = d:FindFirstChildWhichIsA("SurfaceAppearance")
						print(
							"  pintura",
							d.Name,
							d:GetAttribute("Finish"),
							"Color",
							d.Color,
							"SA",
							sa ~= nil,
							sa and sa.Color,
							sa and sa.AlphaMode
						)
					end
				end
				local count = { LampF = 0, LampR = 0, Logo = 0 }
				for _, d in car:GetDescendants() do
					local role = d:IsA("MeshPart") and d.Name:match("^(%a+)_%d+$")
					if role and count[role] then
						count[role] += 1
					end
				end
				print("  faros", count.LampF, "pilotos", count.LampR, "sitios de logo", count.Logo)
				car:Destroy()
			end
		end
	end
end
-- El Guest: probar en el servidor guardado sin depender de un cliente ni de la cámara.
do
	local ocean = require(game:GetService("ReplicatedStorage").Shared.Physics.Ocean)
	local t = workspace:GetServerTimeNow()
	local surface = require(game:GetService("ReplicatedStorage").Shared.Physics.SeaSurface)
	for _, z in { -800, 800 } do
		local sx, sy, sz = surface.displace(-3200, z, t, 0)
		assert(sx == 0 and sy == 0 and sz == 0)
		local _, crest = surface.displace(-3200, z, t, 1)
		assert(crest > 0 and crest < 8, "Oleaje fuera de rango")
	end
	print("[LaCity] Playa OK a ambos lados de la ciudad")
	local dx, y, dz = ocean.displace(-3200, 800, t, 1)
	assert(math.abs(ocean.height(-3200 + dx, 800 + dz, t, 1) - y) < 0.001)
	local ok, reason = pcall(function()
		local mesh = assert(game:GetService("AssetService"):CreateEditableMesh(), "Sin memoria")
		mesh:AddVertex(Vector3.zero)
		mesh:Destroy()
	end)
	print("[El Guest] Altura OK, EditableMesh en servidor", ok, reason)
	-- Ondas finas: mismo camino que OceanController.ripples, sin cámara.
	local Assets = game:GetService("AssetService")
	local Ripples = require(game:GetService("ReplicatedStorage").Shared.Physics.Ripples)
	local ok2, reason2 = pcall(function()
		local c0 = os.clock()
		local tables = Ripples.tables()
		local frame = Ripples.frame(tables, 0)
		local ms = (os.clock() - c0) * 1000
		local size = Vector2.new(Ripples.SIZE, Ripples.SIZE)
		local normal = assert(Assets:CreateEditableImage({ Size = size }), "Sin memoria imagen")
		normal:WritePixelsBuffer(Vector2.zero, size, frame)
		local color = assert(Assets:CreateEditableImage({ Size = size }), "Sin memoria imagen")
		color:DrawRectangle(Vector2.zero, size, Color3.new(1, 1, 1), 1, Enum.ImageCombineType.Overwrite)
		local mesh = assert(Assets:CreateEditableMesh(), "Sin memoria malla")
		local ids, uvs = {}, {}
		for _, v in { Vector3.new(0, 0, 0), Vector3.new(8, 1, 0), Vector3.new(0, -1, 8) } do
			table.insert(ids, mesh:AddVertex(v))
			table.insert(uvs, mesh:AddUV(Vector2.new(v.X / 8, v.Z / 8)))
		end
		local f = mesh:AddTriangle(ids[1], ids[2], ids[3])
		mesh:SetFaceUVs(f, uvs)
		-- selene: allow(undefined_variable)
		local part = Assets:CreateMeshPartAsync(Content.fromObject(mesh))
		-- selene: allow(undefined_variable)
		local sa = Assets:CreateSurfaceAppearanceAsync({
			ColorMap = Content.fromObject(color),
			NormalMap = Content.fromObject(normal),
		})
		sa.AlphaMode = Enum.AlphaMode.Overlay
		sa.Parent = part
		part.Parent = workspace
		local c1 = os.clock()
		normal:WritePixelsBuffer(Vector2.zero, size, Ripples.frame(tables, 1))
		print(
			("[El Guest] Ondas finas: tablas+fotograma %.0f ms, otro fotograma %.0f ms"):format(
				ms,
				(os.clock() - c1) * 1000
			)
		)
		part:Destroy()
	end)
	print("[El Guest] SurfaceAppearance con EditableImage", ok2, reason2)
end

-- Avatar R15 estándar (AvatarService): medidas para calibrar las cabinas de los coches.
do
	local desc = Instance.new("HumanoidDescription")
	local ok, rig = pcall(function()
		return game:GetService("Players"):CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if ok and rig then
		rig.Parent = workspace
		local head = rig:FindFirstChild("Head") :: BasePart
		local lower = rig:FindFirstChild("LowerTorso") :: BasePart
		local foot = rig:FindFirstChild("LeftFoot") :: BasePart
		local top = head.Position.Y + head.Size.Y / 2
		local hip = lower.Position.Y - lower.Size.Y / 2
		local ground = foot.Position.Y - foot.Size.Y / 2
		print(
			("[Avatar R15] altura %.2f · cadera→coronilla %.2f · ojos sobre cadera %.2f"):format(
				top - ground,
				top - hip,
				head.Position.Y + 0.15 - hip
			)
		)
		local avatar = require(game:GetService("ServerScriptService").Server.Services.AvatarService)
		local custom = Instance.new("HumanoidDescription")
		custom.Head, custom.Torso, custom.LeftArm, custom.RightArm, custom.LeftLeg, custom.RightLeg =
			1, 2, 3, 4, 5, 6
		custom.Face, custom.Shirt, custom.Pants = 7, 8, 9
		assert(avatar.standardize(custom))
		assert(
			custom.Head + custom.Torso + custom.LeftArm + custom.RightArm + custom.LeftLeg + custom.RightLeg
				== 0
		)
		assert(custom.Face == 7 and custom.Shirt == 8 and custom.Pants == 9)
		assert(not avatar.standardize(custom))
		custom:Destroy()
		desc.HeightScale, desc.WidthScale, desc.HeadScale = 0.9, 0.8, 0.95
		local small = game:GetService("Players")
			:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
		small.Parent = workspace
		local h = small:FindFirstChildOfClass("Humanoid")
		assert(small.UpperTorso.Size ~= rig.UpperTorso.Size)
		-- La descripción nueva también puede traer proporciones distintas de las de LaCity.
		avatar.normalize(rig.Humanoid)
		avatar.normalize(h)
		-- Roblox actualiza las dimensiones físicas después de aplicar la descripción.
		task.wait(0.5)
		print(
			"[Avatar R15] escalas",
			h.BodyWidthScale.Value,
			h.BodyHeightScale.Value,
			h.HipHeight,
			rig.Humanoid.HipHeight
		)
		for _, part in rig:GetChildren() do
			if part:IsA("BasePart") then
				assert(
					(small[part.Name].Size - part.Size).Magnitude < 0.001,
					part.Name .. " " .. tostring(small[part.Name].Size) .. " vs " .. tostring(part.Size)
				)
			end
		end
		assert(math.abs(h.HipHeight - rig.Humanoid.HipHeight) < 0.001)
		small:Destroy()
		print("[Avatar R15] Medidas uniformes y vestuario conservado OK")
		rig:Destroy()
	else
		print("[Avatar R15] no se pudo crear", rig)
	end
end
-- Taller AC: los coches de Cars.WORKSHOP_ASSETS (Gallardo LC04, medidas reales) entran en el menú y se generan.
do
	local Cars = require(game:GetService("ReplicatedStorage").Shared.Config.Cars)
	local services = game:GetService("ServerScriptService").Server.Services
	local CarSkins = require(services.CarSkins)
	local VehicleService = require(services.VehicleService)
	CarSkins.load() -- en la sesión de análisis los Script del servidor no arrancan solos
	for key in Cars.WORKSHOP_ASSETS do
		local skin = CarSkins.wait(key, 30)
		print(
			("[Taller AC] %s skin=%s menu=%s"):format(
				key,
				tostring(skin ~= nil),
				tostring(table.find(Cars.MENU, key) ~= nil)
			)
		)
		if skin then
			print("  tamaño", skin.size, "rueda", skin.wheelRadius, "asiento", skin.seat.Position)
			local ok, car = pcall(VehicleService.makeCar, key, CFrame.new(0, 400, 0))
			print("  makeCar", ok, ok and car and #car:GetDescendants() or car)
			local eye = ok and car and car:FindFirstChild("DriverEye", true)
			if eye then
				print("  ojos sobre el asiento", eye.Position)
			end
			if ok and car then
				local painted = 0
				for _, d in car:GetDescendants() do
					if d:GetAttribute("Finish") == "p" then
						painted += 1
					end
				end
				print("  piezas de pintura (teñibles)", painted)
				local body = car:FindFirstChild("Body", true)
				local p = body and body:FindFirstChild("Body_1", true)
				if p and p:IsA("MeshPart") then
					local sa = p:FindFirstChildWhichIsA("SurfaceAppearance")
					print(
						"  Body_1 color",
						p.Color,
						"SA",
						sa ~= nil,
						"acabado",
						p:GetAttribute("Finish"),
						sa and sa.Color
					)
				end
				local glass = 0
				for _, d in car:GetDescendants() do
					if d:IsA("MeshPart") and d:GetAttribute("Finish") == "g" and d.Transparency > 0.5 then
						glass += 1
					end
				end
				print("  cristales transparentes", glass)
				car:Destroy()
			end
		end
	end
end
-- Prueba de servidor sin clientes ni publicación. Misma geometría y mismo solver que el laboratorio.
do
	local services = game:GetService("ServerScriptService").Server.Services
	local shared = game:GetService("ReplicatedStorage").Shared
	local lab = require(services.PhysicsLab)
	local track = lab.build(Enum.Material.Asphalt)
	local ok, err = pcall(function()
		local cars = require(shared.Config.Cars)
		local service = require(services.VehicleService)
		assert(#cars.MENU > 0)
		for _, id in cars.MENU do
			local cf = CFrame.new(0, 2201.5, 730)
			for _, engine in { "raycer", "open-tire" } do
				local car = service.makeCar(id, cf, nil, engine)
				car.Parent = track
				local p = car.PrimaryPart
				assert(car:GetAttribute("PhysicsEngine") == engine)
				assert(not p:FindFirstChild("Move") and not p:FindFirstChild("Upright"))
				local step, cleanup = require(shared.Physics.Raycer).new(p, cars.MODELS[id], nil)
				local count = step(1 / 60, 1, 0, 1, 1)
				print("[PhysicsLab] contactos", engine, id, count, p.AssemblyMass)
				assert(count == 4, "faltan contactos")
				for _, name in { "FL", "FR", "RL", "RR" } do
					assert(p["Suspension" .. name].VectorForce.Force.Y > 0)
				end
				-- Ambos sentidos: el centro de rueda aún está fuera de la acera.
				local curb = require(shared.Physics.Curb)
				local clear = p:GetAttribute("RideClearance")
				assert(clear > curb.height)
				local function place(cf)
					car:PivotTo(cf * p.CFrame:ToObjectSpace(car:GetPivot()))
				end
				local height = 2200 + p.Size.Y / 2 + clear
				place(CFrame.new(-32, height, 730))
				step(1 / 60, 0, 0, 1, 1)
				local engines = require(services.VehicleEngines)
				for _, name in { "FL", "FR", "RL", "RR" } do
					local hub = p["Wheel" .. name]
					local errorY = p.Size.Y / 2 + clear + hub.C0.Y - hub:GetAttribute("Radius")
					print("[Rueda]", id, engine, name, errorY)
					assert(math.abs(errorY) < 0.15, "desfase de rueda " .. id)
					assert(p["Parking" .. name].CanCollide)
				end
				engines.setParked(p, false)
				for i = 1, 20 do
					step(1 / 60, 0, 0, 1, 1)
				end
				for _, name in { "FL", "FR", "RL", "RR" } do
					assert(not p["Parking" .. name].CanCollide)
					assert(math.abs(p["Wheel" .. name]:GetAttribute("LabTravel")) < 0.01)
				end
				if engine == "open-tire" then
					for _, direction in { 1, -1, 0 } do
						for _ = 1, 42 do
							assert(step(1 / 60, 0, direction, 1, 1, true, 1) == 4)
						end
						local front = p.SuspensionFL.VectorForce.Force:Dot(p.CFrame.RightVector)
						local rear = p.SuspensionRL.VectorForce.Force:Dot(p.CFrame.RightVector)
						print("[Pedales]", id, direction, front, rear)
						if direction == 0 then
							assert(math.abs(front - rear) < 0.1, "gira sin dirección")
						else
							assert(front * direction > 0 and rear * direction < 0, "giro con ambos gatillos")
						end
					end
					step(1 / 60, 0, 0, 1, 1, true, 0)
				end
				local rest = p.SuspensionFL.VectorForce.Force.Y
				-- Misma perturbación vertical durante un paso largo: la variación de velocidad
				-- no debe invertir el movimiento por usar la fuerza de un paso corto.
				p.AssemblyLinearVelocity = Vector3.new(0, -4, 0)
				for _, hz in { 60, 30, 20, 15, 10 } do
					step(1 / hz, 0, 0, 1, 1)
					local dv = (p.SuspensionFL.VectorForce.Force.Y - rest) * 4 / p.AssemblyMass / hz
					assert(dv > 0 and dv < 2.1, "amortiguación inestable " .. id .. " " .. hz .. " " .. dv)
				end
				p.AssemblyLinearVelocity = Vector3.zero
				print("[Suspensión]", id, engine, "60 a 10 Hz OK")
				for _, direction in { 1, -1 } do
					local name = if direction == 1 then "FL" else "RL"
					local mount = p["Wheel" .. name]
					local z = 670 + direction * 4.45 - mount.C0.Position.Z
					place(CFrame.new(-32, height, z))
					assert(
						p.Position.Y - p.Size.Y / 2 > track.Sidewalk.Position.Y + track.Sidewalk.Size.Y / 2
					)
					assert(step(1 / 60, direction, 0, 1, 1) == 4)
					local load = p["Suspension" .. name].VectorForce.Force.Y
					assert(load > rest * 1.1, "sin apoyo anticipado " .. id .. " " .. name)
				end
				print("[Bordillo] dos sentidos", engine, id)
				car:PivotTo(car:GetPivot() + Vector3.yAxis * 20)
				assert(step(1 / 30, 0, 1, 1, 1, true, 1) == 0)
				for _, name in { "FL", "FR", "RL", "RR" } do
					assert(p["Suspension" .. name].VectorForce.Force == Vector3.zero)
				end
				assert(p.AirAssist.VectorForce.Force.Y > 0)
				for _ = 1, 36 do
					step(1 / 30, 1, 0, 1, 1)
				end
				assert(p.AirAssist.VectorForce.Force == Vector3.zero, "asistencia permanente")
				p.AssemblyAngularVelocity = Vector3.yAxis * 15
				step(1 / 30, 1, 0, 1, 1)
				assert(p.AssemblyAngularVelocity.Magnitude < 15)
				p.AssemblyAngularVelocity = Vector3.yAxis
				step(1 / 30, 1, 0, 1, 1)
				assert(p.AssemblyAngularVelocity == Vector3.yAxis, "frenó un giro normal")
				place(CFrame.new(0, 2200 + p.Size.Y / 2 + 0.18, 730) * CFrame.Angles(0, 0, math.pi))
				p.AssemblyLinearVelocity = Vector3.zAxis * 50
				for _ = 1, 60 do
					assert(step(1 / 60, 1, 0.5, 1, 1) == 0)
				end
				assert(p.AssemblyLinearVelocity.Magnitude < 5, "el techo sigue deslizándose")
				cleanup()
				assert(not p:FindFirstChild("SuspensionFL"))
				car:Destroy()
			end
		end
		local owner = { UserId = 100 }
		local street = service.makeCar(cars.MENU[1], CFrame.new(0, 2202, 730), owner)
		assert(street:GetAttribute("PhysicsEngine") == "open-tire")
		street.Parent = track
		local chassis = street.PrimaryPart
		assert(chassis.CustomPhysicalProperties.Friction > 0)
		for _, name in { "Drive", "Move", "Upright" } do
			assert(not chassis:FindFirstChild(name))
		end
		street:Destroy()
		print("[PhysicsLab] motor urbano, vuelo y limpieza OK")
		local rig = game:GetService("Players"):CreateHumanoidModelFromDescriptionAsync(
			Instance.new("HumanoidDescription"),
			Enum.HumanoidRigType.R15
		)
		rig:PivotTo(CFrame.new(15, 2205, 730))
		rig.Parent = track
		local recovery = require(services.VehicleRecovery)
		local own = {
			UserId = 100,
			Character = rig,
			GetAttribute = function()
				return nil
			end,
		}
		local testCar = service.makeCar(cars.MENU[1], CFrame.new(0, 2201, 730), own)
		testCar.Parent = track
		local state = { car = testCar, stuck = false }
		assert(testCar:GetAttribute("PhysicsEngine") == "open-tire")
		print("[Ciudad] Open-Tire OK")
		assert(not recovery.eligible(own, state), "aparcado")
		state.stuck = true
		assert(not recovery.eligible(own, state), "falso atasco")
		local wall = Instance.new("Part")
		wall.Anchored = true
		wall.Size = Vector3.new(16, 5, 1)
		wall.CFrame = testCar.PrimaryPart.CFrame * CFrame.new(0, 0, -testCar.PrimaryPart.Size.Z / 2 - 0.65)
		wall.Parent = track
		assert(recovery.eligible(own, state), "atasco con pared")
		state.stuck = false
		assert(not recovery.eligible(own, state), "aparcado junto a pared")
		wall:Destroy()
		testCar:PivotTo(testCar:GetPivot() * CFrame.Angles(0, 0, math.pi))
		assert(recovery.eligible(own, state), "volcado")
		own.UserId = 101
		assert(not recovery.eligible(own, state), "otro propietario")
		own.UserId = 100
		local cf = recovery.destination(testCar, rig)
		assert(cf and cf.UpVector.Y > 0.99, "sin destino libre")
		testCar:PivotTo(cf)
		assert(not recovery.eligible(own, state), "ya enderezado")
		testCar:Destroy()
		print("[Recuperación] aparcado, pared, propietario, vuelco y destino OK")
		local original = #rig:GetDescendants()
		local body = require(services.R15Body).new(rig, true)
		local before = #rig:GetDescendants()
		local box = Instance.new("Part")
		box.Name = "LabBox"
		box.Size = Vector3.new(3, 3, 3)
		box.Parent = track
		local root = rig.HumanoidRootPart
		box.Position = root.Position - Vector3.new(0.2, 4, 0)
		assert(not body.impact(box, Vector3.new(20, 90, 0)))
		box.Position = root.Position - Vector3.new(2, 0, 0)
		assert(not body.impact(box, Vector3.new(0, 90, 0)))
		assert(not body.impact(box, Vector3.new(10, 0, 0)))
		assert(not rig:GetAttribute("R15Fallen"))
		assert(body.impact(box, Vector3.new(90, 0, 0)))
		assert(not body.fall(1))
		assert(before == #rig:GetDescendants())
		box:Destroy()
		local disabled = 0
		for _, joint in rig:GetDescendants() do
			if (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) and not joint.Enabled then
				disabled += 1
			end
		end
		print("[PhysicsLab] articulaciones", disabled)
		assert(disabled >= 12 and rig.Humanoid.PlatformStand)
		body.recover()
		assert(
			not rig.Humanoid.PlatformStand
				and not rig:GetAttribute("R15Fallen")
				and before == #rig:GetDescendants()
		)
		body.destroy()
		assert(#rig:GetDescendants() == original)
		print("[PhysicsLab] caja, impacto lateral y limpieza R15 OK")
		local city = require(services.CityRagdoll)
		local function sample(y, down)
			rig:PivotTo(CFrame.new(15, 2200 + y, 730))
			root.AssemblyLinearVelocity = Vector3.new(0, -down, 0)
			city.step(own)
		end
		sample(9, 0)
		sample(3, 50)
		assert(not rig:GetAttribute("R15Fallen"))
		sample(32, 0)
		sample(3, 96)
		print("[Ciudad] aterrizaje R15", root.AssemblyLinearVelocity.Y, rig:GetAttribute("R15Fallen"))
		assert(rig:GetAttribute("R15Fallen"))
		city.release(rig)
		assert(not rig:GetAttribute("R15Fallen") and #rig:GetDescendants() == original)
		root.AssemblyLinearVelocity = Vector3.zero
		local collision = service.makeCar(cars.MENU[1], CFrame.new(15, 2203, 780))
		collision.Parent = track
		local bumper = collision.PrimaryPart
		local driver = { Parent = collision }
		city.hit(own, bumper, driver, Vector3.new(0, 0, -80), 200)
		assert(not rig:GetAttribute("R15Fallen"))
		collision:PivotTo(CFrame.new(root.Position + Vector3.zAxis * (bumper.Size.Z / 2 + 0.3)))
		local hit, launch, applied = city.hit(own, bumper, driver, Vector3.new(0, 0, -80), 200)
		assert(hit and rig:GetAttribute("R15Fallen"), "atropello urbano")
		local run = game:GetService("RunService")
		print("[Atropello] impulso por masa, conjuntos y simulación", launch, applied, run:IsRunning())
		assert(applied > 0 and launch.Y > 32 and launch.Z < -20, "impulso R15")
		assert(not city.hit(own, bumper, driver, Vector3.new(0, 0, -80), 200), "doble impulso")
		if run:IsRunning() then
			task.wait()
			local launched = root.AssemblyLinearVelocity
			print("[Atropello] velocidad tras integrar", launched)
			assert(launched.Y > 0 and launched.Z < 0, "trayectoria R15")
		end
		city.release(rig)
		collision:Destroy()
		print("[Ciudad] impacto validado y recuperación OK")
		local water = require(services.VehicleWater)
		local pool = CFrame.new(128, -20, 732)
		local poolSize = Vector3.new(32, 40, 32)
		workspace.Terrain:FillBlock(pool, poolSize, Enum.Material.Water)
		task.wait()
		local wet = service.makeCar(cars.MENU[1], pool + Vector3.yAxis * 25)
		wet.Parent = track
		local hull = wet.PrimaryPart
		assert(not water.submerged(hull), "se inundó encima del agua")
		wet:PivotTo(CFrame.new(128, -1, 732) * hull.CFrame:ToObjectSpace(wet:GetPivot()))
		assert(water.submerged(hull), "el sensor no detectó Terrain.Water")
		local wetStep, cleanWet = require(shared.Physics.Raycer).new(hull, cars.MODELS[cars.MENU[1]], nil)
		assert(wetStep(1 / 60, 1, 0, 1, 1) == 0, "las ruedas se apoyaron en agua")
		cleanWet()
		if run:IsRunning() then
			hull.AssemblyLinearVelocity = Vector3.zAxis * 25
			task.wait(0.6)
			assert(wet:GetAttribute("Flooded"), "no se apagó el coche inundado")
			assert(hull.Position.Y < -4 and math.abs(hull.AssemblyLinearVelocity.Z) < 10)
		else
			local probe = Instance.new("Model")
			probe.Parent = track
			local testHull = Instance.new("Part")
			testHull.CFrame = hull.CFrame
			testHull.Parent = probe
			local notified = 0
			local updateWater = water.watch(probe, testHull, function()
				notified += 1
			end)
			testHull.AssemblyLinearVelocity = Vector3.zAxis * 25
			updateWater(0.1)
			updateWater(0.1)
			assert(notified == 1 and probe:GetAttribute("Flooded"))
			local force = testHull.WaterDrag.VectorForce.Force
			assert(force.Y < 0 and force.Z < 0, "faltó fuerza de hundimiento o arrastre")
			probe:Destroy()
		end
		wet:Destroy()
		workspace.Terrain:FillBlock(pool, poolSize, Enum.Material.Air)
		print("[PhysicsLab] detección de agua y ruedas sin apoyo OK")
		if run:IsRunning() then
			-- Piloto R15 sin cliente. Acotar la espera incluso si no hay pasos físicos.
			local id = cars.MENU[1]
			for _, engine in { "raycer", "open-tire" } do
				local car = service.makeCar(id, CFrame.new(0, 2201.5, 730), nil, engine)
				car.Parent = track
				local p = car.PrimaryPart
				local seat = car.DriveSeat
				local h = rig.Humanoid
				seat:Sit(h)
				task.wait(0.15)
				local step, cleanup = require(shared.Physics.Raycer).new(p, cars.MODELS[id], rig)
				local frames, elapsed, peak = 0, 0, 0
				local start = p.Position
				local connection = run.PreSimulation:Connect(function(dt)
					frames += 1
					elapsed += dt
					local v = -p.AssemblyLinearVelocity.Z
					peak = math.max(peak, v)
					step(dt, if elapsed < 1.2 then 1 elseif v > 3 then -1 else 0, 0, 1, 1)
				end)
				task.wait(2.2)
				connection:Disconnect()
				cleanup()
				print(
					"[PhysicsLab] piloto",
					engine,
					seat.Occupant == h,
					frames,
					elapsed,
					start.Z - p.Position.Z,
					peak,
					-p.AssemblyLinearVelocity.Z,
					p.CFrame.UpVector.Y
				)
				h.Sit = false
				task.wait(0.1)
				car:Destroy()
				rig:PivotTo(CFrame.new(15, 2205, 730))
				rig.HumanoidRootPart.AssemblyLinearVelocity = Vector3.zero
			end
		else
			print("[PhysicsLab] sin simulación continua")
		end
		-- Peticiones reales con dobles de Player y RemoteEvent. Sin cliente ni red.
		track.Parent = nil
		rig.Parent = workspace
		rig:PivotTo(CFrame.new(0, 45, 0))
		local last = {}
		local replies = {}
		local dispatch = lab.makeHandler({
			FireClient = function(_, who, text)
				replies[who] = text
			end,
		}, last)
		local function fake(id)
			return {
				UserId = id,
				Character = rig,
				GetAttribute = function(self, k)
					return self[k]
				end,
				SetAttribute = function(self, k, v)
					self[k] = v
				end,
			}
		end
		local a, b = fake(1), fake(2)
		dispatch(a, "Entrar")
		assert(not a.InPhysicsLab and not workspace:FindFirstChild("PhysicsLab"))
		a.SkyDev = true
		b.SkyDev = true
		local function action(key)
			last[a] = nil
			dispatch(a, key)
		end
		action("Falso")
		assert(not a.InPhysicsLab)
		action("Entrar")
		assert(a.InPhysicsLab and a.LabEngine == "open-tire")
		dispatch(b, "Entrar")
		assert(not b.InPhysicsLab and replies[b] == "Pista ocupada")
		last[a] = os.clock()
		dispatch(a, "Motor")
		assert(a.LabEngine == "open-tire")
		action("Motor")
		assert(a.LabEngine == "raycer")
		action("Motor")
		assert(a.LabEngine == "open-tire")
		action("Personaje")
		assert(a.LabMotion)
		action("Caída")
		action("Impacto")
		action("Reiniciar")
		action("Ciudad")
		assert(not a.InPhysicsLab and not a.LabMotion and not workspace:FindFirstChild("PhysicsLab"))
		assert(math.abs(rig:GetPivot().Position.Y - 45) < 0.1)
		rig:Destroy()
		print("[PhysicsLab] acceso, cambios y limpieza OK")
	end)
	track:Destroy()
	print("[PhysicsLab] servidor", ok, err)
	assert(ok, err)
end
-- Taller del juego: qué alerones de la tienda puede cargar el juego y montaje sobre el Gallardo.
do
	local services = game:GetService("ServerScriptService").Server.Services
	local Taller = require(services.TallerService)
	local VehicleService = require(services.VehicleService)
	pcall(Taller.start)
	task.wait(12)
	local status = game:GetService("ReplicatedStorage"):FindFirstChild("TallerAddons")
	local okKeys = {}
	for _, a in require(game:GetService("ReplicatedStorage").Shared.Config.Addons) do
		local loaded = status and status:GetAttribute(a.key)
		print(("[Taller] alerón %s %d cargado=%s"):format(a.key, a.id, tostring(loaded)))
		if loaded then
			table.insert(okKeys, a.key)
		end
	end
	local ok, car = pcall(VehicleService.makeCar, "LC04", CFrame.new(0, 600, 0))
	if ok and car and okKeys[1] then
		car.Parent = workspace
		car:SetAttribute("AddonKey", okKeys[1])
		Taller.mount(car)
		local addon = car:FindFirstChild("Addon")
		local body = car:FindFirstChild("Body") :: Model
		if addon and body then
			local bcf, bsize = body:GetBoundingBox()
			local acf, asize = (addon :: Model):GetBoundingBox()
			print(
				"[Taller] montado",
				okKeys[1],
				"tamaño",
				asize,
				"posición en el coche",
				bcf:PointToObjectSpace(acf.Position),
				"coche",
				bsize
			)
		else
			print("[Taller] no se montó")
		end
		car:Destroy()
	end
end
-- El contrato de importación se prueba con puntos sintéticos, sin subir assets.
do
	local services = game:GetService("ServerScriptService").Server.Services
	local workshop = require(services.WorkshopBody)
	local rig = require(services.CabinRig)
	local sample = Instance.new("Model")
	sample.Name = "LC05"
	for key, position in
		{
			FL_1 = Vector3.new(-3, 1, -5.3),
			FR_1 = Vector3.new(3, 1, -5.3),
			RL_1 = Vector3.new(-3, 1, 5.3),
			RR_1 = Vector3.new(3, 1, 5.3),
			Steering_1 = Vector3.new(-1, 2, -1),
			Interior_1 = Vector3.new(0, 2, 0),
			Roof_1 = Vector3.new(0, 4, 0),
		}
	do
		local mesh = Instance.new("MeshPart")
		mesh.Name = key
		mesh.Position = position
		mesh.Parent = sample
	end
	local skin = assert(workshop.prepare(sample))
	assert(skin.model:GetAttribute("FourSeats") and skin.model.Wheels.FL and skin.seat.X < 0)
	local ch = Instance.new("Part")
	ch.Parent = sample
	local driver = Instance.new("VehicleSeat")
	driver.Parent = sample
	rig.fit(driver, 4)
	rig.hands(driver, Vector3.new(0, 1, -1))
	rig.passengers(sample, ch, driver, 4, 3.5, true)
	assert(sample.RearLeft and sample.RearRight and driver.LeftGrip and driver.RightGrip)
	sample:Destroy()
	skin.model:Destroy()
	print("[Taller 02] contrato de montaje y plazas OK")
end
do
	local damage = require(game:GetService("ReplicatedStorage").Shared.VehicleDamage)
	assert(damage.loss(140, 12) == 0 and damage.loss(10, 160) == 0)
	assert(damage.loss(47, 47) == 0 and damage.loss(48, 48) == 10)
	assert(damage.loss(85, 90) == 24 and damage.loss(135, 135) == 40)
	for _, row in
		{
			{ 100, 1, 1 },
			{ 70, 1, 1 },
			{ 69, 0.9, 1 },
			{ 40, 0.9, 1 },
			{ 39, 0.6, 0.75 },
			{ 16, 0.6, 0.75 },
			{
				15,
				0.3,
				0.35,
			},
			{
				0,
				0.3,
				0.35,
			},
		}
	do
		local p, v = damage.performance(row[1])
		assert(p == row[2] and v == row[3])
	end
	print("[Taller] impactos y potencia OK")
end
-- Comprobar selección, cambio circular y memoria por coche con el módulo del cliente.
do
	local Dial = require(game:GetService("ReplicatedStorage").Shared.RadioDial)
	local dial = Dial.new()
	local a, b = Instance.new("Model"), Instance.new("Model")
	local first = dial.enter(a)
	assert(Dial.stations[first] and dial.enter(a) == first)
	local last = #Dial.stations
	assert(dial.tune(1) == 1 and dial.step(-1) == last)
	assert(dial.step(-1) == last - 1 and dial.step(1) == last)
	assert(dial.step(1) == 1)
	local songs = Dial.stations[2].songs
	local function verify(list, distance)
		local order = Dial.schedule(list, 7321)
		local second = Dial.schedule(list, 7321)
		local seen = {}
		local different = false
		for i, song in ipairs(order) do
			if (i - 1) % #list == 0 then
				table.clear(seen)
			end
			assert(not seen[song.audio] and second[i] == song)
			seen[song.audio] = true
			if i > #list and song ~= order[i - #list] then
				different = true
			end
			for d = 1, distance - 1 do
				assert(order[(i - 1 + d) % #order + 1].artist ~= song.artist)
			end
			if #list == 6 and song.artist == "Tobu" then
				assert(i % 2 == 1)
			end
		end
		assert(different)
		print("Shuffle OK", #list, #order, distance)
	end
	verify(songs, 2)
	local nine = table.clone(songs)
	for i = 1, 9 - #songs do
		table.insert(nine, { artist = "Test" .. i, audio = "test" .. i, duration = 60, track = "Test" })
	end
	verify(nine, 3)
	-- Nunca la misma canción dos veces seguidas, tampoco entre rondas ni al dar la vuelta.
	local function noRepeats(list, label)
		for seed = 7320, 7330 do
			local order = Dial.schedule(list, seed)
			assert(#order == 128 * #list)
			for i, song in ipairs(order) do
				local nextSong = order[i % #order + 1]
				assert(#list == 1 or nextSong.audio ~= song.audio, label .. " repite en " .. i)
			end
		end
		print("Sin repetidas OK", label)
	end
	local function fake(artist, id)
		return { artist = artist, audio = id, duration = 60, track = id }
	end
	noRepeats({ fake("YC", "m"), fake("DV", "a"), fake("YC", "o") }, "Raspa 3")
	noRepeats({ fake("YC", "m"), fake("DV", "a"), fake("YC", "o"), fake("PB", "p") }, "Raspa 4")
	noRepeats({ fake("A", "1"), fake("B", "2") }, "dos")
	noRepeats({ fake("A", "1"), fake("A", "2") }, "dos mismo artista")
	noRepeats({ fake("A", "1"), fake("A", "2"), fake("A", "3"), fake("B", "4") }, "mayoría")
	noRepeats(songs, "Clasics")
	noRepeats(nine, "nueve")
	local trimmed = 0
	local t = 0
	for _, song in ipairs(Dial.schedule(songs, 7321)) do
		local start = song.startAt or 0
		if song.audio == "rbxassetid://71081898119547" then
			assert(start == 15 and song.track == "Alone" and song.artist == "")
			trimmed += 1
		end
		local length = song.duration - start
		for _, elapsed in { 0.001, length / 2, length - 0.001 } do
			local playing, pos = Dial.nowPlaying(2, t + elapsed)
			assert(playing == song and math.abs(pos - start - elapsed) < 0.0001)
		end
		t += length
	end
	assert(trimmed == 128)
	print("Intro OK", trimmed)
	local module = game:GetService("ReplicatedStorage").Shared.RadioDial
	-- Simular permiso concedido y retirado, sin reproducir audio.
	local raspa, late = Dial.stations[1], Dial.stations[5]
	local function has(station, id)
		for _, track in ipairs(station.songs) do
			if track.audio == "rbxassetid://" .. id then
				return true
			end
		end
		return false
	end
	assert(raspa.name == "RASPA FM" and #raspa.songs == 1)
	local astro = raspa.songs[1]
	assert(astro.audio == "rbxassetid://92041593562967")
	assert(late.name == "LATE NIGHT FM" and #late.songs == 3)
	assert(has(late, "92042216365018") and has(late, "102252479049299") and has(late, "75293005977932"))
	assert(not has(late, "75336577080091"))
	local house = Dial.stations[6]
	assert(house.name == "HOUSE FM" and has(house, "112573922001443"))
	noRepeats(late.songs, "Late Night FM")
	local measured, blocked = Dial.durationKey(astro.audio), Dial.statusKey(astro.audio)
	local previous, unavailable = module:GetAttribute(measured), module:GetAttribute(blocked)
	module:SetAttribute(blocked, nil)
	module:SetAttribute(measured, 100)
	Dial.rebuild()
	assert(Dial.nowPlaying(1, 101).track == "AstroBoy")
	module:SetAttribute(blocked, true)
	Dial.rebuild()
	assert(Dial.nowPlaying(1, 0) == nil)
	module:SetAttribute(measured, previous)
	module:SetAttribute(blocked, unavailable)
	Dial.rebuild()
	print("Raspa OK")
	local key = Dial.statusKey(songs[1].audio)
	module:SetAttribute(key, true)
	Dial.rebuild()
	for time = 0, 5000, 15 do
		assert(Dial.nowPlaying(2, time) ~= songs[1])
	end
	module:SetAttribute(key, nil)
	Dial.rebuild()
	local restored = false
	for time = 0, 2000, 15 do
		if Dial.nowPlaying(2, time) == songs[1] then
			restored = true
		end
	end
	assert(restored)
	print("Playlist OK", #songs)
	local rage, under = Dial.stations[3], Dial.stations[4]
	assert(rage.name == "RAGE" and #rage.songs == 1 and has(rage, "98336475569397"))
	if #rage.songs > 1 then
		noRepeats(rage.songs, "RAGE")
	end
	assert(under.name == "EL UNDER" and has(under, "93079809666405"))
	local song = rage.songs[1]
	-- RAGE puede quedarse con una sola canción (2026-12-20: se quitó una bloqueada)
	local otherKey = rage.songs[2] and Dial.statusKey(rage.songs[2].audio)
	local otherStatus = otherKey and module:GetAttribute(otherKey)
	if otherKey then
		module:SetAttribute(otherKey, true)
	end
	local keyRed, durationRed = Dial.statusKey(song.audio), Dial.durationKey(song.audio)
	local oldStatus, oldLength = module:GetAttribute(keyRed), module:GetAttribute(durationRed)
	module:SetAttribute(keyRed, true)
	Dial.rebuild()
	assert(Dial.nowPlaying(3, 1) == nil)
	dial.tune(3)
	assert(dial.enter(a) ~= 3)
	module:SetAttribute(durationRed, 100)
	module:SetAttribute(keyRed, nil)
	Dial.rebuild()
	local live, offset = Dial.nowPlaying(3, 213)
	assert(live.audio == song.audio and math.abs(offset - 213 % song.duration) < 0.001)
	module:SetAttribute(durationRed, nil)
	Dial.rebuild()
	local again, sameOffset = Dial.nowPlaying(3, 213)
	assert(again.audio == live.audio and sameOffset == offset)
	print("[Radio] Reloj estable sin medición del servidor")
	assert(dial.tune(3) == 3 and dial.enter(a) == 3)
	local counts = table.create(#Dial.stations, 0)
	for i = 1, 100 do
		local choice = dial.enter(if i % 2 == 1 then b else a)
		counts[choice] += 1
	end
	print("Selector OK", table.unpack(counts))
	module:SetAttribute(keyRed, oldStatus)
	module:SetAttribute(durationRed, oldLength)
	if otherKey then
		module:SetAttribute(otherKey, otherStatus)
	end
	Dial.rebuild()
	a:Destroy()
	b:Destroy()
end

-- Verificar acceso al audio en el universo de prueba sin reproducirlo.
for _, station in ipairs(require(game:GetService("ReplicatedStorage").Shared.RadioDial).stations) do
	local playable = 0
	for _, song in ipairs(station.songs) do
		local id = song.audio
		local radio = Instance.new("Sound")
		radio.SoundId = id
		radio.Parent = game:GetService("SoundService")
		local statusName = "Sin respuesta"
		local ok, err = pcall(function()
			game:GetService("ContentProvider"):PreloadAsync({ radio }, function(_, status)
				statusName = status.Name
			end)
		end)
		if ok and statusName == "Success" and radio.IsLoaded and radio.TimeLength > 0 then
			playable += 1
			print("[Radio]", station.name, song.track, id, statusName, radio.TimeLength)
		else
			warn("[Radio]", station.name, song.track, id, statusName, err or "sin duración disponible")
		end
		radio:Destroy()
	end
	print(("[Radio] %s: %d/%d pistas disponibles"):format(station.name, playable, #station.songs))
end

-- Comprobar que las imágenes que usa el cliente para montar el cielo sean accesibles.
do
	local content = game:GetService("ContentProvider")
	local assets = require(game:GetService("ReplicatedStorage").Shared.Sky.SkyConfig).Assets
	for _, id in { assets.SkyboxSide, assets.SkyboxUp, assets.SkyboxDown } do
		local decal = Instance.new("Decal")
		decal.Texture = id
		content:PreloadAsync({ decal }, function(_, status)
			print("[Skybox]", id, status.Name)
		end)
		decal:Destroy()
	end
end

-- Prueba: asfalto realista (estilos por tipo de calle, desgaste, variantes compartidas)
local _inv = { __IDS__ }
local MS = game:GetService("MaterialService")
local SSS = game.ServerScriptService.Server.Services
for _, d in MS:GetDescendants() do
	if d:IsA("MaterialVariant") and d.BaseMaterial == Enum.Material.Asphalt then
		print("VARIANTE", d.Name, d.StudsPerTile, d.MaterialPattern)
	end
end
require(SSS.LibraryService).load()
for _, d in MS:GetDescendants() do
	if d:IsA("MaterialVariant") and d.BaseMaterial == Enum.Material.Asphalt and not d.Name:find("LaCity") then
		print("PACK", d.Name, d.StudsPerTile, d.MaterialPattern)
	end
end
local t0 = os.clock()
require(SSS.MapService).build()
assert(workspace:GetAttribute("MapBuilt"))
require(SSS.MapService).start()
local terrain = workspace.Terrain
assert(
	math.abs(terrain.WaterReflectance - 0.48) < 0.001 and math.abs(terrain.WaterTransparency - 0.62) < 0.001
)
assert(terrain.WaterColor == Color3.fromRGB(23, 101, 99))
print("[Olas] Playa en Terrain OK")
print(("BUILD %.1f s"):format(os.clock() - t0))
-- Recorrer la ruta de dibujo completa en una muestra real de costa de Westside.
do
	local ocean = require(game.StarterPlayer.StarterPlayerScripts.Client.Controllers.OceanController)
	local surface = require(game.ReplicatedStorage.Shared.Physics.SeaSurface)
	local mesh = assert(game:GetService("AssetService"):CreateEditableMesh(), "EditableMesh no disponible")
	local part, draw = ocean.build(mesh)
	local size = math.round(math.sqrt(#mesh:GetVertices()))
	local radius = (size - 1) * 2
	local found = false
	for cross = 0, 1500, 48 do
		local cx = math.floor((-3800 + 2200 * 0.63 - cross * 0.7766) / 4) * 4 + 2
		local cz = math.floor((-2800 + 2200 * 0.7766 + cross * 0.63) / 4) * 4 + 2
		local c0 = os.clock()
		local field, far, land = surface.read(cx - radius, cz - radius, size, 35)
		local readMs = (os.clock() - c0) * 1000
		if field[(size + 1) / 2][(size + 1) / 2] == 1 then
			-- Costa continua: fuerza y distancia sin saltos grandes entre vecinos de agua.
			local jump, farJump, shallow = 0, 0, 0
			for i = 1, size - 1 do
				for j = 1, size do
					if field[i][j] >= 0 and field[i + 1][j] >= 0 then
						jump = math.max(jump, math.abs(field[i][j] - field[i + 1][j]))
						farJump = math.max(farJump, math.abs(far[i][j] - far[i + 1][j]))
					end
					if field[i][j] >= 0 and far[i][j] < 140 then
						shallow += 1
					end
				end
			end
			print(
				("[Olas] costa continua: lectura %.1f ms, salto fuerza %.2f, salto distancia %.1f studs, %d celdas someras"):format(
					readMs,
					jump,
					farJump,
					shallow
				)
			)
			assert(jump <= 0.34 and farJump <= 6, "Escalones en la costa")
			local look = Vector3.new(-0.7766, 0, 0.63).Unit
			local view = Vector3.new(cx, 6, cz) - look * 100
			local focus = ocean.focus(view, look)
			print("[Olas] avance desde la arena", (focus - view).Magnitude)
			assert((focus - view).Magnitude > 32, "La cámara no encuentra el mar")
			local high, opaque, foam = 0, 0, 0
			for i = 1, 5 do
				draw(cx, cz, field, far, 1797616000 + i)
				for _, id in mesh:GetVertices() do
					high = math.max(high, mesh:GetPosition(id).Y)
				end
				for _, id in mesh:GetColors() do
					if mesh:GetColorAlpha(id) > 0.5 then
						opaque += 1
						if mesh:GetColor(id).R > 0.78 then
							foam += 1
						end
					end
				end
			end
			print("[Olas] muestra", cx, cz, size, high, opaque, foam, part.Size, part.Parent)
			-- Espuma de orilla (CoastFoam) centrada en una celda de agua junto a la arena.
			local Coast = require(game.StarterPlayer.StarterPlayerScripts.Client.Controllers.CoastFoam)
			local half = (size - 1) / 2
			local sx, sz
			for i = 1, size do
				for j = 1, size do
					if not sx and far[i][j] > 0 and far[i][j] <= 4 then
						sx, sz = cx + (i - half - 1) * 4, cz + (j - half - 1) * 4
					end
				end
			end
			assert(sx, "Sin orilla en la muestra")
			local f2, far2, land2 = surface.read(sx - half * 4, sz - half * 4, size, 35)
			local strip = Coast.new(40)
			local lit, c1 = 0, os.clock()
			for k = 0, 39 do
				strip.draw(sx, sz, far2, land2, half, 1797616000 + k * 0.25)
				if workspace:FindFirstChild("CoastFoam") then
					lit += 1
				end
			end
			print(
				("[Costa] orilla %d,%d: espuma visible en %d de 40 fotogramas, %.2f ms por fotograma (incluye la 1.ª lectura de arena)"):format(
					sx,
					sz,
					lit,
					(os.clock() - c1) * 25
				)
			)
			assert(lit > 20 and f2, "La espuma de orilla no aparece")
			strip.destroy()
			assert(part.Parent == workspace and high > 0.5 and opaque > 0 and foam > 0)
			found = true
			break
		end
	end
	part:Destroy()
	mesh:Destroy()
	assert(found, "Sin mar en el perfil de costa")
end
task.wait()
-- Streaming y continuidad física del perfil de costa, sin confundir el agua con el suelo.
do
	print(
		"STREAM",
		workspace.StreamingEnabled,
		workspace.StreamingMinRadius,
		workspace.StreamingTargetRadius,
		workspace.StreamingIntegrityMode.Name
	)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local samples, sand, gaps, profiles = 0, 0, 0, 0
	for along = 400, 6400, 100 do
		local found = false
		for cross = -200, 700, 10 do
			local p =
				Vector3.new(-3800 + along * 0.63 - cross * 0.7766, 500, -2800 + along * 0.7766 + cross * 0.63)
			local hit = workspace:Raycast(p, Vector3.new(0, -900, 0), params)
			samples += 1
			if not hit then
				gaps += 1
			elseif hit.Material == Enum.Material.Sand and hit.Position.Y >= 0 then
				sand += 1
				found = true
			end
		end
		if found then
			profiles += 1
		end
		task.wait()
	end
	print("COSTA", samples, sand, gaps, profiles, MS:GetBaseMaterialOverride(Enum.Material.Sand))
end
local MapService = require(SSS.MapService)
local count, byLook, total = {}, {}, 0
for _, d in workspace:GetDescendants() do
	if d:IsA("BasePart") then
		assert(d.Name ~= "Manhole", "Queda una tapa de alcantarilla")
		assert(
			d.Name ~= "Detail" or d.Material ~= Enum.Material.DiamondPlate,
			"Queda una rejilla metálica en un cruce"
		)
		total += 1
		if d.Name == "Road" or d.Name == "Wear" then
			count[d.Name] = (count[d.Name] or 0) + 1
			local k = d.Name .. " " .. d.MaterialVariant .. " " .. tostring(d.Color)
			byLook[k] = (byLook[k] or 0) + 1
		end
	end
end
print("Calles sin tapas ni rejillas")
print("PIEZAS total", total, "Road", count.Road, "Wear", count.Wear)
for k, n in byLook do
	print("LOOK", n, k)
end
-- alturas medias por tipo de OSM (para calibrar COAST_Y)
local st = MapService.asphaltStats
if st then
	local Streets = nil
	local hist = {}
	for r, n in st.yN do
		local y = st.ySum[r] / n
		local b = math.floor(y / 10) * 10
		hist[b] = (hist[b] or 0) + 1
	end
	local keys = {}
	for b in hist do
		table.insert(keys, b)
	end
	table.sort(keys)
	for _, b in keys do
		print("ALTURA", b, hist[b])
	end
	local s = {}
	for _, v in st.styles do
		s[v] = (s[v] or 0) + 1
	end
	for k, v in s do
		print("ESTILO", k, v)
	end
	_ = Streets
end
-- un coche sigue apoyado: rayo sobre la calzada en 200 puntos (CanQuery de Road intacto)
local hits, n = 0, 0
local mesh = MapService.lastMesh
if mesh then
	for i = 1, #mesh.segs, math.max(1, #mesh.segs // 200) do
		local sg = mesh.segs[i]
		local x, z = (sg.a[1] + sg.b[1]) / 2, (sg.a[3] + sg.b[3]) / 2
		local y = (sg.a[2] + sg.b[2]) / 2
		local r = workspace:Raycast(Vector3.new(x, y + 10, z), Vector3.new(0, -20, 0))
		n += 1
		if r and r.Instance.Name == "Road" then
			hits += 1
		end
	end
end
print("RAYOS sobre Road", hits, "de", n)
local pilot = assert(workspace.City:FindFirstChild("Mirador"))
local parts = 0
for _, obj in pilot:GetDescendants() do
	if obj:IsA("BasePart") then
		parts += 1
	end
end
print("MIRADOR", parts)
assert(pilot:FindFirstChild("Balcón") and pilot:FindFirstChild("TAXI"))
assert(#pilot:GetChildren() > 50)
assert(not pilot:FindFirstChild("Zócalo"), "Quedan edificios activos")
for _, obj in workspace.City:GetDescendants() do
	assert(not obj:GetAttribute("TrafficLight"), "Semáforo activo")
end
print("T1 sin solares construidos ni semáforos")
local length, arms, samples = 0, 0, 0
for _, arm in MapService.lastMesh.arms do
	if arm.boulevard then
		arms += 1
		assert(arm.hw == 56 and arm.walkWidth == 16)
	end
end
for _, s in MapService.lastMesh.segs do
	if not s.boulevard then
		continue
	end
	assert(s.hwA == 56 and s.hwB == 56 and s.walkWidth == 16)
	length += s.s1 - s.s0
	local a, b = Vector3.new(unpack(s.a)), Vector3.new(unpack(s.b))
	local cf = CFrame.lookAt((a + b) / 2, b)
	for _, offset in { -64, -51.5, -36.5, -15.5, 15.5, 36.5, 51.5, 64 } do
		local hit =
			workspace:Raycast(cf.Position + cf.RightVector * offset + Vector3.yAxis * 4, -Vector3.yAxis * 9)
		local expected = if math.abs(offset) > 56 then "Sidewalk" else "Road"
		if not hit or hit.Instance.Name ~= expected then
			print("T1 desvío", offset, hit and hit.Instance.Name, cf.Position)
		else
			samples += 1
		end
	end
end
print("T1 longitud, bocas y muestras correctas", length, arms, samples)
assert(length > 0 and arms == 2 and samples > 0)
local Agile = require(game.ReplicatedStorage.Shared.Agile)
local forward = Vector3.new(0, 0, -1)
for _, hz in { 30, 60, 120 } do
	local state = Agile.new()
	state.fast = true
	local function advance(seconds, velocity, ground, seated)
		for _ = 1, math.round(seconds * hz) do
			Agile.step(state, 1 / hz, velocity, forward, ground, seated)
		end
	end
	advance(1, forward * 28, false, false)
	assert(state.speed == 28 and state.energy == 1)
	advance(18, forward * 28, true, false)
	assert(state.tired and state.energy == 0)
	advance(0.5, forward * 28, true, false)
	assert(state.speed == 14 and state.energy == 0)
	advance(3, Vector3.zero, true, false)
	assert(not state.tired and state.energy >= 0.35)
	advance(9, Vector3.zero, false, true)
	assert(state.energy > 0.999)
	state.locked = true
	advance(1, -forward * 28, true, false)
	assert(state.speed == 8)
	advance(1, Vector3.xAxis * 28, true, false)
	assert(state.speed == 13)
	print("Agil OK", hz)
end
local movement = require(game.ReplicatedStorage.Shared.Config.Movement)
local views, chase = movement.Views, movement.Chase
for _, mobile in { false, true } do
	for i, view in views do
		local extra = if mobile and i < 4 then chase.mobileExtra else 0
		local back = view.back + extra + (if i == 4 then 35 else chase.ahead)
		local rise = view.height + extra - (if i == 4 then 2.35 else chase.height)
		local distance = math.sqrt(back ^ 2 + rise ^ 2)
		if i == 1 then
			assert(math.abs(distance - (if mobile then 30.055 else 28.893)) < 0.002)
		end
		print("Vista", view.name, mobile, distance, view.fov + (if mobile then 5 else 0))
	end
end
print("FIN")
-- estudio automotriz 2026-12-19
