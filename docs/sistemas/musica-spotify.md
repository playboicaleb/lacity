# Spotify en LaCity (versión de prueba)

El jugador ve y controla desde LaCity la música que suena en su propia app de Spotify. El audio no sale del juego. La radio de LaCity es gratis para todos y queda como respaldo.

## Estado al 25 de diciembre de 2026

- Hecho: código del servidor y de Roblox, probado solo con Spotify y Roblox simulados. El servidor está publicado en el Cloudflare de Caleb (worker `lacity-musica`) con `CLAVE_FIRMA` puesta. Comprobado: responde, acepta las claves y crea invitaciones.
- Los cinco secretos ya están puestos en Cloudflare, todos ocultos. Spotify acepta los de la app; falta confirmar el Redirect URI del paso 1. `CLAVE_ROBLOX` y `CLAVE_ADMIN` están en `privado/claves-lacity.txt`, fuera del zip.
- Falta crear el secreto `LACITY_MUSICA` en Roblox (paso 3).
- Instalado en el repo (rama `claude/project-thread-nboqb7`), sin fusionar. Faltan los testers, los ID de los pases y comprobar qué coches tienen pieza de pantalla.
- Falta probarlo en Studio y con una cuenta real de Spotify.
- Lo que pidió Caleb: Spotify como gamepass, un término que el jugador acepta antes, crédito para reclamar otro gamepass del mismo valor si Spotify lo apaga, y otras formas de escuchar música.

## Antes de abrirlo al público

- **Spotify** prohíbe usar su plataforma para hacer juegos, y su nivel Personal es solo para proyectos no comerciales: el dueño de la app y hasta 5 personas más. Para abrirlo a todos hace falta el nivel Business, que pide una empresa registrada y que Spotify apruebe la integración. El término que acepta el jugador no reemplaza ese permiso. Tampoco se pueden hacer productos dirigidos a niños.
  Fuentes: https://developer.spotify.com/policy.md y https://developer.spotify.com/personal/documentation/web-api/concepts/access-tiers.md
- **Roblox** prohíbe mandar jugadores a una página externa desde el juego. Por eso el enlace para conectar Spotify nunca aparece en LaCity: se manda en privado a cada tester.
  Fuente: https://about.roblox.com/community-standards
- **Música con licencia de Roblox:** según una cita de sus términos en el foro, no se puede cobrar por escuchar una canción específica. Por eso la radio es gratis.
  Fuente: https://devforum.roblox.com/t/music-on-roblox-tos-rule/3305661

Por eso `VentaAbierta` viene en `false`.

## 1. App de Spotify

1. En https://developer.spotify.com/dashboard crea una app. La cuenta dueña necesita Premium.
2. En Redirect URI pon `https://lacity-musica.demenciaemail.workers.dev/callback`.
3. En User Management agrega a cada tester.
4. Guarda el Client ID y el Client Secret. No los mandes por chat ni los pongas en Roblox.

## 2. Servidor (Cloudflare)

Ya está publicado en https://lacity-musica.demenciaemail.workers.dev. Los secretos ya están puestos. Si hay que cambiar alguno:

1. En https://dash.cloudflare.com abre Workers & Pages > lacity-musica > Settings > Variables and Secrets.
2. Cámbialo, siempre de tipo Secret, y publica el cambio:
   - `SPOTIFY_CLIENT_ID` y `SPOTIFY_CLIENT_SECRET`: los de tu app de Spotify.
   - `CLAVE_ROBLOX` y `CLAVE_ADMIN`: largas, al azar y distintas entre sí. Si cambias `CLAVE_ROBLOX`, cámbiala también en Roblox.

`CLAVE_FIRMA` ya está puesta; no la cambies. Para publicar una versión nueva del código: `npm install` y `npx wrangler deploy` en `tools/musica/servidor`.

## 3. Roblox (ya está en el repo)

El código vive en el repo y Rojo lo monta solo; ya no hace falta arrastrar el `.rbxmx`.

- `src/musica/` → `ServerScriptService.LaCityMusica` (servidor, crédito, fichas, pases). Al arrancar, `Principal` mueve `Compartido` a `ReplicatedStorage.LaCityMusica`.
- `src/client/Musica.client.luau` → botón «Música», término, pestañas Spotify/Radio/Crédito y pantalla del carro.
- `Compartido/Config.luau`: testers, ID del pase, `VentaAbierta` (en `false`), canje. Las emisoras **RAGE, Late Night FM y House FM** salen del catálogo de la radio del juego (`src/shared/RadioDial.luau`, el de Radio Studio), así que no hay que copiar canciones.
- Mientras suena la radio de Música o Spotify, la radio del coche se calla (atributo `MusicaPropia` del jugador, lo lee `RadioController`).
- Pantalla del carro: `VehicleService` pone la etiqueta `PantallaMusica` al crear cada coche, a la pieza con el atributo `PantallaMusica` o, si no hay, a la primera cuyo nombre tenga pantalla/screen/display/navi/monitor. Si un coche no tiene pieza así, no sale pantalla. Si la música sale por el lado equivocado, cambia `CaraPantalla`.
- Secreto: Creator Dashboard > La City Test > Secrets > `LACITY_MUSICA` (dominio `lacity-musica.demenciaemail.workers.dev`). Para Studio, el mismo en Local Secrets. Nunca en un script.
- Allow HTTP Requests activado en la experiencia.
- Donde LaCity revise un gamepass, usa `Pases.tiene(player, id)` (`ServerScriptService.LaCityMusica.Pases`) para que valgan los reclamados con crédito.

