-- Simulación mínima de Roblox: reloj propio, DataStore, pases, HTTP e instancias.
local function senal()
	local s = { oyentes = {} }
	function s:Connect(f) table.insert(s.oyentes, f) end
	function s:Fire(...) for _, f in s.oyentes do coroutine.wrap(f)(...) end end
	return s
end

local function copiar(v)
	if type(v) ~= "table" then return v end
	local r = {}
	for k, x in v do r[k] = copiar(x) end
	return r
end

local comodin
comodin = setmetatable({}, { __index = function() return comodin end, __call = function() return comodin end })

local function instancia(clase, nombre)
	local datos = { ClassName = clase, Name = nombre or clase, hijos = {}, senales = {}, Visible = true }
	local o = {}
	local metodos = {}
	function metodos.WaitForChild(_, n) for _, h in datos.hijos do if h.Name == n then return h end end error("falta " .. n) end
	function metodos.GetChildren() return table.clone(datos.hijos) end
	function metodos.ClearAllChildren() for _, h in table.clone(datos.hijos) do h:Destroy() end end
	function metodos.Destroy() o.Parent = nil end
	function metodos.IsA(_, c) return c == clase or (c == "GuiObject" and (clase:find("Text") or clase == "Frame") ~= nil) end
	function metodos.SetAttribute(_, k, v) datos["@" .. k] = v end
	function metodos.Play() datos.sonando = true datos.Playing = true end
	function metodos.Stop() datos.sonando = false datos.Playing = false end
	function metodos.GetPropertyChangedSignal() return senal() end
	function metodos.GetAttribute(_, k) return datos["@" .. k] end
	setmetatable(o, {
		__index = function(_, k)
			if metodos[k] then return metodos[k] end
			if datos[k] ~= nil then return datos[k] end
			if k == "Activated" or k == "Ended" or k == "OnClientEvent" or k == "CharacterAdded" or k == "Event" then
				datos.senales[k] = datos.senales[k] or senal()
				return datos.senales[k]
			end
			for _, h in datos.hijos do if h.Name == k then return h end end
			return nil
		end,
		__newindex = function(_, k, v)
			if k == "Parent" then
				local p = datos.Parent
				if p then table.remove(p.hijos, table.find(p.hijos, o)) end
				if v then table.insert(v.hijos, o) end
			end
			datos[k] = v
		end,
	})
	return o
end

