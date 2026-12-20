# LaCity Water Physics Lab

Arranque de esta rama en Studio con Play, cuenta SkyDev y un probador. Water Lab en la segunda fila a la izquierda, 52 píxeles por debajo del margen seguro. Para recuperar la pista cambiar WaterLab por PhysicsLab y WaterLabController por PhysicsLabController en ambos init. Los módulos originales siguen intactos. Sin descargas de tienda.

## Aceptación pendiente en Studio
1. Entrar a pie, caminar por la playa hasta nadar y sumergirse con los controles nativos R15. Probar reaparición y regreso a Ciudad. Verificar que desaparecen piezas y agua a Y 2200.
2. Pilotar lancha, acelerar, virar y cambiar de motor y preset. Salir del asiento antes de regenerar. Generar caja en el puerto. Río aplica corriente y Lago reduce oleaje, ambos en la misma cuenca.
3. Generar Open-Tire y usar Manejar. Acelerar recto hacia la rampa. Comprobar spray, Flooded, corte de tracción incluso manteniendo gas, pérdida de velocidad y hundimiento. Salir del asiento, nadar, reiniciar.
4. Repetir en iPhone, Mac y PC desde Navegar con igual cámara y preset. Registrar FPS, memoria total del cliente y coste medio por actualización de malla tras estabilizar. Objetos cuenta entidades de prueba. Los tiempos de Luau CLI no estiman FPS ni miden GPU.

## Diseño y límites
Terrain aporta agua y natación en los tres modos. Gerstner usa tres trenes y LaCity el JONSWAP discreto de ocho bandas de Physics/Ocean sin FFT. La malla local presenta las crestas y la flotación de lancha y caja usa la misma función en el servidor. Los valles quedan recortados. Nadador y coche dependen del volumen nativo. Sin memoria o permiso de EditableMesh queda Terrain visible y la física sigue activa. Calidad cambia radio y cadencia, sin modificar física. El tono, transparencia y espuma actúan en las crestas. Viento modifica deriva. Tormenta modifica el oleaje, sin lluvia. Cuenca temporal de 1536 studs por lado, sin horizonte infinito. Medir generación de Terrain y replicación antes de ampliar. El retorno de seguridad a 740 studs protege al jugador.

