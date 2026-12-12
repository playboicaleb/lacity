# HUD, economía y trabajos

- `HudController`: arriba a la derecha estrellas (atributo `Wanted` 0-5, ocultas si 0), banco
  (`Bank`, blanco) y efectivo (`Money`, verde); botones de admin (Generar coche, Trabajo: taxi).
  Avisos abajo en el centro. Minimapa abajo a la izquierda solo en coche: ViewportFrame con cámara
  cenital, calles de `ReplicatedStorage.MiniMap` (StringValue "x1,z1,x2,z2,ancho;" de MapService).
- `DataService`: guardado con bloqueo de sesión. En Studio: activar acceso a API Services.
- `EconomyService`: único sitio donde cambia el dinero. Precios en `Config/Economy.luau`.
- `JobService`: trabajo de taxi (destinos en `Config/Locations.luau`).
- Siguiente: robos (edificios con etiqueta "Special"), policía NPC, propiedades. Ver `docs/estado.md`.

## Ágil
Mantener Mayús o alternar con L3, cruceta arriba o Correr. Ctrl alterna la órbita de hombro.
L3 se lee directamente en InputBegan. La cruceta respeta la selección de menús.
Al pulsar en mando, «Sprint…» indica la petición. «Sprint activado» confirma
que el servidor la recibió. Al agotarse se muestra «Recuperando energía».
SprintService aplica en servidor el ritmo de 12/28 studs/s, aceleración 44 y
frenada 75. Agile usa velocidad horizontal observada, sin aceptar velocidades ni
energía del cliente. La barra se consume en 18 segundos efectivos en suelo,
descansa 0,65 s antes de recargar y vuelve a habilitar el sprint al 35 %.
Al perder foco, abrir el menú o sentarse se interrumpe el sprint.
[Fuente y controles del laboratorio](https://github.com/playboicaleb/lacity/tree/7349ba06b695fef9dbc5ba81e2c4678af9d7bb04/docs/laboratorio).

El servidor conserva el estado de Ágil si CharacterAdded se adelanta a la entrada
del modelo en Workspace. Una petición válida del personaje actual también puede
inicializarlo. CharacterRemoving y PlayerRemoving liberan el estado y la conexión
del asiento. Para comprobarlo en PS5, pulsar L3 al caminar, soltar, volver a pulsar
para andar y repetir con ↑ al reaparecer y después de salir del coche.