-- Crea un servidor de juego nuevo. `mundo.guardado` sobrevive entre servidores.
local function nuevo(cambios, mundo)
	local reloj, cola = 0, {}
	local task = {}
	function task.wait(t) table.insert(cola, { reloj + (t or 0), coroutine.running() }) coroutine.yield() return t end
	function task.spawn(f, ...) coroutine.wrap(f)(...) end
	function task.delay(t, f) table.insert(cola, { reloj + t, coroutine.create(f) }) end
	local function avanzar(t)
		local fin = reloj + t
		while true do
			local i
			for j, e in cola do if e[1] <= fin and (not i or e[1] < cola[i][1]) then i = j end end
			if not i then break end
			local e = table.remove(cola, i)
			reloj = e[1]
			local ok, err = coroutine.resume(e[2])
			if not ok then error(err) end
		end
		reloj = fin
	end

	local M = { PromptGamePassPurchaseFinished = senal(), ofrecidos = {} }
	function M:GetPassOwnershipAsync(p, id) if mundo.pasesCaidos then error("x") end return { Owned = (mundo.pases[p.UserId] or {})[id] == true } end
	function M:UserOwnsGamePassAsync(uid, id) return (mundo.pases[uid] or {})[id] == true end
	function M:GetProductInfoAsync(id) return { PriceInRobux = mundo.precios[id] } end
	function M:PromptGamePassPurchase(_, id) table.insert(M.ofrecidos, id) end
	local H = { pedidos = {} }
	function H:GetSecret() return "secreto" end
	function H:JSONEncode(v)
		if type(v) ~= "table" then return tostring(v) end
		local claves = {}
		for k in v do table.insert(claves, tostring(k)) end
		table.sort(claves)
		local r = ""
		for _, k in claves do r ..= k .. "=" .. H:JSONEncode(if v[k] ~= nil then v[k] else v[tonumber(k)]) .. ";" end
		return "{" .. r .. "}"
	end
	function H:JSONDecode(v) return v end
	function H:RequestAsync(r)
		table.insert(H.pedidos, r)
		if mundo.httpCaido then return { Success = false, StatusCode = 503 } end
		if r.Url:find("/v1/lastfm/") and mundo.sinLastfm then
			return { Success = false, StatusCode = 503, Body = '{"error":"sin_clave"}' }
		end
		if r.Url:find("/v1/lastfm/") then
			if r.Url:find("nadie") then return { Success = true, Body = { existe = false } } end
			return { Success = true, Body = { existe = true, sonando = true, cancion = { titulo = "Tema LF", artista = "Art" } } }
		end
		if r.Url:find("sonando") then return { Success = true, Body = copiar(mundo.sonando) } end
		if r.Url:find("biblioteca") then
			return { Success = true, Body = { vinculado = true, recientes = {}, playlists = { { id = "aaaaaaaaaa", nombre = "Mía", canciones = 2 } } } }
		end
		if r.Url:find("playlist%?id=") then
			return { Success = true, Body = { vinculado = true, canciones = { { titulo = "T1", artista = "X" }, { titulo = "T2", artista = "Y" } } } }
		end
		return { Success = true, Body = { ok = true } }
	end
	local almacen = {}
	function almacen:GetAsync(k) if mundo.datosCaidos then error("x") end return copiar(mundo.guardado[k]) end
	function almacen:SetAsync(k, v) if mundo.datosCaidos then error("x") end mundo.guardado[k] = copiar(v) end
	function almacen:RemoveAsync(k) if mundo.datosCaidos then error("x") end mundo.guardado[k] = nil end
	function almacen:UpdateAsync(k, f)
		if mundo.datosCaidos then error("x") end
		local v = f(copiar(mundo.guardado[k]))
		if v ~= nil then mundo.guardado[k] = copiar(v) end
	end
	local P = { PlayerAdded = senal(), PlayerRemoving = senal() }
	function P:GetPlayers() return {} end
	function P:GetPlayerByUserId() return nil end
	local servicios = {
		MarketplaceService = M, HttpService = H, Players = P,
		DataStoreService = { GetDataStore = function() return almacen end },
		ReplicatedStorage = instancia("ReplicatedStorage"), SoundService = instancia("SoundService"),
		CollectionService = { GetTagged = function() return {} end },
		RunService = { IsStudio = function() return false end },
		TextService = { FilterStringAsync = function(_, texto) return { GetNonChatStringForBroadcastAsync = function() return texto end } end },
	}
	local game = { GetService = function(_, n) return assert(servicios[n], n) end }

	local porScript = {}
	-- Catálogo de la radio del juego (Shared/RadioDial), del que Config saca las emisoras.
	local shared = instancia("Folder", "Shared")
	shared.Parent = servicios.ReplicatedStorage
	local dial = instancia("ModuleScript", "RadioDial")
	dial.Parent = shared
	porScript[dial] = function()
		return { VOLUME = 0.4, stations = { { name = "RAGE", songs = { { track = "T", artist = "A", audio = "rbxassetid://5", gain = 2 } } } } }
	end
	local raiz = instancia("Folder", "LaCityMusica")
	local compartido = instancia("Folder", "Compartido")
	compartido.Parent = raiz
	local hechos = {}
	local avisos = {}
	local function correr(nombre, script)
		return FUENTES[nombre](script, game, function(s) return porScript[s]() end, task,
			{ new = function(c) return instancia(c) end }, comodin, comodin, comodin, comodin, comodin, comodin,
			function(t) table.insert(avisos, t) end)
	end
	local function modulo(nombre, padre)
		local s = instancia("ModuleScript", nombre)
		s.Parent = padre
		porScript[s] = function()
			if not hechos[nombre] then
				hechos[nombre] = correr(nombre, s)
				if nombre == "Config" then for k, v in cambios do hechos.Config[k] = v end end
			end
			return hechos[nombre]
		end
		return s
	end
	modulo("Config", compartido)
	local pases = modulo("Pases", raiz)
	modulo("Credito", raiz) modulo("Fichas", raiz) modulo("Servidor", raiz) modulo("Accesos", raiz) modulo("LastFm", raiz)
	local enviados = {}
	local principal = instancia("Script", "Principal")
	principal.Parent = raiz
	-- El evento remoto guarda lo último que recibió cada jugador.
	local crearReal = instancia
	instancia = function(c, n)
		local o = crearReal(c, n)
		if c == "RemoteEvent" then o.FireClient = function(_, p, e) enviados[p] = e if p.alRecibir then p.alRecibir(e) end end end
		return o
	end
	correr("Principal", principal)
	instancia = crearReal

	local yo = { avanzar = avanzar, M = M, H = H, P = P, avisos = avisos, enviados = enviados, pases = porScript[pases](), compartido = compartido, config = hechos.Config }
	function yo.entrar(uid) local p = instancia("Player") p.UserId = uid P.PlayerAdded:Fire(p) avanzar(1) return p end
	function yo.salir(p) P.PlayerRemoving:Fire(p) end
	function yo.hacer(p, n, d) avanzar(1) return compartido.Accion.OnServerInvoke(p, n, d) end
	function yo.cliente(p)
		instancia("PlayerGui", "PlayerGui").Parent = p
		P.LocalPlayer = p
		compartido.Accion.InvokeServer = function(_, n, d) return yo.hacer(p, n, d) end
		p.alRecibir = function(e) compartido.Estado.OnClientEvent:Fire(copiar(e)) end
		local s = instancia("Script", "Cliente") s.Parent = compartido
		task.spawn(function() correr("Cliente", s) end)
		local function buscar(o, t)
			for _, h in o:GetChildren() do
				if h.ClassName == "TextButton" and h.Visible and h.Text == t then return h end
				local r = buscar(h, t) if r then return r end
			end
			return nil
		end
		return {
			ver = function(t) return buscar(p, t) ~= nil end,
			textos = function()
				local r = {}
				local function rec(o) for _, h in o:GetChildren() do if h.Text then table.insert(r, h.ClassName .. ":" .. tostring(h.Text)) end rec(h) end end
				rec(p)
				return table.concat(r, " | ")
			end,
			pulsar = function(t) assert(buscar(p, t), "no está el botón " .. t).Activated:Fire() avanzar(1) end,
			abrir = function() p.PlayerGui.AbrirMusica.Event:Fire() avanzar(1) end,
		}
	end
	return yo