## Referencias consultadas
- [Infinite Ocean](https://devforum.roblox.com/t/4906646) anuncia MIT, Actors y menor frecuencia distante. [Simulated Ocean](https://devforum.roblox.com/t/3562339) combina Gerstner y malla. Evaluar ambos después de medir el coste de la malla local.
- [Phillips](https://github.com/Icy-Monster/Phillips-Ocean) MIT usa FFT y normales dinámicas. [JONSWAP](https://github.com/howhow2315/JONSWAP-Ocean) MIT explora huesos, EditableMesh e imágenes, con desarrollo detenido según su autor. Reutilizamos el espectro existente de LaCity para evitar una segunda infraestructura.
- [Optimized](https://devforum.roblox.com/t/3236817) advierte que la entrada original está desactualizada. [Devoted](https://devforum.roblox.com/t/5029577) describe un sistema integrado sin que se haya comprobado permiso de redistribución. [SurfWaves](https://devforum.roblox.com/t/4578273) muestra variantes con huesos. No importamos recursos externos ni extrapolamos sus FPS.
- Sin verificación de técnicas internas de Rockstar. Pendientes horizonte, rompiente, efectos submarinos, clima y hora, río y lago separados, evaluación de Actors y batching, y validación multijugador previa a cualquier integración urbana.

## Revisión tras v235 · codex/water-contact
Cuarto modo Infinite Ocean de KashTheKing, [fuente MIT](https://github.com/KashTheKing/library/tree/32376378c512a26ec0612cacd4d7031dfe33e3d2/packages/src/Ocean) en Vendor con licencia. Sin autoarranque del plugin. InfiniteLab inicia Waves y el renderer local con su ciclo Preview/StopPreview. Nivel visual 1,5 studs sobre Terrain. El agua nativa sigue debajo para natación y coches, puede asomar en los valles. Calidad cambia cadencia y objetivo adaptativo. El contador Active y UpdateMs proceden del renderer. No se ha integrado el lugar de Simulated Ocean.

WaterContact aplica arrastre y velocidad orbital al personaje local, limita salto y emite spray al entrar y al alcanzar la cara. Probar en Studio y móvil los cuatro modos, salto repetido, mantener Bucear/Subir, salida a tierra, sentarse, cambiar preset, volver a ciudad y verificar recuperación del salto. Validar visualmente crestas, permisos EditableMesh y limpieza de Workers. Las pruebas CLI no cargan el motor de terceros.

## Tras v236 · codex/water-spray
Playa empieza con Gerstner. Tono 1 sigue WaterColor local. Gerstner y JONSWAP usan el mapa normal animado de OceanController, UV mundiales, crestas de 3 studs entre muestras y espuma menos opaca. Terrain y EditableMesh responden a la luz de forma diferente. El color final puede variar.

[Texturas del tutorial de Roblox](https://create.roblox.com/docs/tutorials/use-case-tutorials/vfx/create-waterfalls) referenciadas por ID, sin redistribución de imágenes. Agua densa 16829556885, gotas 17082061238, espuma 16811365086 y agua blanca 16808075391. Validar carga en la experiencia. El servidor avisa del cruce de superficie de coche, caja y lancha. El cliente calcula spray local y gotas balísticas según masa y velocidad. Tope de 24/40/64/88 gotas 3D reutilizadas por calidad. Las gotas en pantalla son un efecto visual temporal. No simulan humedad de la ropa.

Probar en Studio y móvil. Nadar contra las crestas, comprobar golpe y gotas en cámara, comparar caja desde 14 studs y coche a velocidad alta, comprobar estela de lancha, repetir con espuma desactivada y medir FPS. Validar salida y reentrada. Pruebas CLI en water.luau y tools/ocean/ripples.luau.

## Revisión de v237 · Gerstner en Playa
Sustituye las bolas, las imágenes en pantalla y las ráfagas grandes de v237. WaterFoam anima bandas de geometría con la textura celular MIT de Infinite Ocean. Hasta 33 muestras de trayectoria, dos brazos de estela y tres coronas simultáneas según energía. Queda rocío fino como detalle secundario. Sin presupuesto EditableMesh se pierde la lámina de espuma. El panel incluye sus vértices asignados y su actualización en los modos locales.

Breakers comparte el frente de agua y la pendiente con la consulta de altura. El color depende de la cámara, el sol y la distancia a la playa como aproximación a la profundidad. El ajuste local de Terrain dura sólo mientras Gerstner está activo. No hay refracción de pantalla ni simulación volumétrica. La piel de agua y las bandas de espuma pueden separarse a distancia. El suelo y las rocas son exclusivos del laboratorio.

Prueba pendiente en dispositivo: entrar en Playa, mirar hacia el sol, acercarse a la arena, nadar en curva, Ir · Rocas, girar en lancha, lanzar el coche, cambiar a Terrain y regresar a ciudad. Comprobar memoria y FPS con y sin espuma. Pruebas matemáticas en docs/physics/water.luau y tools/ocean.

## Tras v238 · codex/water-flow
Se conserva el turquesa RGB 23, 101, 99 en Gerstner. Dentro del laboratorio, el cliente aplana las ondas nativas de Terrain y aplica un mínimo suave de 0,21 studs a los valles de mar abierto. Al salir se restauran los parámetros. Confirmar visualmente las manchas desde la lancha a diferentes distancias, con espuma y sin ella.

La espuma de costa y estela usa una imagen local de 192 px, deformación en coordenadas del mundo y variación por tramo. Los frentes combinan dos direcciones, grupos y variaciones de alcance. Las normales pasan de 16 a 32 muestras por segundo desde Media tras la precarga progresiva (4 MiB adicionales por cliente mientras se usan). Objetivos de malla 24/30/40/60 Hz, sin medición en dispositivos todavía. Comparar FPS y ms/malla desde Playa, Puerto y Rocas, y buscar saltos al navegar rápido. Pruebas en docs/physics/water.luau.

## Tras v239 · codex/water-motion
WaterGrid conserva la posición mundial al recentrar la malla. El render de Gerstner atenúa las ondas cortas en celdas grandes y reduce el reflejo de Terrain. La física mantiene todas las frecuencias. Comparar en iPhone a 3 y 45 km/h con la cámara baja y al girar, buscando bandas hacia el horizonte. Revisar ms/malla durante la marcha porque se actualizan más UV exteriores.

## Tras v240 · codex/water-sync
Alta predeterminada al iniciar y restaurar. Alta y Ultra recuperan la reflectancia 0,48 y el detalle de v239 sobre la cuadrícula continua de v240. Gerstner actualiza 169 vértices centrales entre dibujos completos. Comparar Estela Local y Servidor en la misma curva con la lancha, manteniendo Alta. El cambio de estela solo afecta al dibujo. Pendiente medir FPS y ms/malla en iPhone con los 2401 vértices de Alta.

## Playa en la ciudad
SeaSurface comparte el preset Playa de Water Lab y su oleaje Gerstner para la malla y la consulta de altura. La ocupación de Terrain sustituye la playa fija del laboratorio. Comprobar la transición junto a muelles y orillas y el coste de los fotogramas intermedios de ondas finas en equipos sin pantalla táctil.

### Costa continua (Claude, 2026-12-20)
Caleb vio el mar de la ciudad en escalones frente al del laboratorio. Causa: la fuerza del oleaje
y el color salían de anillos de 4 studs (0, 1/3, 2/3, 1) y formaban franjas con la forma de los
vóxeles. Ahora `SeaSurface.read(x, z, count, reach)` devuelve la fuerza por distancia euclídea a la
arena (4 celdas) y la distancia a la orilla (chaflán, hasta 140 studs). El color aclara en esos
140 studs como el banco de Water Lab y las rompientes avanzan paralelas a la costa con espuma en
la orilla. La flotación usa la misma fuerza. Prueba local `luau tools/ocean/coast.luau`; en
servidor real «Analizar modelos» mide 6 ms por lectura. Falta: las bandas de espuma de WaterFoam
y la subida del agua por la arena siguen siendo exclusivas del laboratorio (costa recta).

### Espuma de orilla en la ciudad (Claude, 2026-12-20)
Tras v40, Caleb pidió la costa de la ciudad como Water Lab, con espuma y splash. `CoastFoam` dibuja una
franja de 2 studs centrada en el mar visible (40 celdas, 28 en táctil) con la textura SeaFoam y el
perfil de opacidad de WaterFoam. La posición usa la distancia con signo a la orilla
(`SeaSurface.read` devuelve también la distancia tierra adentro). El frente imita Breakers.front con la
altura de Playa: sube hasta unos 9 studs por la arena y vuelve. Película de agua sobre la arena como
Breakers.runup, con alturas de arena por rayos que se guardan en caché. En servidor real, 1,1 ms por
fotograma. Falta verlo en el iPhone.


## Playa de la ciudad con el sistema de Water Lab (2026-12-20)
- La orilla se mide por la ALTURA de la arena (`CoastFoam.shore`, pendiente 0,1 como `Breakers.sand`):
  las celdas de agua de Terrain empiezan donde la arena está a ~-2, unos 9 studs mar adentro de la
  línea real, y por eso la espuma caía bajo el agua.
- `OceanController`: lámina que sube por la arena, arena mojada y base blanca de las rompientes.
- `CoastFoam`: franja de espuma del lab + rompientes (`Foam.breakers`, líneas cada 18 studs que
  avanzan a 5,5 studs/s y rompen entre 26 y 8 studs de la orilla, medidas por distancia horizontal).
- `WaterContact` y `WaterFoam` aceptan una superficie de ciudad: salpicaduras, gotas y mojarse.
- Fotos sin Studio: workflow "Fotos del agua" (`tools/eyes/agua`), resultado en la rama `fotos-agua`
  bajo `fotos/<sha7>/` (ciudad y lab desde el mismo ángulo). Roblox guarda ~500 líneas de log por
  ejecución: la captura va en dos ejecuciones.
