# HUD, economía y trabajos

- `HudController`: arriba a la derecha estrellas (atributo `Wanted` 0-5, ocultas si 0), banco
  (`Bank`, blanco) y efectivo (`Money`, verde); botones de admin (Generar coche, Trabajo: taxi).
  Avisos abajo en el centro. Minimapa abajo a la izquierda solo en coche: ViewportFrame con cámara
  cenital, calles de `ReplicatedStorage.MiniMap` (StringValue "x1,z1,x2,z2,ancho;" de MapService).
- `DataService`: guardado con bloqueo de sesión. En Studio: activar acceso a API Services.
- `EconomyService`: único sitio donde cambia el dinero. Precios en `Config/Economy.luau`.
- `JobService`: trabajo de taxi (destinos en `Config/Locations.luau`).
- Siguiente: robos (edificios con etiqueta "Special"), policía NPC, propiedades. Ver `docs/estado.md`.

## Sprint
Mantener Mayús o alternar con L3 o el botón táctil Correr. SprintController
envía solo el personaje y la intención. SprintService comprueba el personaje
y aplica la velocidad de Config/Movement. Se cancela al sentarse, perder foco,
abrir el chat o reaparecer. El ajuste inicial de 25 studs/s está por confirmar.
