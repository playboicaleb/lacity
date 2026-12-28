# Coches

- Coche arcade propio (`VehicleService`) con la carrocería de un A-Chassis de la tienda soldada
  encima (`CarSkins.luau`): borra scripts/GUI/sonidos/asientos/uniones, quita logos y matrícula,
  orienta por `Wheels.FL/FR/RL/RR`. Las ruedas del A-Chassis son invisibles con llantas dentro:
  no borrar piezas transparentes con hijos. Las ruedas de las carrocerías se animan localmente en WheelView.
- `adaptLibraryCar`: Move/Upright en el DriveSeat (atributos ArcadeCar, SeatDriven, CarModel).
  `VehicleController` destruye la GUI "A-Chassis Interface". A-Chassis AutoUpdate siempre en false.
- Coches (`Config/Cars.luau`, nombres provisionales): Gallardo kit 8616533377 → "Ventura Tormenta"
  (el primero), Aventador 14421783553 → "Ventura Furia", Chiron 84178602199680 → "Solari Monarca".
- Menú "Generar coche": `CarMenuController` (popup degradado morado-rosa, fuente Oswald).
- Buscar modelos: workflow cars.yml (`tools/cars/search.sh`, `inventory.sh`), resultados en
  `claude/coches-datos`. El pack 9432856072 tiene marcas reales: renombrar antes de usar.
- Física del A-Chassis solo se prueba en el juego (en Analizar modelos no corren sus scripts).

