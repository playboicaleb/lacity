--!strict
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")

-- El servidor (LaCityMusica.Principal) pone esta carpeta cuando los remotos ya existen.
local carpeta = game:GetService("ReplicatedStorage"):WaitForChild("LaCityMusica")
local Config = require(carpeta.Config)
local estado = carpeta:WaitForChild("Estado") :: RemoteEvent
local accion = carpeta:WaitForChild("Accion") :: RemoteFunction
local jugador = Players.LocalPlayer
local playerGui = jugador:WaitForChild("PlayerGui")

local FONDO = Color3.fromRGB(18, 19, 23)
local CAPA = Color3.fromRGB(34, 36, 43)
local TEXTO = Color3.fromRGB(244, 244, 246)
local SUAVE = Color3.fromRGB(176, 179, 189)
local ACENTO = Color3.fromRGB(255, 196, 61)
local FUENTE = Font.fromEnum(Enum.Font.BuilderSans)
local FUENTE_FUERTE = Font.fromEnum(Enum.Font.BuilderSansBold)

local s: any = nil -- último estado enviado por el servidor
local forzar = false -- repintar con el próximo estado aunque no cambie (tras un cambio optimista)
local recibido = 0
local pestana = "Radio"

-- Spotify queda oculto para quien no es tester hasta que Spotify dé el acceso ampliado
-- (Config.VentaAbierta). El código sigue aquí, listo.
local function haySpotify(): boolean
	return s ~= nil and not s.retirado and (s.tester == true or s.acceso == true or s.ventaAbierta == true)
end
local leyendoTermino = false
local compraTrasTermino = false

-- ---------- piezas de interfaz ----------
local function crear(clase: string, props: { [string]: any }, padre: Instance?): any
	local o = Instance.new(clase)
	for k, v in props do
		(o :: any)[k] = v
	end
	o.Parent = padre
	return o
end

local function redondear(o: Instance, px: number)
	crear("UICorner", { CornerRadius = UDim.new(0, px) }, o)
end

