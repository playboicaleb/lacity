# HUD, economía y trabajos

- `HudController`: arriba a la derecha estrellas (atributo `Wanted` 0-5, ocultas si 0), banco
  (`Bank`, blanco) y efectivo (`Money`, verde); botones de admin (Generar coche).
  Avisos abajo en el centro. Minimapa SIEMPRE a la vista (a pie y en coche). En PC y consola abajo a la
  izquierda (270×156) con la velocidad encima. En el CELULAR también abajo a la izquierda (170×104), como el primer minimapa, con
  la velocidad encima; NO se queda con los toques (Active = false) para que el joystick funcione encima,
  y el mapa completo se abre tocando la placa «LA CITY» (Caleb 2026-12-28; antes tapaba el joystick). Sin «N» (Caleb la quitó). ViewportFrame que gira con la cámara, con el mismo dibujo que el mapa completo.
  Tocarlo abre el mapa completo.
- Mapa completo y GPS (`MapaController`, Caleb 2026-12-27): se abre con **M** (Select en mando) o
  tocando el minimapa. Diseño propio y limpio: agua azul translúcida (se ve el juego desenfocado
  detrás), ciudad gris claro, colinas verdes, playa arena, calles blancas, edificios azul grisáceo y
  los **entrables oscuros** (atributo `Entrable` de la Memoria). Arrastrar = mover, rueda/pellizco/
  botones = zoom, ◎ = centrar. **Tocar o clic = destino**: se pega a la calle más cercana y la ruta
  rosa va **solo por calles** (`Shared/Mapa/Grafo`, A* sobre el grafo de calles). Al llegar se quita.
  Sin iconos de
  lugares todavía (Caleb). La cámara Seguir/Libre del coche pasó de M a **N**.
  Publicado (PR 212). v2 (PR 214, Caleb): se maneja con el mapa abierto (no bloquea controles,
  ScreenGui por debajo del HUD y de los controles táctiles, sigue al jugador; ◎ vuelve a seguir),
  sin oscurecer ni desenfocar, pero SÓLIDO. Colores de aurora boreal con el azul de base: de noche
  la paleta A (azul marino, calles azul hielo) y de día la B (azul hielo, calles blancas), según
  `Lighting.ClockTime`. Bordes con degradado azul-verde que se mueve, placa «LA CITY». Minimapa
  RECTANGULAR (Caleb no lo quiere redondo) con el jugador en el centro y una «N» que recorre el
  borde. En mando solo Select (abrir) y cruceta abajo (zoom).
- Datos del mapa en `ReplicatedStorage` (el cliente no tiene todo el mapa por el streaming):
  `MiniMap` y `MiniMapCruces` (calles y cruces, de MapService), `MapaFondo` (rejilla de 32 studs:
  agua, arena, colina, ciudad; por tramos) y `MapaEdificios` (huella y si es entrable), de
  `MapaService`. Medido en servidor real: 749 nodos, 774 aristas, ~2.700 rectángulos de suelo,
  ruta en < 1 ms. Las capas se dibujan diminutas en el visor (escala 0,001 mapa / 0,003 minimapa)
  y la cámara del visor NUNCA debe quedar lejos (≤ ~15 studs): a 32 studs el iPhone fundía las capas
  y el suelo no salía (minimapa todo azul entre calles, 2026-12-28). El suelo se vuelve a medir a los
  20, 65 y 155 s por si otro servicio aún escribía terreno.
- `DataService`: guardado con bloqueo de sesión. En Studio: activar acceso a API Services.
- `EconomyService`: único sitio donde cambia el dinero. Precios en `Config/Economy.luau`.
- `JobService`: trabajo de taxi, QUITADO del juego (Caleb, 2026-12-27): no arranca y no tiene botón; el código se queda.
- Siguiente: robos (edificios con etiqueta "Special"), policía NPC, propiedades. Ver `docs/estado.md`.

## Ajustes y misiones
Caleb, 2026-12-28. Maquetas en la carpeta del proyecto `ajustes/`.
- `AjustesController`: botón redondo ⚙ a la derecha de la barra de Roblox (`GuiService.TopbarInset`,
  negro al 17 % de transparencia, 44 de alto como los de Roblox). Mando: Y abre/cierra, B cierra.
- Menú AJUSTES > Misiones: pestañas Historia (1-8), Golpes (máx. provisional 8), Creativo (hasta 32),
  Guardadas (las de Creativo que guardas). Cada pestaña = carpetas (conjuntos) con imagen; dentro,
  lista a la izquierda e imagen grande de la misión con premio y botón Iniciar / Repetir / Salir.
- Catálogo en `Config/Misiones.luau` (conjuntos, `requiere`, premio, tipo online/actividad,
  `repetible`, `pagaAlRepetir`, `imagen`). Lógica de cada misión en `src/server/Misiones/<modulo>`
  con `iniciar(ctx)` (`ctx.objetivo`, `ctx.completar`, `ctx.salir`) que devuelve su limpieza.
- `MisionService`: valida desbloqueos, paga dinero (EconomyService) y XP (atributo `XP`), guarda
  veces completadas (`DataService` v2: `xp`, `misiones`, `guardadas`). Salir o irse = sin progreso.
  Actividad: `ReserveServer` + `TeleportAsync` con `TeleportData.actividad`; ese servidor la arranca
  sola y al acabar devuelve al mundo (no funciona en Studio).
- The Guest · Prólogo es de PRUEBA: marca verde 120 studs delante; llegar la completa.
- Imágenes: `tools/misiones/*.jpg`; con el archivo `tools/misiones/subir` el workflow Misiones
  las sube y escribe los ids en el log. Siempre prueba el sistema en una versión guardada.
- Pantalla de carga (`src/first`, ReplicatedFirst): negro, «Iverion Studios» se desvanece y luego
  «Rob a Car» con barrita abajo y el porcentaje encima entre corchetes «[ 64% ]»; mínimo ~6 s aunque ya esté cargado. En servidores de actividad
  solo «Rob a Car».

## Ágil
Mantener Mayús o alternar con Correr. Ctrl alterna la órbita de hombro.
En mando, pulsar L3 alterna correr y caminar. Si Roblox no detecta L3, usar ↑
sin un menú seleccionado. La inclinación del stick solo controla el movimiento.
Al pulsar en mando, «Sprint…» indica la petición. «Sprint activado» confirma
que el servidor la recibió. Al agotarse se muestra «Recuperando energía».
SprintService aplica en servidor el ritmo de 12/28 studs/s, aceleración 44 y
frenada 75. Agile usa velocidad horizontal observada, sin aceptar velocidades ni
energía del cliente. La barra se consume en 18 segundos efectivos en suelo,
descansa 0,65 s antes de recargar y vuelve a habilitar el sprint al 35 %.
Al perder foco, abrir el menú o sentarse se interrumpe el sprint.
[Fuente y controles del laboratorio](https://github.com/playboicaleb/lacity/tree/7349ba06b695fef9dbc5ba81e2c4678af9d7bb04/docs/laboratorio).
