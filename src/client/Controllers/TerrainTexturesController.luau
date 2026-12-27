--!strict
-- Texturas propias del terreno (arena, orilla mojada, césped, pradera, tierra) en el CLIENTE.
-- El servidor las carga en runtime (LibraryService, modelo de Studio con TexturePack) y pone los
-- overrides de MaterialService. A veces, en el iPhone, el terreno se dibujaba antes de que llegaran
-- las imágenes y se quedaba blanco hasta volver a entrar (Caleb, 2026-12-27). Aquí se precargan las
-- variantes y se vuelve a aplicar cada override para que el terreno se redibuje con la textura.

local ContentProvider = game:GetService("ContentProvider")
local MaterialService = game:GetService("MaterialService")

-- overrides del terreno de Config/Models (el último modelo de materiales manda, como en el servidor)
local Models = require(game:GetService("ReplicatedStorage").Shared.Config.Models) :: any
local TERRAIN = { Sand = true, Mud = true, Grass = true, LeafyGrass = true, Ground = true }
local OVERRIDES: { [Enum.Material]: string } = {}
for _, entry in Models do
	if entry.kind == "materials" then
		for material, name in entry.overrides or {} do
			if TERRAIN[material] then
				OVERRIDES[(Enum.Material :: any)[material]] = name
			end
		end
	end
end
local COUNT = 0
for _ in OVERRIDES do
	COUNT += 1
end

local Controller = {}

-- quita y vuelve a poner el override: obliga al terreno a recoger la textura ya descargada
local function reapply()
	for material, name in OVERRIDES do
		if MaterialService:FindFirstChild(name) then
			local current = MaterialService:GetBaseMaterialOverride(material)
			local target = if current ~= "" then current else name
			pcall(function()
				MaterialService:SetBaseMaterialOverride(material, "")
			end)
			task.wait()
			pcall(function()
				MaterialService:SetBaseMaterialOverride(material, target)
			end)
		end
	end
end

function Controller.start()
	task.spawn(function()
		-- esperar a que el servidor haya pasado las variantes (máx. 2 min en conexiones lentas)
		local variants: { Instance } = {}
		local deadline = os.clock() + 120
		while os.clock() < deadline do
			variants = {}
			for _, name in OVERRIDES do
				local v = MaterialService:FindFirstChild(name)
				if v then
					table.insert(variants, v)
				end
			end
			if #variants >= COUNT then
				break
			end
			task.wait(1)
		end
		if #variants == 0 then
			return
		end
		pcall(function()
			ContentProvider:PreloadAsync(variants)
		end)
		reapply()
		-- segunda pasada por si alguna imagen terminó de bajar más tarde
		task.wait(8)
		pcall(function()
			ContentProvider:PreloadAsync(variants)
		end)
		reapply()
	end)
end

return Controller