end

local function mundo(m)
	local r = { guardado = {}, pases = {}, precios = { [10] = 200, [20] = 200, [30] = 50, [40] = 900 },
		sonando = { vinculado = true, sonando = true, cancion = { titulo = "T", artista = "A", album = "D", progreso = 1, duracion = 100 } } }
	for k, v in m or {} do r[k] = v end
	return r
end
local BASE = { Servidor = "https://x", PaseSpotify = 10, PasesCanje = { { Id = 20, Nombre = "Garaje" }, { Id = 30, Nombre = "Claxon" }, { Id = 40, Nombre = "Caro" } },
	Emisoras = { { Nombre = "RAGE", Canciones = { { Audio = 7, Titulo = "R1", Artista = "RA" } } }, { Nombre = "House FM", Canciones = {} } } }
local function con(extra) local r = table.clone(BASE) for k, v in extra do r[k] = v end return r end

local total = 0
local function prueba(nombre, f) f() total += 1 print("ok  " .. nombre) end
local function igual(a, b) if a ~= b then error(`se esperaba {b} y salió {a}`, 2) end end

prueba("nadie compra sin aceptar el término ni sin conectar su cuenta", function()
	local w = mundo({ sonando = { vinculado = false } })
	local g = nuevo(con({ VentaAbierta = true }), w)
	local p = g.entrar(1)
	g.hacer(p, "comprar") igual(#g.M.ofrecidos, 0)
	igual((g.hacer(p, "aceptar", 1)), true)
	g.hacer(p, "comprar") igual(#g.M.ofrecidos, 0)
	w.sonando = mundo().sonando
	g.avanzar(31) igual(g.enviados[p].puedeComprar, true)
	g.hacer(p, "comprar") igual(#g.M.ofrecidos, 1)
end)
prueba("con la venta cerrada no se ofrece el pase", function()
	local g = nuevo(con({}), mundo())
	local p = g.entrar(1)
	g.hacer(p, "aceptar", 1) g.hacer(p, "comprar") igual(#g.M.ofrecidos, 0)
end)
prueba("el crédito usa lo que costaba al comprar y se da una sola vez", function()
	local w = mundo()
	local g = nuevo(con({ VentaAbierta = true }), w)
	local p = g.entrar(1)
	w.pases[1] = { [10] = true }
	g.M.PromptGamePassPurchaseFinished:Fire(p, 10, true)
	igual(w.guardado.jugador_1.compra, 200)
	g.salir(p)
	w.precios[10] = 999
	for _ = 1, 3 do
		local g2 = nuevo(con({ SpotifyRetirado = true }), w)
		local p2 = g2.entrar(1)
		igual(g2.enviados[p2].credito, 200) igual(g2.enviados[p2].acceso, false)
	end
end)
prueba("quien no compró (o solo probó gratis) no recibe crédito", function()
	local w = mundo()
	local g = nuevo(con({ Testers = { 1 } }), w)
	local p = g.entrar(1)
	g.M.PromptGamePassPurchaseFinished:Fire(p, 10, true)
	igual(w.guardado.jugador_1, nil)
	local g2 = nuevo(con({ SpotifyRetirado = true, Testers = { 1 } }), w)
	igual(g2.enviados[g2.entrar(1)].credito, 0)
end)
prueba("reclama otro pase del mismo valor y sirve en otro servidor", function()
	local w = mundo({ pases = { [1] = { [10] = true } } })
	local g = nuevo(con({ SpotifyRetirado = true }), w)
	local p = g.entrar(1)
	igual((g.hacer(p, "reclamar", 40)), false)
	igual((g.hacer(p, "reclamar", 999)), false)
	igual((g.hacer(p, "reclamar", 20)), true)
	igual((g.hacer(p, "reclamar", 30)), false)
	igual(g.pases.tiene(p, 20), true)
	g.salir(p)
	local g2 = nuevo(con({ SpotifyRetirado = true }), w)
	igual(g2.pases.tiene(g2.entrar(1), 20), true)
end)
prueba("si sobra crédito, se conserva; con reembolso no se reclama", function()
	local w = mundo({ pases = { [1] = { [10] = true } } })
	local g = nuevo(con({ SpotifyRetirado = true }), w)
	local p = g.entrar(1)
	g.hacer(p, "reclamar", 30) igual(g.enviados[p].credito, 150)
	w.pases[1] = {}
	w.precios[20] = 100
	igual((g.hacer(p, "reclamar", 20)), false)
	igual(g.enviados[p].credito, 150)
end)
prueba("si falla el guardado, el crédito llega cuando vuelve", function()
	local w = mundo({ pases = { [1] = { [10] = true } } })
	w.datosCaidos = true
	local g = nuevo(con({ SpotifyRetirado = true }), w)
	local p = g.entrar(1)
	g.avanzar(20) w.datosCaidos = false g.avanzar(120)
	igual(g.enviados[p].credito, 200)
end)
prueba("una caída corta avisa, no da crédito y se recupera", function()
	local w = mundo({ pases = { [1] = { [10] = true } } })
	local g = nuevo(con({}), w)
	local p = g.entrar(1)
	w.httpCaido = true g.avanzar(100)
	igual(g.enviados[p].caido, true) igual(g.enviados[p].credito, 0)
	w.httpCaido = false g.avanzar(100)
	igual(g.enviados[p].caido, false) igual(g.enviados[p].sonando, true)
end)
prueba("pantalla: término, controles, caída y radio", function()
	local w = mundo()
	local g = nuevo(con({ Testers = { 1 } }), w)
	local p = instancia("Player") p.UserId = 1
	local c = g.cliente(p)
	g.P.PlayerAdded:Fire(p) g.avanzar(1)
	c.abrir()
	assert(c.ver("Acepto") and not c.ver("Pausa"))
	igual((g.hacer(p, "controlar", "pausar")), false)
	c.pulsar("Acepto")
	c.pulsar("Pausa")
	igual(g.H.pedidos[#g.H.pedidos].Headers["x-lacity-clave"], "secreto")
	w.httpCaido = true g.avanzar(60)
	assert(c.ver("RAGE") and c.ver("House FM (pronto)"))
	c.pulsar("RAGE") c.pulsar("Guardar")
	assert(c.ver("Mis favoritas (1)") and c.ver("Quitar"))
	c.pulsar("Mis favoritas (1)") c.pulsar("Apagar") c.pulsar("Cerrar")
end)
prueba("pantalla: reclamar con crédito", function()
	local w = mundo({ pases = { [1] = { [10] = true } } })
	local g = nuevo(con({ SpotifyRetirado = true }), w)
	local p = instancia("Player") p.UserId = 1
	local c = g.cliente(p)
	g.P.PlayerAdded:Fire(p) g.avanzar(1)
	c.abrir()
	assert(not c.ver("Spotify"))
	c.pulsar("Crédito") c.pulsar("Garaje · 200")
	assert(c.ver("Garaje: reclamado"))
end)
prueba("las emisoras salen del catálogo de la radio del juego", function()
	local g = nuevo({}, mundo())
	local rage = g.config.Emisoras[1]
	igual(rage.Nombre, "RAGE")
	igual(rage.Canciones[1].Audio, 5)
	igual(rage.Canciones[1].Volumen, 0.8)
	igual(#g.config.Emisoras[2].Canciones, 0)
end)
prueba("desbloquear: pedir acceso y que un admin lo dé", function()
	local w = mundo()
	local g = nuevo(con({ Admins = { 9 } }), w)
	local p = instancia("Player") p.UserId = 2 p.DisplayName = "Dev"
	local c = g.cliente(p)
	g.P.PlayerAdded:Fire(p) g.avanzar(1)
	c.abrir()
	-- Spotify está oculto para quien no es tester: ni pestaña ni «Desbloquear».
	assert(not c.ver("Spotify") and not c.ver("Desbloquear") and c.ver("Mi música"))
	igual((g.hacer(p, "solicitar")), true) -- el sistema sigue ahí, listo para cuando se abra
	assert(w.guardado.accesos.solicitudes["2"], "no se guardó la solicitud")
	local a = g.entrar(9)
	igual((g.hacer(p, "decidir", { id = 2, dar = true })), false) -- solo un admin
	igual((g.hacer(a, "decidir", { id = 2, dar = true })), true)
	assert(w.guardado.accesos.ids["2"] and not w.guardado.accesos.solicitudes["2"])
end)
prueba("mi música: Last.fm para todos", function()
	local w = mundo()
	local g = nuevo(con({}), w)
	local p = instancia("Player") p.UserId = 3
	local c = g.cliente(p)
	g.P.PlayerAdded:Fire(p) g.avanzar(1)
	c.abrir()
	assert(c.ver("Guardar") and not c.ver("Spotify"))
	igual((g.hacer(p, "lastfm", "a b")), false)
	igual((g.hacer(p, "lastfm", "nadie")), false)
	igual(w.guardado.lastfm_3, nil)
	igual((g.hacer(p, "lastfm", "caleb_1")), true)
	igual(w.guardado.lastfm_3, "caleb_1")
	g.avanzar(1)
	igual(g.enviados[p].lastfm.cancion.titulo, "Tema LF")
	igual(p:GetAttribute("MusicaPropia"), true)
	igual(p:GetAttribute("MusicaAhora"), "Tema LF · Art")
	assert(c.ver("Cambiar usuario"))
	c.pulsar("Cambiar usuario")
	igual(w.guardado.lastfm_3, nil)
	assert(c.ver("Guardar"))
end)
prueba("mi música en prueba: sin clave de Last.fm suena la radio", function()
	local w = mundo()
	w.sinLastfm = true
	local g = nuevo(con({}), w)
	local p = instancia("Player") p.UserId = 4
	local c = g.cliente(p)
	g.P.PlayerAdded:Fire(p) g.avanzar(1)
	c.abrir()
	assert(not c.ver("Guardar") and c.ver("R1  ·  RA"), c.textos())
	c.pulsar("R1  ·  RA")
	assert(c.ver("Saltar"))
	igual(p:GetAttribute("MusicaPropia"), true)
	igual(p:GetAttribute("MusicaAhora"), "R1 · RA")
end)
prueba("playlists: abrir una, ponerla en aleatorio y elegir canción", function()
	local w = mundo({ pases = { [1] = { [10] = true } } })
	local g = nuevo(con({}), w)
	local p = instancia("Player") p.UserId = 1
	local c = g.cliente(p)
	g.P.PlayerAdded:Fire(p) g.avanzar(1)
	c.abrir()
	c.pulsar("Acepto")
	g.avanzar(1)
	c.pulsar("Mía   ·   2")
	g.avanzar(1)
	c.pulsar("▶  Aleatorio")
	local function ultimoPoner()
		for i = #g.H.pedidos, 1, -1 do
			if g.H.pedidos[i].Url:find("poner") then return g.H.pedidos[i].Body end
		end
		return ""
	end
	assert(ultimoPoner():find("aleatorio=true") and ultimoPoner():find("aaaaaaaaaa"), ultimoPoner())
	c.pulsar("T2  ·  Y")
	assert(ultimoPoner():find("posicion=1"), ultimoPoner())
	c.pulsar("‹  Volver")
	assert(not c.ver("DJ"))
end)
print(`{total} pruebas pasaron`)
