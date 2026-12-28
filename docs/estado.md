# Estado del juego

Actualizado: 2026-12-12 (base PR 56). Quien termine una tarea importante, actualiza este archivo.
Mantenlo corto: lo terminado se resume en una línea; el detalle va al doc del sistema.

## En curso (para cambiar de agente a mitad de tarea)
- Ajustes y misiones (Claude, 2026-12-28, rama `claude/project-thread-xvy93y`): botón ⚙ junto a la barra de Roblox, menú con Misiones (pestañas Historia/Golpes/Creativo/Guardadas, carpetas con imagen), `MisionService` (desbloqueos, dinero y XP, repetir, actividades en servidor reservado) y pantalla de carga negra «Iverion Studios» → «Rob a Car». Prólogo de The Guest = misión de prueba. PUBLICADO (PR 224, 2026-12-28, con permiso de Caleb). Pendiente: verlo en iPhone/PS5 (alineación del ⚙). [Detalle](sistemas/hud-economia.md#ajustes-y-misiones).
- Manejo con mando en PS5 (Claude, 2026-12-28, rama `claude/project-thread-csdmjq`): Caleb se subía pero R2 no aceleraba. `VehicleController` lee los gatillos por estado, eventos y botón pulsado. PUBLICADO (PR 220); R2 ya responde en PS5. Con mando el stick solo gira (PR siguiente). [Detalle](sistemas/coches.md).
- Correcciones 2026-12-27 (Caleb): sin árboles sueltos al azar (`Config/Vegetation` TREES = false; palmeras de acera se quedan). Fuera de la pantalla los botones Water Lab, «T1 · Probar calles» y «Ver calles antiguas (OSM)» (controladores sin arrancar en `init.client.luau`; el código queda). `TerrainTexturesController` precarga las texturas propias del terreno y vuelve a aplicar los overrides en el cliente (en iPhone a veces salían blancas hasta volver a entrar).
- Calles realistas por zonas: PENDIENTE PARA DESPUÉS (Caleb 2026-12-27). Hecho y probado (PR 215) pero apagado: `Config/Asphalt.ZONES = false`, variantes guardadas en `tools/calles/variantes.json`. [Detalle](sistemas/mapa-calles.md#calles-por-zonas-con-texturas-propias-caleb-2026-12-27).
- Mapa completo con M y GPS por calles: PUBLICADO (PR 212). v2 (PR 214) y minimapa (PR 218) publicados. Rama `claude/project-thread-fsmfbn`: minimapa abajo a la izquierda en todos los dispositivos, sin N, y suelo visible otra vez en el iPhone (cámara del visor más cerca). [Detalle](sistemas/hud-economia.md).
- Edificios de la playa (Claude, 2026-12-28, rama `claude/project-thread-wmwqd5`): barrio playero a la escala de los coches (4,8 studs/m). 10 torres frente al mar en su jardín, 25 edificios bajos detrás (art déco, pisos, casas, locales), calle de atrás con líneas y aceras. Parking en 1 de cada 4 (podio, pilares o garaje público), nunca el entrable. 31 modelos en el grupo; probado en servidor: 0 piezas pisan la calle. [Detalle](sistemas/edificios.md).
- Terreno propio (Claude, rama `claude/project-thread-bkwhp1`): arena de playa pisoteada, arena mojada en la orilla, césped de barrio, pradera con hierba 3D y flores, y tierra rojiza, todo hecho por código. Texturas e hierba ya subidas al grupo. Falta el paso de Studio en la Mac (TexturePack del terreno) y cambiar el id en `Config/Models.luau`. [Detalle](sistemas/terreno-vegetacion.md#terreno-propio-2026-12-27).
- Reforma de calles = MAPA NORMAL desde 2026-12-27 (decisión de Caleb): `MapService.layout = "reforma"` por defecto, solo carreteras grandes del boceto v5e con asfalto gris, terreno dentro de las manzanas y explanada de aeropuerto al este. El botón dev de StreetLab reconstruye con las calles antiguas de OSM para comparar. Arreglos de Caleb (2026-12-27): zonas de edificios casi llanas (`flattenZones`), sin lago ni canal (solo queda la dársena de la marina; el canal se rellena con `fillChannels`), la Y del final de la avenida de playa pasa a una T. Trabajo de taxi quitado (JobService no arranca, sin botón). [Detalle](sistemas/mapa-calles.md#reforma-de-calles).
- [Prueba de calles T1](calles/README.md) · PR #195 en borrador. Alternancia solo dev en sesión individual. Pendiente conducción en Studio y rendimiento en iPhone.
- Coche de morro y levantarse del ragdoll (Claude, rama `claude/project-thread-m6geiz`): el chasis ya no se queda de punta (Raycer) y el R15 se levanta en 1,9 s con `Physics/GetUp` + `GetUpController`. [Detalle](physics/STATUS.md#levantarse-y-coche-de-morro). Pendiente: verlo en iPhone.
- Estudio automotriz (Claude, rama `claude/estudio-automotriz`, sobre #147): IA por archivo con operaciones por pieza, maniquí R15, interior y borrador persistente. [Detalle](sistemas/coches.md#estudio-automotriz--diseño-por-piezas-r15-e-interiores-claude-2026-12-19). Pendiente: Urus de Caleb, prueba en Roblox y Safari real.
- LaCity IA · Guía de centros de giro con piezas compatibles, selección en el visor y avance al siguiente centro. Pendiente de probar el KN5 del Gallardo en iPhone.
- `codex/avatar-r15` · Unificación de piezas y escalas al cargar cada apariencia. Probar dos jugadores con paquetes distintos al reaparecer.
- `codex/agua-mando-radio` · Playa en ciudad, gatillos, cámara del copiloto y recuperación de la misma canción sin sustituciones. Audio 138173920368950 pendiente de autorización de Roblox. Pendiente probar en PlayStation con dos jugadores.
- `codex/mar-playa` · Aspecto de Playa en ciudad, Water Lab en segunda fila y Open-Tire fijo en calle y marcha atrás hasta 54 studs/s sin autocentrado de cámara, giro con ambos gatillos y mayor impulso R15 en golpes fuertes. Verificar la vista en consola y móvil.
- Water Lab · calidad Alta y estela local en codex/water-sync, acceso SkyDev. [Alcance y pruebas pendientes](physics/WATER.md).
- El Guest · Ondas finas y brillo del mar (Claude, rama `claude/project-thread-owg33m`). Comprobar en Studio y iPhone que el mar conserva color y espuma y que brilla con el sol. [Ondas finas](sistemas/terreno-vegetacion.md#ondas-finas-capa-2).
- El Guest · Oleaje visible desde la playa en `codex/oleaje-visible`. Comprobar aviso de malla y aspecto en Mac y iPhone. [Agua](sistemas/terreno-vegetacion.md#oleaje-de-el-guest).
- Radio y cielo al entrar (rama `codex/radio-cielo-al-entrar`): precarga de la pista en emisión y del skybox, con validación final pendiente en iPhone.
- Físicas · sobre #144, Open-Tire al entrar, ajuste de saltos, giros y vuelcos, inundación del coche y mayor impulso R15 al atropellar. [Estado](physics/STATUS.md) y [pruebas](physics/NEXT.md).
- Radio · Ajuste de LATE NIGHT FM, RAGE y EL UNDER del 16 de diciembre. Old Nav vuelve a emisión como excepción individual de Young Caleb.
- Taller (`codex/taller-r15-restaurar`), selección y grupos, pintura, categoría y cabina R15. Pendiente validación en Roblox y móvil.
- Radio: control general Young Caleb (`codex/radio-artist-visibility`); 4 pistas ocultas en el catálogo propuesto y restaurables en bloque sin perder ajustes. Pendiente revisión/merge y publicación. Ver `tools/radio/README.md`.
- Radio Studio (codex/radio-studio): panel web independiente, catálogo editable, subida privada y pedidos con PR sin IA. Caleb autoriza a colaboradores con escritura a publicar cambios de radio fusionando sus PR. Pages activado y desplegado; pendiente configurar entrada privada y probar subida/transición en Roblox. Mejora de interfaz: tarjetas de emisoras y borradores, selección persistente y publicar emisora + primera canción en un único pedido con pruebas de interfaz. Ver `tools/radio/README.md`.
- Administrador de vehículos (Claude, PR 101, rama claude/taller-dev): garaje, publicación por issue + workflow Vehículos, taller de pruebas y mod kits. Ver coches, "Administrador de vehículos". Falta: activar Pages y probar un pedido real tras fusionar.
- Taller AC (Claude, rama claude/project-thread-ikaab0, sobre Taller 02): adaptar KN5/GLB a Roblox en la nube con Blender. Ver coches, "Taller AC". Siguiente: primer Gallardo de prueba en Studio de Caleb.
- Taller 02 en codex/taller-modular. Importador KN5, GLB, OBJ y ZIP, ajuste de ocupantes y piezas desprendibles. Falta importar las mallas propias y probar en cliente. Ver coches.
- RED: Going Outta Style (81620533051484) carga bien (103,4 s). Talkative (82657217102757) falla con "Asset has not been reviewed" (moderación de Roblox pendiente, 2026-12-14); entra sola cuando Roblox la apruebe.
- Late Night FM reúne los tres temas de Young Caleb. Raspa FM conserva a Devis V y Pierre Bourne. Ver coches.
- Radio con mezcla sincronizada, siete temas en Roblox Clasics FM (Alone desde 0:15) y avisos de disponibilidad. Verificar transición en dos clientes. Ver coches.
- Radio: normalizar sonoridad de las 11 pistas (pendiente, 2026-12-14). Desde la nube no se puede medir: la clave Open Cloud no tiene permiso para descargar audios ("Scope not authorized", falta Assets Read) y el servidor de Roblox da nivel 0 con AudioAnalyzer. Caleb dará el permiso Assets Read a la clave; entonces medir LUFS con ffmpeg (ebur128) en un workflow y ajustar `gain` en RadioDial (objetivo: radio algo por encima del ambiente, sin saturar). Alternativa: modo de prueba en cliente que mida con AudioAnalyzer. Ganancias actuales: Going Outta Style, Milán y AstroBoy 2,2; Relaxed Scene 1,5; el resto 1.
- Cámara de conducción en `codex/camara-continua`. Pendiente comprobar tirones en cliente al acelerar y girar con Paseo y Libre.
- Conducción y sprint (`codex/conduccion-terreno-sprint`). Probar en PS5 L3, cámara, carga de la costa y árboles a máxima velocidad. Ver terreno y coches.
- T1 (#43), PR #56. Sección de 144 entre cruces. Edificios y semáforos pausados. [Vista y Ágil](https://github.com/playboicaleb/lacity/tree/7349ba06b695fef9dbc5ba81e2c4678af9d7bb04/docs/laboratorio) recuperados. Pendiente probar en cliente Mac e iPhone.
- Playa urbana (#43), rama `codex/playa` · [perfil y pruebas](sistemas/terreno-vegetacion.md#playa-urbana). Pendiente integrar con asfalto y validar en móvil antes de publicar.
- Música / Spotify (Claude, rama `claude/project-thread-nboqb7`): sistema de Spotify como gamepass con término, crédito y radio gratis, metido en el repo con Rojo. Venta apagada. [Detalle](sistemas/musica-spotify.md). Pendiente: secreto `LACITY_MUSICA`, prueba en Studio y con cuenta real.
Rellena esto al parar si la tarea no está acabada. Bórralo al terminarla.
- Tarea: —
- Rama / PR: —
- Hecho: —
- Siguiente paso exacto: —
- Cómo comprobarlo: —

## Qué hay publicado en Roblox (main)
- Mapa "westside" generado desde OpenStreetMap + relieve real, solo avenidas y calles principales
  (PR 24), calles como superficie continua (PR 17/20), playa ancha (PR 23).
- Parcelas vacías con bordillo en lugar de edificios (`BUILDINGS = false`, PR 23).
- Mobiliario de Fallstreet en aceras (PR 21), materiales PBR por superficie (PR 22).
- (PR pendiente, rama `claude/project-thread-fm0jab`) Texturas CC0 propias para aceras, bordillos,
  estuco, ladrillo, adoquín, madera, tejas y grava; farolas que alumbran de noche. Falta arena/roca en Studio.
- Cielo con ciclo de 24 h, dispersión física, 6 climas, 4 calidades y panel ☀ de pruebas solo
  para el dueño (PR 32/33). Luz cálida tipo atardecer de LA (PR 30/31).
- Terreno con texturas CC0 propias guardadas desde Studio (PR 38). Vegetación 3D por chunks con
  viento (PR 34); hierba apagada por ahora (`GRASS = false`, PR 39).
- 3 coches de la tienda con menú "Generar coche" (PR 28), HUD con minimapa (PR 25-27).
- Economía en servidor, guardado seguro (DataService) y trabajo de taxi (código base).

## Apagado a propósito (no lo enciendas sin que Caleb lo pida)
- Ragdoll anterior (`RagdollService`/`RagdollController` fuera de los init).
- Edificios normales (`BUILDINGS = false`) y especiales (`BUILD_SPECIALS = false`) en `MapService`.
- Hierba (`GRASS = false` en `Config/Vegetation`).

## Manzana piloto
- En main está Mirador de Codex (#55). La alternativa de Claude se conserva en su rama.

## Pendiente (en orden aproximado de Caleb)
1. Jugabilidad: Caleb no quiere más cambios de mapa hasta tenerla (robos, policía NPC, propiedades).
   Concepto: RP + policías/ladrones con policía NPC + coches valiosos con suerte e identidad única
   (nº de serie, historial) + propiedades/negocios con ingreso con tope. Sin casino de apuestas.
2. "Calle viva": postes, cables, semáforos, señales (Road Signs Pack 3), coches aparcados.
3. Asfalto realista: PR de `claude/asfalto-realista` (estilos por calle, desgaste sin decals), pendiente de
   revisar en el iPhone e integrar con la playa de Codex en una sola actualización.
4. Edificios en las parcelas (de la tienda; más adelante un builder contratado).
5. Lluvia: falta una partícula de gotas de la tienda (Caleb tiene que descargarla).
6. Plan de mejora de calles (en pausa por decisión de Caleb).
7. Caleb: añadir colaboradores en Roblox y GitHub.

## Errores conocidos
- Salen plantas encima del asfalto de algunas avenidas (el rayo del Sampler probablemente
  atraviesa la calzada y da con el césped de debajo). Caleb: "por ahora déjalo así".
- Calles: Caleb aún ve errores visuales (la medición automática casi no encuentra saltos;
  pedirle capturas concretas antes de tocar nada). ~2.9 % de puntos de cruce sin asfalto medido.
- Ruedas de los coches de la tienda no giran (van soldadas al coche arcade).
- Toda MaterialVariant nueva para el TERRENO sale blanca si no pasa por Studio (ver terreno-vegetacion).

- 2026-12-16 · Ventura Vértice (V002) en Mis coches, separado de V001. Modelo 99542307508813 comprobado en servidor, solo pruebas privadas.

- Taller · lectura selectiva del ZIP y descarga de Drive por bloques. Límites en coches.md.

- Taller · Crear versión LaCity, con tres propuestas locales o parámetros de ChatGPT/Claude por portapapeles. Comprobación en servidor V900, ejecución 49789835357.

- Taller · Lámina visual del coche abierto, inventario opcional y detalles LC2 ajustados sobre las superficies. Se conservan las respuestas LC1.
 
- Taller · frente paramétrico experimental, fuente reutilizable y publicación desde la pestaña. Ver coches.md.
