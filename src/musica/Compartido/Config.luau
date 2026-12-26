-- Todo lo que hay que cambiar para LaCity está aquí.
local Dial =
	require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("RadioDial")) :: any

type Cancion = { Audio: number, Titulo: string, Artista: string, Volumen: number }

-- Toma del catálogo de la radio las emisoras con esos nombres (sin importar mayúsculas).
local function emisoras(nombres: { string }): { { Nombre: string, Canciones: { Cancion } } }
	local lista = {}
	for _, nombre in nombres do
		local canciones: { Cancion } = {}
		for _, estacion in Dial.stations do
			if string.upper(estacion.name) == string.upper(nombre) then
				for _, cancion in estacion.songs do
					local audio = tonumber(string.match(cancion.audio, "%d+"))
					if audio then
						table.insert(canciones, {
							Audio = audio,
							Titulo = cancion.track,
							Artista = cancion.shortArtist or cancion.artist,
							Volumen = Dial.VOLUME * (cancion.gain or 1),
						})
					end
				end
			end
		end
		table.insert(lista, { Nombre = nombre, Canciones = canciones })
	end
	return lista
end

return {
	-- Dirección del servidor de música, sin barra al final.
	Servidor = "https://lacity-musica.demenciaemail.workers.dev",
	-- Nombre del secreto guardado en Creator Dashboard > Secrets.
	Secreto = "LACITY_MUSICA",

	-- ID del gamepass de Spotify (0 = todavía no existe).
	PaseSpotify = 0,
	-- Precio del pase. Se usa para el crédito si Roblox no devuelve el precio.
	PrecioSpotify = 199,

	-- false = el pase no se puede comprar dentro del juego.
	-- Spotify no permite vender esto en su nivel Personal: déjalo en false
	-- hasta tener su aprobación.
	VentaAbierta = false,

	-- UserId de quienes prueban sin pagar (tú y hasta 5 personas más).
	Testers = { 8994184117, 5159508154 } :: { number }, -- corocotiki19 (Caleb), duphreeh
	-- Quienes aprueban desde el juego las solicitudes de acceso (pestaña Spotify).
	Admins = { 8994184117 } :: { number },
	-- Cupo de Spotify en su nivel Personal: el dueño y hasta 5 personas más.
	MaxAccesos = 5,

	-- true = Spotify se acabó de forma definitiva. Da el crédito a cada comprador
	-- y deja solo la radio. No lo uses para una caída de unas horas.
	SpotifyRetirado = false,

	-- Gamepasses de LaCity que se pueden reclamar con el crédito.
	-- Incluye al menos uno que cueste lo mismo que el de Spotify.
	-- Ejemplo: { Id = 123456, Nombre = "Garaje VIP" }
	PasesCanje = {} :: { { Id: number, Nombre: string } },

	-- Radio gratis para todos. Las canciones salen del catálogo de la radio del
	-- juego (Shared/RadioDial, lo edita Radio Studio): no se copian aquí.
	Emisoras = emisoras({ "RAGE", "Late Night FM", "House FM" }),
	MaxFavoritas = 50,

	-- Etiqueta (Tag) de la pieza que hace de pantalla en cada carro.
	EtiquetaPantalla = "PantallaMusica",
	CaraPantalla = Enum.NormalId.Back,

	-- Sube este número cada vez que cambies el texto del término.
	VersionTermino = 1,
	Termino = [[Spotify es un servicio externo. LaCity no es de Spotify ni está asociado con Spotify.

1. Este pase te deja ver y controlar en LaCity la música que suena en tu propia app de Spotify. La música no sale del juego. Para controlarla necesitas Spotify Premium.

2. Spotify puede cambiar o apagar esta conexión en cualquier momento, y eso no depende de LaCity.

3. Si la conexión se apaga de forma definitiva, recibirás crédito dentro de LaCity por el precio del pase en Robux. Con ese crédito podrás reclamar otro gamepass de LaCity del mismo valor, o varios que sumen hasta ese valor.

4. El crédito solo sirve en LaCity. No es Robux, no se cambia por dinero y no se pasa a otra cuenta. Al recibirlo, el pase de Spotify deja de funcionar.

5. También tendrás la radio de LaCity, con sus emisoras y tu lista de favoritas, sin pagar nada más.

6. Una caída de unas horas no cuenta como apagado definitivo. Mientras dure, puedes usar la radio.

7. Puedes desconectar tu Spotify cuando quieras desde esta misma pantalla.

Este término no cambia los derechos que te dan las reglas de Roblox o las leyes de tu país.]],
}
