--!strict
-- Quién puede usar Spotify sin pagar: los de Config.Testers y los que un admin aprueba
-- desde el juego (pestaña Spotify). Se guarda en DataStore para todos los servidores.
local DataStoreService = game:GetService("DataStoreService")
local Config = require(script.Parent.Compartido.Config)

local almacen = DataStoreService:GetDataStore("LaCityMusica_v1")
local CLAVE = "accesos"

export type Solicitud = { nombre: string, t: number }
type Datos = { ids: { [string]: boolean }, solicitudes: { [string]: Solicitud } }

local datos: Datos = { ids = {}, solicitudes = {} }

local function limpio(v: any): Datos
	local g = if type(v) == "table" then v else {}
	return { ids = g.ids or {}, solicitudes = g.solicitudes or {} }
end

local function contar(ids: { [string]: boolean }): number
	local n = 0
	for _ in ids do
		n += 1
	end
	return n
end

local Accesos = {}

-- Relee la lista (otros servidores pueden haberla cambiado).
function Accesos.cargar()
	local ok, valor = pcall(function()
		return almacen:GetAsync(CLAVE)
	end)
	if ok then
		datos = limpio(valor)
	end
end

function Accesos.tiene(userId: number): boolean
	return datos.ids[tostring(userId)] == true
end

function Accesos.solicitado(userId: number): boolean
	return datos.solicitudes[tostring(userId)] ~= nil
end

function Accesos.esAdmin(userId: number): boolean
	return table.find(Config.Admins, userId) ~= nil
end

function Accesos.libres(): number
	return Config.MaxAccesos - contar(datos.ids)
end

function Accesos.solicitudes(): { any }
	local lista = {}
	for id, sol in datos.solicitudes do
		table.insert(lista, { Id = tonumber(id) :: number, Nombre = sol.nombre, t = sol.t })
	end
	table.sort(lista, function(a: any, b: any)
		return a.t < b.t
	end)
	return lista
end

local function cambiar(cambio: (Datos) -> boolean): boolean
	local aplicado = false
	local ok = pcall(function()
		almacen:UpdateAsync(CLAVE, function(v)
			local d = limpio(v)
			aplicado = cambio(d)
			if aplicado then
				datos = d
				return d
			end
			datos = d
			return nil
		end)
	end)
	return ok and aplicado
end

function Accesos.solicitar(userId: number, nombre: string): boolean
	local id = tostring(userId)
	return cambiar(function(d)
		if d.ids[id] or d.solicitudes[id] then
			return false
		end
		d.solicitudes[id] = { nombre = nombre, t = os.time() }
		return true
	end)
end

-- Aprueba (dar = true) o descarta una solicitud. Nunca pasa del cupo de Spotify.
function Accesos.decidir(userId: number, dar: boolean): boolean
	local id = tostring(userId)
	return cambiar(function(d)
		if not d.solicitudes[id] then
			return false
		end
		if dar then
			if contar(d.ids) >= Config.MaxAccesos then
				return false
			end
			d.ids[id] = true
		end
		d.solicitudes[id] = nil
		return true
	end)
end

return Accesos
