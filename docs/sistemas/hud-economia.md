# HUD, economía y trabajos

- `HudController`: arriba a la derecha estrellas (atributo `Wanted` 0-5, ocultas si 0), banco
  (`Bank`, blanco) y efectivo (`Money`, verde); botones de admin (Generar coche, Trabajo: taxi).
  Avisos abajo en el centro. Minimapa abajo a la izquierda solo en coche: ViewportFrame con cámara
  cenital, calles de `ReplicatedStorage.MiniMap` (StringValue "x1,z1,x2,z2,ancho;" de MapService).
- `DataService`: guardado con bloqueo de sesión. En Studio: activar acceso a API Services.
- `EconomyService`: único sitio donde cambia el dinero. Precios en `Config/Economy.luau`.
- `JobService`: trabajo de taxi (destinos en `Config/Locations.luau`).
- Siguiente: robos (edificios con etiqueta "Special"), policía NPC, propiedades. Ver `docs/estado.md`.
