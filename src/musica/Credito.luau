--!strict
-- Reglas del término y del crédito. No toca Roblox: recibe la ficha guardada
-- del jugador, la cambia y dice si pudo.
export type Ficha = {
	termino: number,
	compra: number?, -- precio en Robux cuando compró
	acreditado: boolean,
	credito: number,
	reclamados: { [string]: boolean },
	favoritas: { number },
}

local Credito = {}

function Credito.ficha(guardada: any): Ficha
	local g = if type(guardada) == "table" then guardada else {}
	return {
		termino = g.termino or 0,
		compra = g.compra,
		acreditado = g.acreditado == true,
		credito = g.credito or 0,
		reclamados = g.reclamados or {},
		favoritas = g.favoritas or {},
	}
end

function Credito.aceptar(f: Ficha, version: number): boolean
	if f.termino >= version then
		return false
	end
	f.termino = version
	return true
end

function Credito.registrarCompra(f: Ficha, precio: number): boolean
	if f.compra then
		return false
	end
	f.compra = precio
	return true
end

-- Una sola vez por jugador, aunque entre muchas veces.
function Credito.acreditar(f: Ficha, precioDeRespaldo: number): boolean
	if f.acreditado then
		return false
	end
	f.acreditado = true
	f.credito += f.compra or precioDeRespaldo
	return true
end

function Credito.reclamar(f: Ficha, pase: number, precio: number): boolean
	local clave = tostring(pase)
	if f.reclamados[clave] or precio <= 0 or f.credito < precio then
		return false
	end
	f.credito -= precio
	f.reclamados[clave] = true
	return true
end

function Credito.favorita(f: Ficha, audio: number, maximo: number): boolean
	local i = table.find(f.favoritas, audio)
	if i then
		table.remove(f.favoritas, i)
		return true
	end
	if #f.favoritas >= maximo then
		return false
	end
	table.insert(f.favoritas, audio)
	return true
end

return Credito
