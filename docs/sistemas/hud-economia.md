# HUD, economía y trabajos

- `HudController`: arriba a la derecha estrellas (atributo `Wanted` 0-5, ocultas si 0), banco
  (`Bank`, blanco) y efectivo (`Money`, verde); botones de admin (Generar coche).
  Avisos abajo en el centro. Minimapa abajo a la izquierda solo en coche: ViewportFrame con cámara
  cenital, calles de `ReplicatedStorage.MiniMap` (StringValue "x1,z1,x2,z2,ancho;" de MapService).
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
