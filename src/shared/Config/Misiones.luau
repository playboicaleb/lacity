--!strict
-- Catálogo de misiones (Caleb, 2026-12-28). Lo leen el servidor (reglas, premios) y el menú de
-- ajustes (lo que se muestra). Nombres, premios y textos son provisionales: los elige Caleb.
--
-- Cómo está organizado:
--   modo      pestaña del menú: "historia" (1-8), "golpes" (1-8, provisional), "creativo" (hasta
--             32). "guardadas" muestra las misiones de Creativo que el jugador guardó.
--   conjunto  carpeta: grupo de misiones con hilo, en orden (The Guest es el primero). Con
--             `requiere` la carpeta sale bloqueada hasta completar esas misiones.
--   misión    tipo "online" = se juega en este servidor, con los demás alrededor.
--             tipo "actividad" = te lleva a un servidor aparte solo para ella, con
--             `jugadores = {min, max}` dentro del límite de su modo.
--   requiere  ids de misiones que hay que completar antes (desbloqueos).
--   premio    dinero y XP al completarla. Al repetirla solo paga si `pagaAlRepetir`.
--   disponible = false: sale en el menú pero no se puede empezar (aún no existe).
--
-- Si sales de una misión (o del juego) a mitad, la próxima vez empieza desde cero: el progreso
-- dentro de una misión nunca se guarda, solo si la completaste.

export type Mision = {
	id: string,
	nombre: string,
	tipo: "online" | "actividad",
	jugadores: { number }?, -- {min, max}, solo actividades
	requiere: { string },
	premio: { dinero: number, xp: number },
	repetible: boolean,
	pagaAlRepetir: boolean,
	disponible: boolean,
	modulo: string?, -- módulo del servidor que la ejecuta (src/server/Misiones)
	imagen: string?, -- rbxassetid:// de la imagen grande (16:9); sin ella usa la de la carpeta
}

export type Conjunto = {
	id: string,
	nombre: string,
	modo: "historia" | "golpes" | "creativo",
	requiere: { string }?,
	imagen: string?, -- portada de la carpeta (16:9)
	misiones: { Mision },
}

local Misiones = {}

-- Imagen provisional (foto de las pruebas del mar) hasta que Caleb elija las de verdad
local IMG_PROVISIONAL = "rbxassetid://111193908464928"

Misiones.MODOS = {
	{ id = "historia", nombre = "Historia", maxJugadores = 8 },
	{ id = "golpes", nombre = "Golpes", maxJugadores = 8 }, -- máximo provisional
	{ id = "creativo", nombre = "Creativo", maxJugadores = 32 },
	{ id = "guardadas", nombre = "Guardadas", maxJugadores = 32 }, -- las de Creativo que guardas
}

Misiones.CONJUNTOS = {
	{
		id = "theguest",
		nombre = "The Guest",
		modo = "historia",
		imagen = IMG_PROVISIONAL,
		misiones = {
			{
				-- Primera misión de todos los jugadores. La de verdad (llegada en barco) aún no
				-- existe: esta versión de prueba solo pide llegar a una marca para comprobar el
				-- sistema (empezar, salir, completar, premio, repetir).
				id = "theguest_prologo",
				nombre = "Prólogo",
				tipo = "online",
				requiere = {},
				premio = { dinero = 500, xp = 100 },
				repetible = true,
				pagaAlRepetir = false,
				disponible = true,
				modulo = "Prologo",
			},
			{
				-- Hueco de ejemplo: enseña el bloqueo y una actividad de historia.
				id = "theguest_2",
				nombre = "Próximamente",
				tipo = "actividad",
				jugadores = { 1, 8 },
				requiere = { "theguest_prologo" },
				premio = { dinero = 0, xp = 0 },
				repetible = true,
				pagaAlRepetir = false,
				disponible = false,
			},
		},
	},
} :: { Conjunto }

local porId: { [string]: Mision } = {}
local conjuntoDe: { [string]: Conjunto } = {}
for _, c in Misiones.CONJUNTOS do
	for _, m in c.misiones do
		assert(not porId[m.id], "Misión repetida: " .. m.id)
		porId[m.id] = m
		conjuntoDe[m.id] = c
	end
end

function Misiones.get(id: string): Mision?
	return porId[id]
end

function Misiones.conjunto(id: string): Conjunto?
	return conjuntoDe[id]
end

function Misiones.maxJugadores(modo: string): number
	for _, m in Misiones.MODOS do
		if m.id == modo then
			return m.maxJugadores
		end
	end
	return 1
end

-- completadas: { [id] = veces }
function Misiones.conjuntoLibre(c: Conjunto, completadas: { [string]: number }): boolean
	for _, req in c.requiere or {} do
		if (completadas[req] or 0) <= 0 then
			return false
		end
	end
	return true
end

function Misiones.desbloqueada(id: string, completadas: { [string]: number }): boolean
	local m = porId[id]
	local c = conjuntoDe[id]
	if not m or not c or not Misiones.conjuntoLibre(c, completadas) then
		return false
	end
	for _, req in m.requiere do
		if (completadas[req] or 0) <= 0 then
			return false
		end
	end
	return true
end

return Misiones
