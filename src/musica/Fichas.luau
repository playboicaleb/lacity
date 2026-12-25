--!strict
-- Guarda las fichas en DataStore. Cada cambio se confirma antes de avisar al jugador.
local DataStoreService = game:GetService("DataStoreService")
local Credito = require(script.Parent.Credito)

local almacen = DataStoreService:GetDataStore("LaCityMusica_v1")
local cargadas: { [number]: Credito.Ficha } = {}

local Fichas = {}

local function clave(userId: number): string
	return `jugador_{userId}`
end

function Fichas.cargar(userId: number): Credito.Ficha?
	for intento = 1, 3 do
		local ok, valor = pcall(function()
			return almacen:GetAsync(clave(userId))
		end)
		if ok then
			local f = Credito.ficha(valor)
			cargadas[userId] = f
			return f
		end
		task.wait(intento * 2)
	end
	warn(`[Música] No se pudo cargar la ficha de {userId}`)
	return nil
end

function Fichas.ver(userId: number): Credito.Ficha?
	return cargadas[userId]
end

function Fichas.soltar(userId: number)
	cargadas[userId] = nil
end

-- Devuelve true solo si el cambio se aplicó y quedó guardado.
function Fichas.cambiar(userId: number, cambio: (Credito.Ficha) -> boolean): boolean
	local aplicado = false
	local ultima: Credito.Ficha? = nil
	local ok, err = pcall(function()
		almacen:UpdateAsync(clave(userId), function(valor)
			local f = Credito.ficha(valor)
			ultima = f
			aplicado = cambio(f)
			if aplicado then
				return f
			end
			return nil
		end)
	end)
	if not ok then
		warn(`[Música] No se pudo guardar la ficha de {userId}: {err}`)
		return false
	end
	if ultima and cargadas[userId] then
		cargadas[userId] = ultima
	end
	return aplicado
end

return Fichas