local function rotulo(padre: Instance, texto: string, tam: number, props: { [string]: any }?): TextLabel
	local t = crear("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		FontFace = FUENTE,
		Text = texto,
		TextColor3 = TEXTO,
		TextSize = tam,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	for k, v in props or {} do
		(t :: any)[k] = v
	end
	t.Parent = padre
	return t
end

local function boton(
	padre: Instance,
	texto: string,
	alPulsar: () -> (),
	props: { [string]: any }?
): TextButton
	local b = crear("TextButton", {
		BackgroundColor3 = CAPA,
		Size = UDim2.new(1, 0, 0, 44),
		FontFace = FUENTE_FUERTE,
		Text = texto,
		TextColor3 = TEXTO,
		TextSize = 18,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	for k, v in props or {} do
		(b :: any)[k] = v
	end
	redondear(b, 8)
	b.Parent = padre
	b.Activated:Connect(alPulsar)
	return b
end

local function lista(padre: Instance, direccion: Enum.FillDirection, espacio: number)
	crear("UIListLayout", {
		FillDirection = direccion,
		Padding = UDim.new(0, espacio),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, padre)
end

-- Por encima del HUD y de los botones de pruebas.
local gui = crear("ScreenGui", { Name = "LaCityMusica", ResetOnSpawn = false, DisplayOrder = 20 }, playerGui)
local abrir = crear("TextButton", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.fromOffset(92, 44),
	BackgroundColor3 = FONDO,
	FontFace = FUENTE_FUERTE,
	Text = "Música",
	TextColor3 = TEXTO,
	TextSize = 18,
}, gui)
redondear(abrir, 8)
-- Música se abre desde la radio del carro (casilla Spotify de RadioController).
abrir.Visible = false
local abrirDesdeRadio = crear("BindableEvent", { Name = "AbrirMusica" }, playerGui)

local panel = crear("Frame", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.new(1, -24, 0.9, 0),
	BackgroundColor3 = FONDO,
	Visible = false,
}, gui)
redondear(panel, 12)
crear("UISizeConstraint", { MaxSize = Vector2.new(380, 520) }, panel)
crear("UIPadding", {
	PaddingTop = UDim.new(0, 16),
	PaddingBottom = UDim.new(0, 16),
	PaddingLeft = UDim.new(0, 16),
	PaddingRight = UDim.new(0, 16),
}, panel)

local barra = crear("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44) }, panel)
lista(barra, Enum.FillDirection.Horizontal, 8)
local cuerpo = crear("ScrollingFrame", {
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Position = UDim2.fromOffset(0, 56),
	Size = UDim2.new(1, 0, 1, -56),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	ScrollBarThickness = 4,
}, panel)

local aviso = ""
local pintar: () -> ()

local function hacer(nombre: string, dato: any?): boolean
	local ok, hecho, mensaje = pcall(function()
		return accion:InvokeServer(nombre, dato)
	end)
	aviso = if ok then mensaje or "" else "Algo falló. Inténtalo otra vez."
	pintar()
	return ok and hecho
end

-- Pide datos al servidor (playlists, canciones) sin tocar el aviso si todo va bien.
local function pedir(nombre: string, dato: any?): any?
	local ok, hecho, datos = pcall(function()
		return accion:InvokeServer(nombre, dato)
	end)
	if ok and hecho and type(datos) == "table" then
		return datos
	end
	aviso = if ok and type(datos) == "string" then datos else "Spotify no responde. Inténtalo otra vez."
	return nil
end

-- ---------- radio ----------
local sonido = crear("Sound", { Name = "RadioLaCity", Volume = 0.5 }, SoundService)
local cola: { any } = {}
local indice = 0
local fuente = ""

local porAudio: { [number]: any } = {}
for _, emisora in Config.Emisoras do
	for _, cancion in emisora.Canciones do
		porAudio[cancion.Audio] = cancion
	end
end

local function apagarRadio()
	sonido:Stop()
	cola, indice, fuente = {}, 0, ""
end

local function siguienteRadio()
	if #cola == 0 then
		return
	end
	indice = indice % #cola + 1
	sonido.SoundId = `rbxassetid://{cola[indice].Audio}`
	sonido.Volume = cola[indice].Volumen or 0.5
	sonido:Play()
	pintar()
end
sonido.Ended:Connect(siguienteRadio)

-- La radio del coche (RadioController) se calla mientras suena esta radio o Spotify.
local function musicaPropia()
	local lf = s and s.lastfm
	jugador:SetAttribute(
		"MusicaPropia",
		sonido.Playing
			or (#cola > 0 and fuente == "Mi música") -- en pausa sigue mandando «Mi música»
			or (s ~= nil and s.sonando == true)
			or (lf ~= nil and lf.sonando == true)
	)
end
sonido:GetPropertyChangedSignal("Playing"):Connect(musicaPropia)

local function ponerDesde(nombre: string, canciones: { any }, desde: number)
	cola, indice, fuente = table.clone(canciones), desde - 1, nombre
	siguienteRadio()
	musicaPropia()
end

local function ponerRadio(nombre: string, canciones: { any })
	cola = table.clone(canciones)
	-- Empieza en una canción al azar para que no suene siempre la misma.
	indice = if #cola > 0 then math.random(#cola) - 1 else 0
	fuente = nombre
	siguienteRadio()
end

-- ---------- qué suena ahora ----------
local function ahora(): (string, string, string)
	if #cola > 0 then
		return cola[indice].Titulo, cola[indice].Artista, fuente
	end
	if s and s.cancion and s.aceptado and s.vinculado and not s.caido then
		return s.cancion.titulo, s.cancion.artista, "Spotify"
	end
	local lf = s and s.lastfm
	if lf and lf.sonando and lf.cancion then
		return lf.cancion.titulo, lf.cancion.artista, "Tu app"
	end
	return "Sin música", "Abre Música para elegir", ""
end

local function reloj(seg: number): string
	return string.format("%d:%02d", seg // 60, seg % 60)
end

local tiempo: TextLabel? = nil
local function textoTiempo(): string
	local c = s and s.cancion
	if not c then
		return ""
	end
	-- El servidor de música dice cuándo leyó el avance: así el contador no salta.
	local desde = if c.momento then workspace:GetServerTimeNow() - c.momento else os.clock() - recibido
	local p = c.progreso + (if s.sonando then math.max(desde, 0) else 0)
	return `{reloj(math.min(p, c.duracion) // 1)} / {reloj(c.duracion)}`
end

-- ---------- pestañas ----------
local function verTermino()
	rotulo(cuerpo, "Antes de usar Spotify", 24, { FontFace = FUENTE_FUERTE })
	rotulo(cuerpo, Config.Termino, 17, { TextColor3 = SUAVE })
	boton(cuerpo, if compraTrasTermino then "Acepto y quiero comprar" else "Acepto", function()
		local comprar = compraTrasTermino
		if hacer("aceptar", Config.VersionTermino) then
			leyendoTermino = false
			if comprar then
				hacer("comprar")
			else
				pintar()
			end
		end
	end, { BackgroundColor3 = ACENTO, TextColor3 = FONDO })
	boton(cuerpo, "Ahora no", function()
		leyendoTermino = false
		pestana = "Radio"
		pintar()
	end)
end

local VERDE = Color3.fromRGB(30, 215, 96)
local verGuia = false

-- Pasos numerados, grandes y cortos.
local function pasos(textos: { string })
	for i, texto in textos do
		local fila = crear(
			"Frame",
			{ BackgroundColor3 = CAPA, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y },
			cuerpo
		)
		redondear(fila, 10)
		crear("UIPadding", {
			PaddingTop = UDim.new(0, 10),
			PaddingBottom = UDim.new(0, 10),
			PaddingLeft = UDim.new(0, 12),
			PaddingRight = UDim.new(0, 12),
		}, fila)
		rotulo(fila, `{i}.  {texto}`, 17)
	end
end

-- Solo para admins: aprobar a quien pidió acceso.
local function verSolicitudes()
	if not s.admin or #s.solicitudes == 0 then
		return
	end
	rotulo(cuerpo, `Piden acceso ({s.libres} cupos libres)`, 20, { FontFace = FUENTE_FUERTE })
	for _, sol in s.solicitudes do
		rotulo(cuerpo, `{sol.Nombre} · ID {sol.Id}`, 17, { TextColor3 = SUAVE })
		local fila = crear("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44) }, cuerpo)
		lista(fila, Enum.FillDirection.Horizontal, 8)
		boton(fila, "Dar acceso", function()
			hacer("decidir", { id = sol.Id, dar = true })
		end, { Size = UDim2.new(0.5, -4, 1, 0), BackgroundColor3 = VERDE, TextColor3 = FONDO })
		boton(fila, "Descartar", function()
			hacer("decidir", { id = sol.Id, dar = false })
		end, { Size = UDim2.new(0.5, -4, 1, 0) })
	end
end

-- Como la ventana de un gamepass, pero gratis: es la versión de prueba.
local function verDesbloquear()
	local tarjeta = crear("Frame", { BackgroundColor3 = VERDE, Size = UDim2.new(1, 0, 0, 96) }, cuerpo)
	redondear(tarjeta, 12)
	rotulo(tarjeta, "♫", 40, {
		AutomaticSize = Enum.AutomaticSize.None,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(0, 48, 1, 0),
		TextColor3 = FONDO,
		FontFace = FUENTE_FUERTE,
	})
	rotulo(tarjeta, "Spotify en tu carro", 22, {
		AutomaticSize = Enum.AutomaticSize.None,
		Position = UDim2.new(0, 72, 0, 16),
		Size = UDim2.new(1, -80, 0, 30),
		TextColor3 = FONDO,
		FontFace = FUENTE_FUERTE,
	})
	rotulo(tarjeta, "Gratis · versión de prueba", 16, {
		AutomaticSize = Enum.AutomaticSize.None,
		Position = UDim2.new(0, 72, 0, 50),
		Size = UDim2.new(1, -80, 0, 24),
		TextColor3 = FONDO,
	})
	if s.solicitado then
		rotulo(cuerpo, "Solicitud enviada", 22, { FontFace = FUENTE_FUERTE })
		rotulo(
			cuerpo,
			"Cuando te den acceso, esta pantalla cambia sola. Mientras, puedes usar la radio.",
			17,
			{
				TextColor3 = SUAVE,
			}
		)
		return
	end
	if not verGuia then
		rotulo(cuerpo, "Mira y controla desde el carro la música de tu Spotify.", 17, { TextColor3 = SUAVE })
		boton(cuerpo, "Desbloquear", function()
			verGuia = true
			pintar()
		end, { BackgroundColor3 = VERDE, TextColor3 = FONDO })
		return
	end
	rotulo(cuerpo, "Así se desbloquea", 22, { FontFace = FUENTE_FUERTE })
	pasos({
		"Necesitas Spotify Premium.",
		"Toca «Pedir acceso». Le llega tu nombre a Caleb.",
		"Pásale a Caleb el correo de tu cuenta de Spotify.",
		"Caleb te manda un enlace en privado. Ábrelo en tu móvil y toca «Continuar en Spotify».",
		"Vuelve aquí, pon una canción en Spotify y listo.",
	})
	boton(cuerpo, "Pedir acceso", function()
		hacer("solicitar")
	end, { BackgroundColor3 = VERDE, TextColor3 = FONDO })
end

-- ---------- playlists ----------
local biblio: any = nil
local biblioHasta = 0
local cargandoBiblio = false
local abierta: any = nil -- playlist que se está viendo
local canciones: any = nil

local function cargarBiblioteca()
	if cargandoBiblio then
		return
	end
	cargandoBiblio = true
	task.spawn(function()
		local d = pedir("biblioteca")
		cargandoBiblio = false
		if d then
			biblio, biblioHasta = d, os.clock() + 60
		else
			-- Sin respuesta: no se reintenta hasta dentro de un rato.
			biblio, biblioHasta = biblio or { recientes = {}, playlists = {} }, os.clock() + 15
		end
		pintar()
	end)
end

local function abrirPlaylist(p: any)
	abierta, canciones = p, nil
	pintar()
	task.spawn(function()
		local d = pedir("playlist", p.id)
		if abierta == p then
			canciones = if d then d.canciones or {} else {}
			pintar()
		end
	end)
end

local function poner(dato: { [string]: any })
	hacer("poner", dato)
end

local function filaPlaylist(p: any)
	boton(cuerpo, if (p.canciones or 0) > 0 then `{p.nombre}   ·   {p.canciones}` else p.nombre, function()
		abrirPlaylist(p)
	end, { TextXAlignment = Enum.TextXAlignment.Left, TextSize = 17 })
end

local function verBiblioteca()
	if abierta then
		boton(cuerpo, "‹  Volver", function()
			abierta, canciones = nil, nil
			pintar()
		end, { BackgroundColor3 = FONDO, TextColor3 = SUAVE, TextXAlignment = Enum.TextXAlignment.Left })
		rotulo(cuerpo, abierta.nombre, 22, { FontFace = FUENTE_FUERTE })
		local fila = crear("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44) }, cuerpo)
		lista(fila, Enum.FillDirection.Horizontal, 8)
		boton(fila, "▶  Aleatorio", function()
			poner({ playlist = abierta.id, aleatorio = true })
		end, { Size = UDim2.new(0.5, -4, 1, 0), BackgroundColor3 = VERDE, TextColor3 = FONDO })
		boton(fila, "▶  En orden", function()
			poner({ playlist = abierta.id, aleatorio = false, posicion = 0 })
		end, { Size = UDim2.new(0.5, -4, 1, 0) })
		if not canciones then
			rotulo(cuerpo, "Cargando canciones…", 17, { TextColor3 = SUAVE })
			return
		end
		for i, c in canciones do
			boton(cuerpo, `{c.titulo}  ·  {c.artista}`, function()
				poner({ playlist = abierta.id, posicion = i - 1 })
			end, { TextXAlignment = Enum.TextXAlignment.Left, TextSize = 16, BackgroundColor3 = FONDO })
		end
		return
	end
	if not biblio or os.clock() > biblioHasta then
		cargarBiblioteca()
	end
	if not biblio then
		rotulo(cuerpo, "Cargando tus playlists…", 17, { TextColor3 = SUAVE })
		return
	end
	if biblio.reconectar then
		rotulo(
			cuerpo,
			"Para ver tus playlists, abre otra vez tu enlace y toca «Continuar en Spotify».",
			17,
			{ TextColor3 = ACENTO }
		)
		return
	end
	if #(biblio.recientes or {}) > 0 then
		rotulo(cuerpo, "Escuchado hace poco", 20, { FontFace = FUENTE_FUERTE })
		for _, p in biblio.recientes do
			filaPlaylist(p)
		end
	end
	rotulo(cuerpo, "Tus playlists", 20, { FontFace = FUENTE_FUERTE })
	for _, p in biblio.playlists or {} do
		filaPlaylist(p)
	end
end

local function verSpotify()
	rotulo(cuerpo, "Spotify", 24, { FontFace = FUENTE_FUERTE })
	if s.puedeComprar then
		rotulo(
			cuerpo,
			"Mira y controla desde tu carro la música que suena en tu app de Spotify.",
			17,
			{ TextColor3 = SUAVE }
		)
		boton(cuerpo, "Ver el término y comprar", function()
			leyendoTermino, compraTrasTermino = true, true
			pintar()
		end, { BackgroundColor3 = ACENTO, TextColor3 = FONDO })
		return
	end
	if s.comprobando then
		-- Al entrar aún no se sabe si está conectado: no pedir que conecte otra vez.
		rotulo(cuerpo, "Conectando con tu Spotify…", 17, { TextColor3 = SUAVE })
		return
	end
	if not s.vinculado then
		rotulo(cuerpo, "○ No conectado a Spotify", 17, { TextColor3 = ACENTO, FontFace = FUENTE_FUERTE })
		rotulo(cuerpo, "Conéctalo una vez para usarlo aquí:", 17, { TextColor3 = SUAVE })
		pasos({
			"Abre en tu móvil el enlace que te mandó Caleb.",
			"Toca «Continuar en Spotify» e inicia sesión.",
			"Vuelve aquí y pon una canción en Spotify.",
		})
		verSolicitudes()
		return
	end
	-- Siempre a la vista: que está conectado y por dónde suena.
	local d = s.dispositivo
	rotulo(
		cuerpo,
		if d then `● Conectado · suena en {d.nombre}` else "● Conectado a Spotify",
		15,
		{ TextColor3 = VERDE, FontFace = FUENTE_FUERTE }
	)
	if d and d.tipo ~= "Smartphone" then
		rotulo(
			cuerpo,
			"No suena en tu teléfono: en Spotify toca el icono de dispositivos y elige este iPhone.",
			15,
			{ TextColor3 = SUAVE }
		)
	end
	if s.cancion then
		rotulo(cuerpo, s.cancion.titulo, 22, { FontFace = FUENTE_FUERTE })
		rotulo(cuerpo, s.cancion.artista, 17, { TextColor3 = SUAVE })
		tiempo = rotulo(cuerpo, textoTiempo(), 16, { TextColor3 = SUAVE })
	else
		rotulo(cuerpo, "Elige una playlist o pon algo en tu app de Spotify.", 17, { TextColor3 = SUAVE })
	end
	local fila = crear("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44) }, cuerpo)
	lista(fila, Enum.FillDirection.Horizontal, 6)
	local ancho = { Size = UDim2.new(1 / 4, -5, 1, 0), TextSize = 15 }
	boton(fila, "Atrás", function()
		task.spawn(hacer, "controlar", "anterior")
	end, ancho)
	boton(fila, if s.sonando then "Pausa" else "Seguir", function()
		-- Cambia al momento en pantalla; el servidor lo confirma después.
		local cual = if s.sonando then "pausar" else "reproducir"
		s.sonando, forzar = not s.sonando, true
		pintar()
		task.spawn(hacer, "controlar", cual)
	end, ancho)
	boton(fila, "Saltar", function()
		task.spawn(hacer, "controlar", "siguiente")
	end, ancho)
	boton(fila, "Aleatorio", function()
		hacer("aleatorio", not s.aleatorio)
	end, {
		Size = UDim2.new(1 / 4, -5, 1, 0),
		TextSize = 15,
		BackgroundColor3 = if s.aleatorio then VERDE else CAPA,
		TextColor3 = if s.aleatorio then FONDO else TEXTO,
	})
	verBiblioteca()
	boton(cuerpo, "Desconectar Spotify", function()
		hacer("desconectar")
	end, { TextColor3 = SUAVE })
end

local function verRadio()
	rotulo(cuerpo, "Radio de LaCity", 24, { FontFace = FUENTE_FUERTE })
	if s and s.retirado then
		rotulo(
			cuerpo,
			"La conexión con Spotify terminó. La radio sigue gratis.",
			17,
			{ TextColor3 = SUAVE }
		)
	elseif s and s.acceso and s.caido then
		rotulo(
			cuerpo,
			"Spotify no responde ahora. Mientras vuelve, puedes usar la radio.",
			17,
			{ TextColor3 = SUAVE }
		)
	end
	if #cola > 0 then
		local cancion = cola[indice]
		rotulo(cuerpo, cancion.Titulo, 22, { FontFace = FUENTE_FUERTE })
		rotulo(cuerpo, `{cancion.Artista}\n{fuente}`, 17, { TextColor3 = SUAVE })
		local fila = crear("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44) }, cuerpo)
		lista(fila, Enum.FillDirection.Horizontal, 8)
		local ancho = { Size = UDim2.new(1 / 3, -6, 1, 0) }
		boton(fila, "Apagar", function()
			apagarRadio()
			pintar()
		end, ancho)
		boton(fila, "Siguiente", siguienteRadio, ancho)
		local guardada = s and table.find(s.favoritas, cancion.Audio)
		boton(fila, if guardada then "Quitar" else "Guardar", function()
			hacer("favorita", cancion.Audio)
		end, ancho)
	end
	for _, emisora in Config.Emisoras do
		local vacia = #emisora.Canciones == 0
		boton(cuerpo, if vacia then `{emisora.Nombre} (pronto)` else emisora.Nombre, function()
			if not vacia then
				ponerRadio(emisora.Nombre, emisora.Canciones)
			end
		end, { TextColor3 = if vacia then SUAVE else TEXTO })
	end
	local favoritas = {}
	for _, audio in if s then s.favoritas else {} do
		-- Una canción que se quitó de las emisoras ya no aparece.
		if porAudio[audio] then
			table.insert(favoritas, porAudio[audio])
		end
	end
	if #favoritas > 0 then
		boton(cuerpo, `Mis favoritas ({#favoritas})`, function()
			ponerRadio("Mis favoritas", favoritas)
		end)
	end
end

-- Modo prueba (sin clave de Last.fm): cualquier canción de la radio del juego.
local function verMiMusicaPrueba()
	rotulo(cuerpo, "Mi música", 24, { FontFace = FUENTE_FUERTE })
	rotulo(cuerpo, "Versión de prueba: elige cualquier canción de la radio.", 15, { TextColor3 = ACENTO })
	local todas, vistas = {}, {}
	for _, emisora in Config.Emisoras do
		for _, cancion in emisora.Canciones do
			if not vistas[cancion.Audio] then
				vistas[cancion.Audio] = true
				table.insert(todas, cancion)
			end
		end
	end
	if #cola > 0 and fuente == "Mi música" then
		local c = cola[indice]
		rotulo(cuerpo, c.Titulo, 22, { FontFace = FUENTE_FUERTE })
		rotulo(cuerpo, c.Artista, 17, { TextColor3 = SUAVE })
		local fila = crear("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44) }, cuerpo)
		lista(fila, Enum.FillDirection.Horizontal, 6)
		local ancho = { Size = UDim2.new(1 / 3, -4, 1, 0) }
		boton(fila, "Atrás", function()
			indice = (indice - 2) % #cola
			siguienteRadio()
		end, ancho)
		boton(fila, if sonido.IsPaused then "Seguir" else "Pausa", function()
			if sonido.IsPaused then
				sonido:Resume()
			else
				sonido:Pause()
			end
			pintar()
		end, ancho)
		boton(fila, "Saltar", siguienteRadio, ancho)
	end
	if #todas == 0 then
		rotulo(cuerpo, "La radio aún no tiene canciones.", 17, { TextColor3 = SUAVE })
	end
	for i, cancion in todas do
		boton(cuerpo, `{cancion.Titulo}  ·  {cancion.Artista}`, function()
			ponerDesde("Mi música", todas, i)
		end, { BackgroundColor3 = FONDO, TextSize = 16 })
	end
end

local function verMiMusica()
	local lf = s.lastfm or {}
	if not lf.activo then
		verMiMusicaPrueba()
		return
	end
	rotulo(cuerpo, "Mi música", 24, { FontFace = FUENTE_FUERTE })
	if not lf.cargado then
		rotulo(cuerpo, "Cargando…", 17, { TextColor3 = SUAVE })
		return
	end
	if not lf.usuario then
		rotulo(cuerpo, "○ Sin conectar", 17, { TextColor3 = ACENTO, FontFace = FUENTE_FUERTE })
		rotulo(
			cuerpo,
			"Escucha en tu app de siempre y en el carro sale lo que suena. Se hace una vez desde tu teléfono:",
			17,
			{ TextColor3 = SUAVE }
		)
		pasos({
			"Crea una cuenta gratis en Last.fm.",
			"Conecta tu app: en Spotify, Ajustes › Apps › Last.fm.",
			"Escribe aquí tu usuario de Last.fm.",
		})
		local caja = crear("TextBox", {
			Size = UDim2.new(1, 0, 0, 44),
			BackgroundColor3 = CAPA,
			FontFace = FUENTE_FUERTE,
			PlaceholderText = "Tu usuario de Last.fm",
			PlaceholderColor3 = SUAVE,
			Text = "",
			TextColor3 = TEXTO,
			TextSize = 17,
			ClearTextOnFocus = false,
		}, cuerpo)
		redondear(caja, 8)
		boton(cuerpo, "Guardar", function()
			local usuario = string.gsub(caja.Text, "%s", "")
			if usuario ~= "" then
				hacer("lastfm", usuario)
			end
		end, { BackgroundColor3 = ACENTO, TextColor3 = FONDO })
		return
	end
	rotulo(cuerpo, `● Conectado como {lf.usuario}`, 15, { TextColor3 = VERDE, FontFace = FUENTE_FUERTE })
	if lf.sonando and lf.cancion then
		rotulo(cuerpo, lf.cancion.titulo, 22, { FontFace = FUENTE_FUERTE })
		rotulo(cuerpo, lf.cancion.artista, 17, { TextColor3 = SUAVE })
	else
		rotulo(cuerpo, "No suena nada ahora. Pon música en tu app.", 17, { TextColor3 = SUAVE })
	end
	rotulo(cuerpo, "Pausa, salta o cambia de canción desde tu app. Aquí sale en unos segundos.", 15, {
		TextColor3 = SUAVE,
	})
	boton(cuerpo, "Cambiar usuario", function()
		hacer("lastfm", "")
	end, { TextColor3 = SUAVE })
end

local function verCredito()
	rotulo(cuerpo, `Tienes {s.credito} de crédito`, 24, { FontFace = FUENTE_FUERTE })
	rotulo(
		cuerpo,
		"Es el valor de tu pase de Spotify. Elige otro gamepass de LaCity; si cuesta menos, conservas lo que sobre.",
		17,
		{ TextColor3 = SUAVE }
	)
	for _, pase in s.canje do
		local alcanza = pase.Precio and pase.Precio <= s.credito
		local texto = if pase.Reclamado
			then `{pase.Nombre}: reclamado`
			elseif pase.Precio then `{pase.Nombre} · {pase.Precio}`
			else pase.Nombre
		boton(cuerpo, texto, function()
			if alcanza and not pase.Reclamado then
				hacer("reclamar", pase.Id)
			end
		end, { TextColor3 = if alcanza and not pase.Reclamado then TEXTO else SUAVE })
	end
end

-- ---------- pantalla del carro ----------
local pantalla: SurfaceGui? = nil
local pantallaTitulo: TextLabel, pantallaArtista: TextLabel, pantallaFuente: TextLabel

local function pintarCarro()
	local titulo, artista, origen = ahora()
	-- La radio del carro enseña qué suena (RadioController lee este atributo).
	jugador:SetAttribute("MusicaAhora", if origen ~= "" then `{titulo} · {artista}` else nil)
	if not pantalla then
		return
	end
	pantallaTitulo.Text, pantallaArtista.Text, pantallaFuente.Text = titulo, artista, origen
end

-- Cada jugador ve su propia música en el carro donde va sentado.
local function alSentarse(asiento: BasePart?)
	if pantalla then
		pantalla:Destroy()
		pantalla = nil
	end
	local carro = asiento and asiento:FindFirstAncestorOfClass("Model")
	if not carro then
		return
	end
	for _, pieza in CollectionService:GetTagged(Config.EtiquetaPantalla) do
		-- El asiento puede estar en un modelo dentro del carro.
		local dueno = pieza:FindFirstAncestorOfClass("Model")
		local comparten = pieza:IsDescendantOf(carro)
			or (dueno ~= nil and (asiento :: BasePart):IsDescendantOf(dueno))
		if comparten then
			local g = crear("SurfaceGui", {
				Name = "PantallaMusica",
				Adornee = pieza,
				Face = Config.CaraPantalla,
				-- Lienzo fijo y pequeño: con píxeles por stud una pieza grande pedía una
				-- textura enorme (posible cierre en iPhone).
				SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
				CanvasSize = Vector2.new(480, 270),
				LightInfluence = 0,
			}, playerGui)
			local fondo = crear("Frame", { BackgroundColor3 = FONDO, Size = UDim2.fromScale(1, 1) }, g)
			local function linea(y: number, alto: number, fuerte: boolean, color: Color3): TextLabel
				return rotulo(fondo, "", 14, {
					AutomaticSize = Enum.AutomaticSize.None,
					FontFace = if fuerte then FUENTE_FUERTE else FUENTE,
					Position = UDim2.fromScale(0.06, y),
					Size = UDim2.fromScale(0.88, alto),
					TextColor3 = color,
					TextScaled = true,
				})
			end
			pantallaFuente = linea(0.08, 0.16, false, ACENTO)
			pantallaTitulo = linea(0.3, 0.32, true, TEXTO)
			pantallaArtista = linea(0.66, 0.22, false, SUAVE)
			pantalla = g
			pintarCarro()
			return
		end
	end
end

local function alAparecer(personaje: Model)
	local humanoide = personaje:WaitForChild("Humanoid") :: Humanoid
	humanoide:GetPropertyChangedSignal("SeatPart"):Connect(function()
		alSentarse(humanoide.SeatPart)
	end)
	alSentarse(humanoide.SeatPart)
end
jugador.CharacterAdded:Connect(alAparecer)
if jugador.Character then
	task.spawn(alAparecer, jugador.Character)
end

-- ---------- pintar ----------
local ultimaVista = ""

function pintar()
	pintarCarro()
	if not panel.Visible then
		return
	end
	local hayCredito = s and (s.credito > 0 or #s.canje > 0)
	local conSpotify = haySpotify()
	-- La radio está en el carro; aquí solo sale si Spotify se retiró o no responde.
	local hayRadio = s ~= nil and (s.retirado or (conSpotify and s.caido))
	if
		(pestana == "Spotify" and not conSpotify)
		or (pestana == "Crédito" and not hayCredito)
		or (pestana == "Radio" and not hayRadio)
	then
		pestana, leyendoTermino = if conSpotify and not s.caido then "Spotify" else "Mi música", false
	end

	for _, o in barra:GetChildren() do
		if o:IsA("GuiObject") then
			o:Destroy()
		end
	end
	local pestanas = {}
	if conSpotify then
		table.insert(pestanas, "Spotify")
	end
	table.insert(pestanas, "Mi música")
	if hayRadio then
		table.insert(pestanas, "Radio")
	end
	if hayCredito then
		table.insert(pestanas, "Crédito")
	end
	for _, nombre in pestanas do
		boton(barra, nombre, function()
			pestana, aviso, leyendoTermino = nombre, "", false
			pintar()
		end, {
			Size = UDim2.new(1 / (#pestanas + 1), -8, 1, 0),
			BackgroundColor3 = if nombre == pestana then CAPA else FONDO,
			TextColor3 = if nombre == pestana then TEXTO else SUAVE,
		})
	end
	boton(barra, "Cerrar", function()
		panel.Visible = false
	end, { Size = UDim2.new(1 / (#pestanas + 1), -8, 1, 0), BackgroundColor3 = FONDO, TextColor3 = SUAVE })

	tiempo = nil
	cuerpo:ClearAllChildren()
	lista(cuerpo, Enum.FillDirection.Vertical, 12)
	if aviso ~= "" then
		rotulo(cuerpo, aviso, 17, { TextColor3 = ACENTO })
	end
	local vista = pestana
	if pestana == "Spotify" then
		if not s.acceso and not s.puedeComprar then
			vista = "Desbloquear"
			verDesbloquear()
		elseif leyendoTermino or (s.acceso and not s.aceptado) then
			vista = "Termino"
			verTermino()
		else
			verSpotify()
			if s.vinculado then
				verSolicitudes()
			end
		end
	elseif pestana == "Mi música" then
		verMiMusica()
	elseif pestana == "Crédito" then
		verCredito()
	else
		verRadio()
	end
	if vista ~= ultimaVista then
		cuerpo.CanvasPosition = Vector2.zero
		ultimaVista = vista
	end
end

local function abrirPanel()
	panel.Visible = true
	pestana = if haySpotify() then "Spotify" else "Mi música"
	compraTrasTermino = false
	pintar()
end
abrir.Activated:Connect(abrirPanel)
abrirDesdeRadio.Event:Connect(abrirPanel)

-- Todo menos el avance de la canción, que se actualiza aparte.
local function huella(e: any): string
	local copia = table.clone(e)
	if copia.cancion then
		copia.cancion = table.clone(copia.cancion)
		copia.cancion.progreso = nil
		copia.cancion.momento = nil
	end
	return HttpService:JSONEncode(copia)
end
local ultimaHuella = ""

estado.OnClientEvent:Connect(function(nuevo)
	local antes = s
	s, recibido = nuevo, os.clock()
	if nuevo.sonando and not (antes and antes.sonando) then
		apagarRadio() -- para que no suenen dos canciones a la vez
	end
	if not antes then
		pestana = if haySpotify() then "Spotify" else "Mi música"
	end
	if nuevo.caido and not (antes and antes.caido) and pestana == "Spotify" then
		pestana = "Radio"
	end
	-- LaCity puede leer este atributo para bajar su propia música.
	jugador:SetAttribute("SpotifySonando", nuevo.sonando == true)
	-- La casilla de la radio del carro sale como Spotify (testers) o «Mi música».
	jugador:SetAttribute("SpotifyTester", haySpotify())
	musicaPropia()
	-- Solo se redibuja si algo cambió, y nunca mientras alguien lee el término.
	local h = huella(nuevo)
	if h ~= ultimaHuella or forzar then
		forzar = false
		ultimaHuella = h
		if ultimaVista == "Termino" and panel.Visible and not nuevo.retirado and not nuevo.aceptado then
			pintarCarro()
		else
			pintar()
		end
	end
end)

-- Si el jugador cierra la compra, vuelve a la pantalla normal.
MarketplaceService.PromptGamePassPurchaseFinished:Connect(function()
	compraTrasTermino = false
	pintar()
end)

while true do
	task.wait(1)
	if tiempo and panel.Visible then
		tiempo.Text = textoTiempo()
	end
end