## Desbloquear (versión de prueba, sin cobro)

- Spotify es una casilla verde (♫) al final de las emisoras de la radio del carro. Ya no hay botón «Música» suelto.
- Quien no tiene acceso ve una tarjeta tipo gamepass «Spotify en tu carro · Gratis», toca Desbloquear, lee 5 pasos y pulsa «Pedir acceso».
- Los admins (`Config.Admins`) ven en la pestaña Spotify «Piden acceso» con Dar acceso / Descartar. Cupo `Config.MaxAccesos` (5). Se guarda en DataStore (`Accesos.luau`), llega a todos los servidores en menos de 1 min.
- Al dar acceso hay que añadir su correo en User Management de la app de Spotify y mandarle su enlace de /admin en privado. Nada de enlaces ni QR dentro del juego (reglas de Roblox).

## 4. Invitar a un tester

Entra a `https://lacity-musica.demenciaemail.workers.dev/admin`, escribe tu `CLAVE_ADMIN` y el ID de Roblox del tester, y mándale el enlace en privado. Sirve 24 horas.

## Si Spotify lo apaga

1. Quita el pase de Spotify de la venta en Roblox.
2. Pon `SpotifyRetirado = true` en Config, publica y reinicia los servidores.
3. Cada comprador recibe el crédito al entrar, una sola vez, por el precio que tenía el pase cuando se registró su compra. Lo usa en la pestaña Crédito con los pases de `PasesCanje`.

Esto funciona aunque Spotify y tu servidor estén apagados. Una caída corta no da crédito: solo ofrece la radio.

No actives pruebas gratis ni optimización de precios en este pase: el crédito usa el precio normal, no uno personalizado.

## Pruebas

`npm test` en `tools/musica/servidor`, y `python3 tools/musica/probar.py RUTA_DE_LUAU` para la parte de Roblox. Las dos usan Spotify y Roblox simulados. Falta probarlo en Studio y con una cuenta real.

## Ajustes 2026-12-26
- Consulta a Spotify cada 2 s (antes 5) y caché del servidor de 1 s; tras cada botón se mira a los 0,4 y 1,5 s.
- Pausa/Seguir cambia en pantalla al instante; Atrás/Saltar no bloquean.
- El contador usa `cancion.momento` (hora de la lectura en el servidor) con `workspace:GetServerTimeNow()`.
- Si Spotify responde 404 (sin dispositivo activo), el worker elige uno de `/me/player/devices` y repite.
- DJ quitado: la API de Spotify no deja ponerlo desde otras apps.
- Testers: corocotiki19 (8994184117) y duphreeh (5159508154).
- El worker solo cambia de dispositivo a un teléfono (antes podía mandar la música a una TV). El menú muestra «● Conectado · suena en …» y avisa si no suena en el teléfono; sin conexión, «○ No conectado».

## Mi música (Last.fm) para todos — 2026-12-26
- Decisión de Caleb: Spotify solo para testers y OCULTO para el resto (ni pestaña ni «Desbloquear»); el código de venta/acceso sigue, listo para cuando Spotify dé el acceso ampliado (`VentaAbierta`).
- Para todos: pestaña «Mi música». El jugador guarda su usuario de Last.fm (DataStore `LaCityMusica_v1`, clave `lastfm_<id>`) y el juego muestra lo que suena en su app (Spotify, Apple Music…). Solo lectura: pausa y salta desde su app. Consulta cada 10 s (`src/musica/LastFm.luau`), títulos filtrados con TextService.
- Worker: `GET /v1/lastfm/<usuario>` (clave del juego) → `user.getrecenttracks`; caché 8 s. Necesita el secreto `LASTFM_KEY` en Cloudflare (clave gratis de https://www.last.fm/api/account/create); sin él responde `sin_clave`.
- Casilla ♫ de la radio: verde = Spotify (testers), amarilla = Mi música (atributo `SpotifyTester`).
- Modo prueba (pedido de Caleb, 2026-12-26): mientras el worker no tenga `LASTFM_KEY`, «Mi música» deja elegir cualquier canción de la radio del juego (Atrás/Pausa/Saltar). El servidor comprueba cada 5 min (`LastFm.comprobar`) y pasa solo a Last.fm en cuanto está la clave; no hay que tocar código.
