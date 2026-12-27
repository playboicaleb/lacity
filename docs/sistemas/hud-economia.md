# HUD, economía y trabajos

- `HudController`: arriba a la derecha estrellas (atributo `Wanted` 0-5, ocultas si 0), banco
  (`Bank`, blanco) y efectivo (`Money`, verde); botones de admin (Generar coche).
  Avisos abajo en el centro. Minimapa SIEMPRE a la vista (a pie y en coche): en PC abajo a la
  izquierda y grande (270×156, como pidió Caleb); en móvil arriba a la izquierda (170×104) para no
  tapar el joystick. ViewportFrame que gira con la cámara, con el mismo dibujo que el mapa completo.
  Tocarlo abre el mapa completo.
- Mapa completo y GPS (`MapaController`, Caleb 2026-12-27): se abre con **M** (Select en mando) o
  tocando el minimapa. Diseño propio y limpio: agua azul translúcida (se ve el juego desenfocado
  detrás), ciudad gris claro, colinas verdes, playa arena, calles blancas, edificios azul grisáceo y
  los **entrables oscuros** (atributo `Entrable` de la Memoria). Arrastrar = mover, rueda/pellizco/
  botones = zoom, ◎ = centrar. **Tocar o clic = destino**: se pega a la calle más cercana y la ruta
  rosa va **solo por calles** (`Shared/Mapa/Grafo`, A* sobre el grafo de calles). Al llegar se quita.
  Sin iconos de
  lugares todavía (Caleb). La cámara Seguir/Libre del coche pasó de M a **N**.
  Publicado (PR 212). v2 (Caleb: «se parece demasiado a GTA», «se tiene que poder manejar con el
  mapa abierto», «el fondo es muy invasivo»): estilo propio de La City (crema, playa dorada, colinas
  salvia, calles con borde tostado, edificios melocotón, entrables vino, ruta naranja, placa
  «LA CITY»); sin oscurecer ni desenfocar, mar transparente y ciudad al 60 %; no bloquea controles
  (ScreenGui por debajo del HUD y de los controles táctiles) y sigue al jugador hasta que lo
  arrastras (◎ vuelve a seguir). En mando solo Select (abrir) y cruceta abajo (zoom). Minimapa
  redondo con aro naranja, jugador en el centro y «N» que gira por el aro.
- Datos del mapa en `ReplicatedStorage` (el cliente no tiene todo el mapa por el streaming):
  `MiniMap` y `MiniMapCruces` (calles y cruces, de MapService), `MapaFondo` (rejilla de 32 studs:
  agua, arena, colina, ciudad; por tramos) y `MapaEdificios` (huella y si es entrable), de
  `MapaService`. Medido en servidor real: 749 nodos, 774 aristas, ~2.700 rectángulos de suelo,
  ruta en < 1 ms. Las capas se dibujan diminutas en el visor (escala 0,003 / 0,01) para que la
  profundidad no parpadee.
- `DataService`: guardado con bloqueo de sesión. En Studio: activar acceso a API Services.
- `EconomyService`: único sitio donde cambia el dinero. Precios en `Config/Economy.luau`.
- `JobService`: trabajo de taxi, QUITADO del juego (Caleb, 2026-12-27): no arranca y no tiene botón; el código se queda.
- Siguiente: robos (edificios con etiqueta "Special"), policía NPC, propiedades. Ver `docs/estado.md`.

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