## Encuadre de conducción
[Vista de #44](https://github.com/playboicaleb/lacity/tree/7349ba06b695fef9dbc5ba81e2c4678af9d7bb04/docs/laboratorio) adaptada a DriveSeat. La cámara toma el centro
del coche y mide la calzada con un rayo. V o → alterna Paseo, Cerca, Panorama y
Conductor. M cambia entre Seguimiento y Libre (Fija descartada por Caleb, 2026-12-12). En pantalla táctil hay dos
botones. Ctrl alterna la órbita exterior. El seguimiento conserva el zoom y espera
0,85 s desde la última intervención. Se conserva la física de VehicleController.
Probar altura en los tres modelos, giros, reversa, puentes, salida y reaparición
en Mac e iPhone. Comprobar especialmente el encuadre interior de cada carrocería.

### Sincronización del seguimiento
DrivingView toma la pose del asiento y actualiza el foco antes de la cámara
nativa (prioridad Camera − 1). La órbita y el retorno usan esa misma muestra
en Camera + 1. Para probar, acelerar en recta, frenar y girar la cámara con
el coche en marcha. Comparar Seguimiento y Libre al soltar la órbita.
Comprobar que el coche mantiene la distancia en pantalla en una recta sin
obstáculos, incluso cuando cambia la tasa de fotogramas.

## Radio
El catálogo admite `hiddenArtists`: excluye del Luau las pistas de un artista sin modificar su configuración individual. Radio Studio incluye un control para ocultar/restaurar Young Caleb en una sola actualización. Las emisoras permanecen disponibles aunque queden vacías.

Administrador independiente: `tools/radio/` (ver su README). El catálogo JSON genera el bloque de RadioDial; editar por pedidos de Radio Studio, no a mano. Inicio y final opcional afectan el reloj de emisión; las pistas ocultas conservan sus IDs en el catálogo, pero no se emiten. Los colaboradores con escritura pueden fusionar PR de radio y publicar según las protecciones de main.

Raspa FM conserva AstroBoy de Devis V (92041593562967) y Poles 1469 de Pierre Bourne (92042216365018).

Late Night FM es la quinta emisora y reúne Milán (94370401634465), Old Nav (102252479049299) y Que Pasó? (133188723638349, 91,58 s) de Young Caleb. Con duration = 0 la pista se omite hasta que RadioService confirme acceso y replique su duración. Si falla, se vuelve a probar cada cinco minutos.

RED también tiene FANTA de 6aru (93079809666405, 96,6 s). RED es la tercera emisora, con Talkative de Playboi Carti (82657217102757, título del catálogo hablame) y Going Outta Style de Playboi Carti (81620533051484, 103,4 s medidos). El 2026-12-14 Talkative fallaba con "Asset has not been reviewed": está en moderación y RadioService la reintenta cada cinco minutos.

EL UNDER es la cuarta emisora, con Freezer de Talented Broke Boys (111213470830732). Con 4+ emisoras las casillas del menú se achican. Dura 154,6 s medidos en un servidor real. El Sol Brilla de Polimá Westcoast (103649716056872) también está en EL UNDER. Pony se quitó (Roblox no lo aprobó). Polo Sport de Stefon y santiagoenchufe (127231848593474) también está en EL UNDER.
Al cambiar de ArcadeCar, RadioDial sortea entre las emisoras con audio disponible. Puede repetirse.
Al volver al mismo coche se conserva la selección si tiene señal. El menú permite visitar las cinco.
Cada ocupante elige localmente. GetServerTimeNow() módulo la duración de la lista sincroniza la emisión,
con corrección cada cuatro segundos si el desfase supera 350 ms.

Mantener ← o Q abre el selector. L1/R1 o coma/punto recorren las estaciones. Círculo (B) o F
apaga. Al soltar se oculta el menú. En móvil, tocar ♫ en el lateral izquierdo para abrir o cerrar y tocar el cuadro
para sintonizar. No hay indicador permanente de la emisora.

Roblox Clasics FM reproduce [Raining Tacos de Parry Gripp](https://create.roblox.com/store/asset/142376088), [Crab Rave de Noisestorm](https://create.roblox.com/store/asset/5410086218) de Monstercat, [Relaxed Scene de Themes International](https://create.roblox.com/store/asset/1848354536), [Life](https://create.roblox.com/store/asset/111531789034719), [Infectious](https://create.roblox.com/store/asset/79451196298919) y [Candyland (Remix)](https://create.roblox.com/store/asset/112791021679473) de Tobu.
Alone (71081898119547) se muestra sin artista. El catálogo identifica el audio como Ronaldo 7 de erraako. En RadioDial, duration es la duración íntegra y startAt indica el segundo inicial opcional (15 para Alone, 0 por defecto). El reloj descuenta la introducción en cada vuelta.
Usar dentro de Roblox. Al añadir pistas a RadioDial, medir su duración en el servidor de prueba.

Volumen: Dial.VOLUME (0,42) es el base. Cada pista puede llevar gain (multiplicador, 1 por defecto) si el archivo viene bajo o alto; Going Outta Style, Milán y AstroBoy llevan 2,2 y Relaxed Scene 1,5.

Regla: una canción nunca suena dos veces seguidas, tampoco entre rondas (Dial.schedule lo corrige al final; prueba "Sin repetidas" en Analizar modelos). Si un artista tiene más de la mitad de los temas de una emisora, sus canciones pueden ir juntas (distintas).

RadioDial genera 128 rondas con semilla fija por emisora. Cada tema suena una vez por ronda.
Se intercalan dos canciones entre las del mismo artista cuando hay al menos tres veces
tantos temas como los del artista más frecuente. Con siete temas y tres de Tobu se intercala al menos
uno de otro artista entre cada par de temas de Tobu. Una emisora con un solo tema lo repite.

La radio nunca sustituye una canción por un fallo de carga. El cliente precarga la siguiente pista durante los últimos 20 segundos. Si se corta la reproducción, recupera la misma pista en el segundo que marca la emisora. Si el reloj avanza con PlaybackLoudness a cero durante seis segundos, reinicia el mismo audio en su posición actual, como máximo una vez cada 30 segundos por silencio. Si la descarga se bloquea vuelve a solicitar el mismo ID cada diez segundos.

El servidor solo mide pistas sin duración conocida. Reintenta con intervalos crecientes hasta cinco minutos. Los fallos de red no retiran temas ya programados. En la prueba del PR 161 Roblox rechazó el audio 138173920368950 de RAGE por falta de autorización. Sigue en catálogo, pendiente de obtener duración y permiso.

### Perspectiva
Paseo usa altura 9, distancia 25 y campo de visión 59° antes del ajuste móvil. El foco
filtra baches verticales y sigue el desplazamiento horizontal sin retraso. A pie se
inicia a 10 studs con el hombro desplazado según la orientación de la cámara.

### Taller 01 · prueba de conducción
- Los coches con carrocería usan Motor6D en los cuatro soportes. WheelView gira las ruedas por velocidad y radio a menos de 200 studs y ajusta el recorrido visual ±0,24 con rayos a menos de 65. La colisión sigue en Chassis.
- DriverEye está en DriveSeat. Su altura inicial se estima con la caja del modelo y la posición del asiento. Calibrar con el avatar sentado, tanto mirando al frente como atrás. Verificar cabeza y accesorios al salir.
- VehicleImpact comprueba pérdidas bruscas de velocidad con un barrido del chasis. Integrity y DamageFront/Rear/Left/Right viven en el modelo. VehicleDamage define umbrales y rendimiento. Al bajar de 40 aparece humo. Volver a generar repara. No se guarda ni cobra.
- Piloto con Tormenta, Furia y Monarca. Verificar en dos clientes frenada, roce, frontal, lateral, rampa, curva, cambio de conductor y reaparición. Comparar iPhone y Mac con 1 y 6 coches. El cliente controla la física, pendiente validar límites ante manipulación y calibrar impactos con latencia. Coral requiere una carrocería autorizada con interior.
- F7 en Studio abre el panel de calibración. Usar V hasta Conductor. Cada botón mueve DriverEye 0,05 studs en el asiento local. Registrar XYZ por modelo antes de regenerar. La distancia a la cabeza toma su centro, no las pupilas.

### Taller 02 · prototipos modulares
El objetivo es diseñar siluetas y cabinas de LaCity. Las carrocerías antiguas de la tienda son referencias transitorias. Mantener batalla, vía, gálibo interior, centro del volante y posición de cada plaza en la ficha de cada prototipo. Conservar el tamaño del avatar. Validar el coche más bajo con cabeza, pelo, manos, rodillas y pies visibles desde fuera.

- Ejecutar `bash tools/taller/prepare.sh` para obtener Three.js 0.160.0. Servir tools/taller por HTTP. El visor local ofrece ocho arquetipos originales y exporta GLB con cada conjunto separado por material. Kit y vista interactiva usan las mismas geometrías. Presets LC01 y LC02 para dos cuñas, LC03 gran turismo, LC04 berlinetta, LC05 sedán, LC06 familiar, LC07 todoterreno, LC08 pickup.
- En una copia de Studio importar GLB sin fusionar mallas, mantener nombres, geometría de doble cara y jerarquía. Colocar el Model LC05 en ServerStorage/Workshop antes de Play. El servidor comprueba identificadores, orienta según ejes y normaliza por batalla. Solo modelos válidos aparecen en Generar coche. No hay identificadores publicados para estos prototipos. La importación manual en Studio no persiste en la compilación Rojo hasta empaquetar los assets con el proyecto.
- Probar en Conductor con arrastre a la derecha de la pantalla, botón derecho o stick derecho. Libre conserva el ángulo. Seguir centra al soltar. Atrás mira entre asientos. SeatWeld baja hasta 1,65 studs según cabeza, pelo y sombrero a los 0,32 y 1,2 segundos. La cámara del taller se adelanta según el volante. Cabello voluminoso y posturas no estándar requieren ajuste. IK de manos para R15. El volante de las carrocerías antiguas es estático y el agarre es aproximado.
- Solo los GLB del taller tienen plazas extra, volante articulado y piezas desprendibles. Probar con un segundo cliente entrando por la puerta. Los fragmentos duran dos segundos sin colisión. Comprobar propiedad de red, animación remota y coste en iPhone antes de producción.
- Referencias: [Seat](https://create.roblox.com/docs/reference/engine/classes/Seat), [IKControl](https://create.roblox.com/docs/reference/engine/classes/IKControl), [postura](https://devforum.roblox.com/t/4854119), [limitaciones R6](https://devforum.roblox.com/t/2270766).

### Serie V · continuidad del taller
La copia de la web está en `tools/taller/serie`. Servir esa carpeta por HTTP. Incluye dependencias locales Three.js con licencia MIT, GLB de prueba LC01/02, mapas CC0 y banco de referencias. Los dos deportivos son muestras técnicas descartadas como diseño final. No se ha importado ningún mod de terceros.
Siguiente objetivo: importar vehículos autorizados desde el móvil, separar LOD y cabina, asignar piezas y verificar el contrato de WorkshopBody antes de exportar a Studio. No tocar escalas del avatar ni publicar el juego al probar.

### Importador local · Serie V
En `tools/taller/serie/adaptar.html` abrir GLB autocontenido, OBJ sin materiales o KN5 estático v5/6 sin cifrar. En ZIP elegir una variante. La web no sube archivos del usuario. Comprobar origen y autorización antes de usar modelos de terceros. Las muestras no son modelos de ACTK. Probar con `cd tools/taller/serie && node check.mjs` en Node 24.

Asignar las cuatro ruedas desde el punto de vista del conductor. El primer componente de cada rueda y volante es el pivote. Debe ser una malla completa de un material y hasta 10 000 triángulos. Roof_1 corresponde al parabrisas. Excluir duplicados y geometría de choque. El adaptador transforma según ejes y batalla y divide por material y límite de triángulos, sin reducir el total. En Studio evitar combinar mallas y usar ServerStorage/Workshop/LC01 a LC08 según perfil. Probar F7 con el avatar. El JSON restaura asignaciones al reabrir el archivo original, no incluye la geometría.

### Taller AC · adaptar coches en la nube (Claude, 2026-12-15)
`tools/taller/ac/taller.py` corre Blender sin pantalla (`pip install bpy==5.3.1`, Python 3.13). Entrada: KN5 de Assetto Corsa v5/6 sin cifrar, GLB o ZIP de mod (elige el KN5 principal y lee `ui_car.json`). Hace: piezas por nombre (WHEEL_LF, STEER_HR, COCKPIT_HR, DOOR_L, BUMPER...), orienta por las cuatro ruedas y corrige modelos en espejo, quita logos/matrículas/marca (`--marca`), PBR para Roblox (color, normal, rugosidad/metal desde txMaps), reduce a `--tris` (80k) y genera B ligero (18k), parte mallas a 20k (ruedas y volante a 10k), exporta `PERFIL-A.glb` y `-B.glb` con el contrato de WorkshopBody, 4 capturas Cycles e `informe.json`.
- Probar: `python tools/taller/ac/pruebas/hacer_kn5.py CarConcept.glb prueba.kn5` crea un KN5 de prueba (nombres AC, DDS, espejo, SHADOW, COCKPIT_LR, matrícula) y luego `python taller.py prueba.kn5 --perfil LC04 --salida out`.
- Workflow "Taller AC" (push a `tools/taller/ac/**` en ramas claude/codex): adapta lo de `coches.txt`, sube el GLB A como Model y comprueba en un servidor que llegan FL_1...Roof_1 y SurfaceAppearance. Para jugarlo: id en `Cars.WORKSHOP_ASSETS` (CarSkins lo carga en ServerStorage/Workshop).
- Licencias: en `coches.txt` y en el repo (público) solo coches con licencia que lo permita. Los mods de AC sin permiso (Gallardo/Aventador de Garage ACTK) son solo para pruebas privadas de Caleb: se convierten fuera del repo y se importan en Studio a mano. Nunca los "desencriptados" (Aventador S de Ceky). Los logos pintados dentro de texturas no se detectan solos.
- LC01 (138864336799283) y LC02 (73579286164723): prototipos de Codex pasados por el taller, en `WORKSHOP_ASSETS` y en el menú. Manejo propio en `Cars.luau` (TUNE): LC01 ágil (giro 2.7, `fade` 0.42), LC02 aplomada (top 205, `fade` 0.25). `fade` = giro que se pierde a velocidad máxima (VehicleController). Comprobado en servidor real: skin, menú y makeCar OK.
- 2026-12-15: Gallardo LP560-4 de AC (Jerry Wei; según su ficha, modelo de GT6) = LC04 "Ventura Tormenta" (91227702329350), único coche del menú y el que sale al entrar. SIN licencia: solo pruebas privadas, cambiarlo antes de abrir el juego. Logos pintados en llantas aún visibles; las agujas del cuadro se quitan por la palabra "decal".
- Pendiente: lámparas que cruzan los dos lados van enteras a LampF/LampR; normales de AC asumidas estilo OpenGL (revisar con un mod real).

Late Night FM también tiene Again de ####itsam (75336577080091; el nombre del artista se escribe así).

## Administrador de vehículos (2026-12-15, PR 101)
- Web: `tools/taller/serie/adaptar.html` (pestañas Garaje · Modelo · Piezas · Publicar · Taller) + `garaje.js`.
  En GitHub Pages (`garaje.yml`, catálogo vivo y miniaturas) y copia en claude.ai (catálogo fijo).
- Cada acción abre un issue "Vehículo: …" con `PEDIDO-VEHICULO:` (deflate+base64). El workflow
  `vehiculos.yml` (solo issues del dueño o colaboradores; nada llega al juego sin que Caleb fusione) lo ejecuta con `tools/vehiculos/gestionar.py`, reutiliza
  `taller.py`, `subir.sh` y `comprobar.sh` (los mismos de "Taller AC"), y abre un PR. Fusionar = publicar.
  Prueba en seco: cambiar `tools/vehiculos/prueba.txt` en una rama claude/**.
- Id del vehículo ≠ perfil de chasis: varios vehículos por perfil LC01–LC08 (`Profile` en el Model).
- `src/shared/Config/Vehiculos.json` (lo lee `Cars.luau`): por vehículo nombre, marca, categoría,
  etiquetas, estado (publicado/oculto), licencia y **módulos versionados**: geometry (asset, escala,
  medidas), materials (pintura, acabado, metadatos de shaders originales en `vehiculos/materiales/`),
  chassis (perfil), physics (ajustes sobre el perfil), sound, modkit. `engines` = motor gráfico, de
  físicas y de sonido globales (hoy pbr-v1, arcade-v1, basic-v1). Cambiar un módulo no cambia el id
  ni obliga a reimportar.
- Historial: `vehiculos/historial/<id>.json` (todas las versiones y su asset; revertir = volver a una),
  recetas `vehiculos/recetas/<id>/v<n>.json`. Ocultar nunca borra nada.
- ModKit: `ModKits.json` (ranuras, perfil por categoría estilo GTA, ranuras por etiqueta, anclajes
  relativos a la caja del coche, ajustes por vehículo). Biblioteca: `Accesorios.json` (Addons.luau la lee).
  PreviewConfig (pruebas del taller): `vehiculos/pruebas/<id>/`, nunca llega al juego. El taller in-game
  aún no aplica mod kits.
- Vista previa real en la web: pintura 1/2, acabado, interior, suspensión/elevación, camber, xenón,
  pilotos, neón, polarizado, quitar piezas de serie y accesorios GLB importados. Neumáticos, hidráulicos,
  rendimiento, bocina y humo solo se guardan (sin vista 3D). Las piezas de la tienda se ven en el juego.

### Regresión del taller móvil
- Filtrar por Parabrisas tras excluirlo, restaurarlo y comprobar que las demás funciones no cambiaron. Una búsqueda con varias coincidencias requiere elegir una. Un grupo parcialmente excluido recupera primero las piezas ausentes.
- Probar un C8 de 495 CV con etiqueta semi-automatic (Sports), pickup truck (Off-Road) y semi truck (Industrial).
- Probar CarPaintMaterial con distinta capitalización, Body.001 y Car Paint en vista y exportación. En modelos antiguos sin sufijo de pintura hay que volver a generar la geometría para incorporar la marca.

### Diseños de LaCity

`madeForLaCity` identifica las versiones diseñadas con IA para el juego. Se conserva en el historial al restaurar versiones. V002 usa el diseño `lacity-pur-v1` y mantiene la restricción de pruebas privadas. Enlace directo del taller `adaptar.html?coche=V002`.

### Archivos pesados

ZIP estándar hasta 1 GiB, modelo hasta 384 MiB, pintura y metadatos hasta 128 MiB. El navegador lee el directorio del ZIP y extrae solo el modelo y la pintura seleccionados. Requiere DecompressionStream con deflate-raw. El modelo abierto sigue necesitando memoria para geometría y texturas. En móvil, revisar de uno en uno. No cambia el presupuesto de exportación a Roblox.

### Crear versión LaCity

Abre el modelo y pulsa Crear versión LaCity con IA. Si el montaje bloquea el diseño, el panel enlaza a la revisión correspondiente. Corregir centros de giro muestra una rueda a la vez y propone mallas compatibles. Elige una, comprueba su posición en el visor y confirma para pasar a la siguiente. Si no hay una malla válida, prueba un LOD más ligero del mismo coche. Desde Mis coches, el taller pide la fuente si solo tiene una miniatura. En ChatGPT o Claude copia la solicitud, elige el modelo en el chat y pega la respuesta en el taller. El taller no tiene acceso a las cuentas y no llama a una API de pago. La alternativa local usa fórmulas geométricas. El original se conserva. El botón Usar esta versión como coche nuevo reserva un código libre en el formulario, antes del pedido habitual. Mantén el ZIP original en Drive.

Cada línea LC1 describe una propuesta ligada al montaje. Se validan el identificador, el número de propuestas y 16 enteros acotados. Los ocho primeros modifican el frente y los otros ocho la trasera. La receta lacity-forma-v1 contiene las intensidades finales. El navegador y Blender usan la batalla como unidad. La cabina, motor, dirección, frenos y ruedas mantienen sus mallas. Revisar en 3D antes de publicar. Esta función no reconstruye piezas ausentes.

Si el cristal delantero tiene un nombre genérico, se busca una luna alta, centrada y ancha delante de la cabina. La selección se puede revisar o corregir. No se restaura automáticamente una pieza excluida.

Ejecuta `node tools/taller/serie/forma.test.mjs` para probar la detección, los parámetros y la conservación de las piezas fijas.

### Diseñar con vistas del modelo

En Crear versión LaCity con IA elige ChatGPT o Claude y prepara las fotos. El navegador genera una lámina JPEG a partir del original y las piezas activas. Incluye vistas exteriores, cabina, motor si está identificado, muestras de color base, secciones y la solicitud. Copia la imagen al chat, compártela o guárdala para adjuntarla. Si hace falta, añade el inventario TXT con materiales, mapas disponibles, dimensiones, posiciones y triángulos de muestra de cada malla de exportación. El inventario no reproduce todas las texturas ni contiene el archivo original. Revisa los nombres de materiales antes de compartirlo. El taller no envía la información automáticamente a ningún proveedor.

Pega la respuesta en la misma ficha. LC2 conserva los 16 parámetros de LC1 y añade ocho valores para acentos de faros, pilotos, rejilla, defensas delantera y trasera, interior y dos líneas de motor. Cero omite un acento. El visor proyecta las curvas sobre superficies disponibles, corta discontinuidades y entrega centros y radios en diezmilésimas de batalla a Blender en la receta details. Si falta geometría, se omite ese detalle. Es necesario revisar el ajuste y las posibles intersecciones. Los acentos no reemplazan los conjuntos mecánicos ni crean cabinas ausentes. Las respuestas LC1 siguen siendo válidas.

Prueba con node tools/taller/serie/forma.test.mjs. En móvil comprueba la lámina, el pegado, la comparación con el original y la preparación del pedido sin enviarlo.

### Frente y publicación desde el taller

El visor y Blender comparten el generador de frente. Requiere Node moderno junto a Blender. Revisar el corte delante de las ruedas antes de publicar. Conservar frente desactiva la reconstrucción. Los modelos derivados mantienen las restricciones de la fuente. La clave de fuente compara nombre y rutas, y el servidor verifica el digest guardado. Los archivos nuevos necesitan Drive.

El modo directo usa un token de acceso preciso de corta duración limitado al repo, solo en memoria. Requiere escritura en Issues, Pull requests y Contents y lectura en Actions. El pedido es público. Confirmar publicación fusiona el PR del pedido tras verificar su rama, archivos y SHA. No se guarda el token. El seguimiento se hace en el taller. Ejecutar node tools/taller/serie/testjob.mjs y node tools/taller/serie/forma.test.mjs.

### Automotive Studio · PR 147 en curso

- Entrada `tools/taller/serie/adaptar.html`. Para desarrollo ejecuta `python tools/vehiculos/gestionar.py web tools/taller/serie` y sirve esa carpeta en HTTPS o localhost. El navegador conserva receta, anclajes, selección de diseño y acabados por SHA-256 de modelo y skin elegida. Vuelve a abrir el original. Conserva ZIP, permisos y licencia fuera del repo. El borrador local no guarda los bytes ni garantiza recuperación si Safari borra el almacenamiento.
- Diseño conservador con frente original por defecto. La lámina y el chat siguen usando LC2 para la silueta. En Interiores y marcas se puede copiar el inventario filtrado y aplicar JSON de acabados. Los trazos locales se reproyectan por familia en detalles.js. Los chats son manuales. El selector recomienda y el taller no consume API. Las sesiones de [Codex Cloud](https://developers.openai.com/codex/cloud/) y [Claude Code web](https://code.claude.com/docs/en/claude-code-on-the-web) sirven para trabajar en repositorios. No se ha verificado una API común de suscripción para este visor.
- `serie/components.js` y `ac/components.py` reproducen un acabado activo por ruta o una región del mapa base. Los candidatos de marca usan metadatos de malla, material y texturas, sin OCR. Revisar UV compartidas y mapas de normales. Nuevas recetas respetan exclusiones explícitas y verifican variante y huella. El original permanece separado. Comprobar en Studio los mapas de [SurfaceAppearance](https://create.roblox.com/docs/art/modeling/surface-appearance), la compresión y la iluminación. El visor no demuestra equivalencia.
- `cabin.js` estima alturas y anclajes. El vector de cuatro ajustes en studs se versiona con geometry.cabin en gestionar.py y pasa por Cars, CarSkins, WorkshopBody y VehicleService. CabinRig usa IK y límites de pies. DrivingView filtra por distancia local. Es una aproximación con caja envolvente, sin validación de colisiones exactas. Publicar sigue requiriendo aprobación humana. publicar.js comprueba SHA y el paso Publicar del workflow.
- Verificación local en serie con `node check.mjs`, `node forma.test.mjs`, `node studio.test.mjs` y `node testjob.mjs`. Chromium táctil 390 × 844 con LC01 y ZIP privado de V002. Blender 4.3.2 con variante de prueba del Chiron, acabado y sello en zona de ensayo, 79 963 y 17 967 triángulos. No subir archivos de pruebas. CI de taller sin coches activos en coches.txt no valida Roblox.
- Siguiente paso. Obtener el enlace y permiso del Urus (el enlace LC04 es Gallardo). Crear un ID nuevo. Comparar con el Chiron en Studio y Safari real. El margen estimado del Chiron es solo 0,02 studs sin pelo. Quedan pendientes logos integrados, calidad del frente, mapa de normales, uniformidad del exportado, ajustes independientes por pasajero y prueba de publicación con autorización.
El modo directo usa un token de acceso preciso de corta duración limitado al repo, solo en memoria. Requiere escritura en Issues, Pull requests y Contents y lectura en Actions. El pedido es público. Confirmar publicación fusiona el PR del pedido tras verificar su rama, archivos y SHA. No se guarda el token. Se conserva el modo manual. Ejecutar node tools/taller/serie/testjob.mjs y node tools/taller/serie/forma.test.mjs.
- Escala (2026-12-17): `geometry.wheelbase` en studs = batalla real × 4,8. Sin él el coche se escalaba a la
  batalla del perfil LC0x (~3,5 studs/m) y quedaba pequeño para el R15 (pelo por el techo). taller.py añade
  como pintura el material de carrocería con más superficie si la declarada falta o cubre poco.

### Estudio automotriz · diseño por piezas, R15 e interiores (Claude, 2026-12-19)

- **IA por archivo** (`serie/ia.js`): «Preparar archivo» crea un ZIP con `INSTRUCCIONES.md`, vistas con números de
  pieza, `piezas.json`, texturas con posibles logos y `modelo.glb` (geometría con mallas `pNN__nombre`). Se sube a
  ChatGPT, Claude o al hilo del proyecto; vuelve `respuesta-lacity.json` (formato `lacity-diseno-2`). Por zonas:
  regenerar solo frente, trasera, interior… sustituye solo esa zona. «Versión local» = mismas operaciones sin IA.
- **Operaciones** (`serie/ops.js` ↔ `ac/components.py apply_ops`, mismas fórmulas): `material` (presets), `rejilla`
  (panal/barras/malla/lamas/diamante con UV plana), `luz` (sufijo `l`+hex → Neon en WorkshopBody), `tapar` (rellena
  el logo con el borde o pone el emblema LaCity) y `ocultar` (solo piezas pequeñas). Validadas una a una: las que no
  se pueden hacer se explican y no bloquean las demás. Historial por autor (IA, Local, A mano) con deshacer suelto.
  Van en la receta (`ops`); `finishes` antiguo sigue funcionando.
- **R15** (`serie/maniqui.js`): maniquí estándar sentado medido con rayos contra las mallas reales (techo desde el
  pecho sin asientos, pies apoyados en el suelo real con IK, rodillas, manos, hombros, cámara). «Ajustar asiento y
  cámara solo» mueve el asiento (±1,2 studs). El visor escala modelos en metros a 4,8 studs/m (`wheelbase()` en
  adapt.js), igual que el juego; antes WorkshopBody ignoraba `SeatOffset` si el coche traía `Wheelbase`.
- **Interior** (pestaña 4): vistas por asiento, piezas de interior por función, nombre o posición, grupos, materiales,
  emblema del volante e IA solo para el interior.
- **Interfaz**: Mis coches · 1 Abrir · 2 Adaptar y R15 · 3 Diseño · 4 Interior · 5 Publicar · Personalizar; barra de
  estado; el archivo se guarda en IndexedDB y «Continuar con …» lo reabre con sus cambios; «Ver como quedará en
  Roblox»; el acceso de GitHub puede recordarse en el dispositivo (enlace con el token ya rellenado).
- Regresión Chiron (privado, solo local): 40 operaciones de IA aplicadas en el visor y repetidas en Blender
  (`/mnt/project-files/taller/chiron-respuesta-lacity.json`). Límites: logos modelados dentro de una malla grande
  no se pueden quitar sin tocar la malla; no hay OCR (los logos en texturas los marca la IA o tú en el mapa).

## Física intercambiable
Vehiculos.json fija Open-Tire como motor inicial de ciudad y laboratorio. Los coches urbanos usan el motor del catálogo sin selector. Solo Physics Lab permite comparar modos. PhysicsEngine distingue neumático Raycer u Open-Tire. ArcadeCar es solo la etiqueta histórica que usan cámara, radio y taller. Ver [prueba urbana](../physics/STATUS.md).

Ambos modos usan Physics/Curb y comparten altura de bordillo con MapService. VehicleRecovery supervisa la salida del propietario y comprueba los requisitos del botón **Voltear coche**. Ver [pruebas](../physics/NEXT.md).

Las ruedas se montan respecto al centro del eje. ParkingFL/FR/RL/RR sostienen el coche al bajarse y dejan de colisionar al conducir. Ambos motores comparten Physics/Suspension. Se recortan los giros extremos y el chasis pierde velocidad al raspar suelo de costado o de techo. Al despegar de una rampa se reduce brevemente la gravedad efectiva. Open-Tire sincroniza el giro del neumático con su velocidad de rodadura al retomar contacto.

Las ruedas ignoran Terrain.Water. VehicleWater detecta cuándo el agua alcanza el chasis, apaga la tracción y hunde el coche con arrastre. El conductor puede salir. El coche inundado se reemplaza al generar otro. Los atropellos R15 conservan el ragdoll. El impulso adicional aumenta con el cambio de velocidad entre 20 y 60 studs/s. Se limita a 52 studs/s extra hacia delante y una velocidad vertical objetivo máxima de 60 studs/s.

## Mando y cabina
R2 regula aceleración y velocidad máxima hacia delante. Los gatillos se leen de tres formas a la vez (estado del mando, eventos y botón pulsado) porque en consola PS4/PS5 `GetGamepadState` puede no traer la presión; si no llega nada, vale el acelerador que Roblox pone en el asiento (2026-12-28, Caleb no podía acelerar en PS5). L2 frena y luego da marcha atrás progresiva hasta 54 studs/s a fondo, antes 36. El stick izquierdo dirige. Con R2 y L2 a la vez (W y S en teclado), el eje delantero frena y la trasera desliza al girar. La asistencia disminuye entre 25 y 65 studs/s y solo actúa sobre ruedas apoyadas. En Seguimiento, retroceder y detenerse conserva la orientación manual en cabina y exterior. El autocentrado se reanuda al avanzar a más de 1 stud/s. El copiloto delantero del taller cambia de vista con cruceta derecha, V o el botón táctil hasta primera persona. Cruceta izquierda sigue asignada a radio.
