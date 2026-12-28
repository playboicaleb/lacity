--!strict
-- The Guest · Prólogo (VERSIÓN DE PRUEBA). La misión de verdad (llegada a LaCity en barco) aún
-- no existe; esta solo pone una marca a unos pasos y la completa al llegar, para comprobar que el
-- sistema de misiones funciona: empezar, salir, completar, premio y repetir.

local DISTANCIA = 120 -- studs hacia delante desde donde empiezas
local RADIO = 14 -- llegar a menos de esto completa la misión

local Prologo = {}

local function suelo(pos: Vector3, ignorar: { Instance }): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignorar
	local hit = workspace:Raycast(pos + Vector3.new(0, 400, 0), Vector3.new(0, -900, 0), params)
	return if hit then hit.Position else pos
end

function Prologo.iniciar(ctx: any): () -> ()
	local player: Player = ctx.player
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		ctx.salir("Necesitas estar en el juego para empezar")
		return function() end
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.1 then
		look = Vector3.new(0, 0, -1)
	end
	local ignorar: { Instance } = {}
	for _, p in game:GetService("Players"):GetPlayers() do
		if p.Character then
			table.insert(ignorar, p.Character)
		end
	end
	local destino = suelo(root.Position + look.Unit * DISTANCIA, ignorar)
	ctx.objetivo("Ve a la marca verde", destino)

	local vivo = true
	task.spawn(function()
		while vivo do
			task.wait(0.25)
			local c = player.Character
			local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
			if vivo and r then
				local d = (r.Position - destino) * Vector3.new(1, 0, 1)
				if d.Magnitude < RADIO and math.abs(r.Position.Y - destino.Y) < 30 then
					vivo = false
					ctx.completar()
				end
			end
		end
	end)
	return function()
		vivo = false
	end
end

return Prologo
