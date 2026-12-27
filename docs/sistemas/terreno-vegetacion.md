# Terreno y vegetación

## Texturas
- CC0 de Poly Haven / ambientCG: `tools/terrain/textures.sh` (workflow terrain.yml) las sube;
  ids en la rama `claude/terreno-datos`. Estado de moderación: `only_status`.
- **Regla:** una MaterialVariant para el TERRENO necesita el TexturePack que solo genera Studio.
  Proceso: crear el .rbxl con las variantes, Caleb lo abre en Studio en su Mac, "Save to Roblox",
  y el modelo resultante se carga en `Config/Models.luau` (actual: 103581471748300). En piezas
  (no terreno) las subidas por Open Cloud sí funcionan.
- `Terrain:SetMaterialSlot` funciona desde el servidor (ranuras 2-63).

## Terreno propio (2026-12-27)
Caleb pidió texturas y hierba hechas por Claude, sin la tienda.
- `tools/terrain/procedural.py` genera mapas de 1024 que se repiten (color, normal OpenGL, rugosidad):
  `beach` (pisoteada), `beach_wet`, `sand` (ondas de viento, para dunas), céspedes `barrio` y `pradera`
  (más parque, california, jardin y salvaje) y tierras `colina` (más agrietada, grava y bosque).
- `tools/terrain/grass_mesh.py` crea la hierba 3D (briznas curvas por las dos caras y flores amarillas)
  y la guarda en `LaCityMeadow.glb` con parches de 4x4 studs. Roblox la importa como MeshParts con
  TextureID (sin SurfaceAppearance). Modelo del grupo: 94661952361980.
- `tools/terrain/own.sh` (terrain.yml con `only_own`) genera y sube todo. Los ids están en
  `own.json` de `claude/terreno-datos` y en `own-variants.project.json`. Ojo: sin `only_*`, terrain.yml
  vuelve a subir las texturas de ambientCG.
- Zonas (`MapService.surfaceMaterial`): Sand = playa, Mud = orilla mojada (h < ~0,55), Grass = barrio,
  LeafyGrass = pradera (manchas grandes y h > ~120), Ground = tierra. Resultado medido: 29 % barrio,
  31 % pradera, 9 % tierra y 4 % de playa. El bioma `meadow` (Sampler) reparte MeadowTall/Short/Flowers.
- Paso pendiente: abrir `/mnt/project-files/terreno/LaCityTerrenoPropio.rbxl` en Studio y volver a pegar
  los mapas. Después, "Save to Roblox" desde el grupo y poner el id en `Config/Models.luau` con los overrides
  Sand, Mud, Grass, LeafyGrass y Ground → "LaCity Beach/Wet Sand/Lawn/Meadow/Dirt".

## Vegetación (PR 34, 39)
- `Config/Vegetation` (especies, biomas, calidades, `GRASS` = false ahora), `Vegetation/Scatter`
  (determinista), `Vegetation/Sampler` (rayo: bioma por material / pieza Verge / Plot),
  `VegetationService` (plantillas en RS.Vegetation), `VegetationController` (chunks de 64, pool,
  LOD, WindShake con GlobalWind, hierba interactiva SkinnedGrass, calidad = la del cielo + auto FPS).
- Jardines solo con casas (apagado). La ciudad está entre 15 y 140 de altura.
- Packs en el inventario: Landscaping 10840661513, Forest 6432306802, Ultimate Nature 10524735828,
  PBR Foliage 13536410655, Mediterranean 95016802576171, SkinnedGrass 87377915371959.
- Error conocido: plantas sobre el asfalto de algunas avenidas (en pausa).

## Playa urbana

En Westside, `MapService.widenBeach` eleva celdas de mar abierto antes del suavizado.
El ancho de propagación varía de 280 a 590 studs y baja a 360 frente al balcón.
La propagación cuenta pasos horizontales y verticales. El ancho perpendicular real
depende de la orientación y de la arena previa. Los últimos 45 a 90 studs de perfil
suavizan la entrada al agua. El perfil original se conserva desde la estación
6450 hacia la marina. Se limitan los intentos de decoración a unos 390 en promedio,
con máximos de 220 sombrillas y 12 torres si hay modelos disponibles.

### Medición

Con la malla ×2 de 66db896 y los polígonos de agua, antes de suavizar y voxelizar,
610 cortes cada 10 studs entre las estaciones 400 y 6490 dieron 241 → 412 studs
de arena continua media (67,5 → 115,4 m a 0,28 m/stud). Se cuenta desde el mar
hasta salir de 0 ≤ Y < 6, con muestras cada 2 studs sobre el eje transversal de
`tools/cloud/analyze_models.luau`. Ninguna celda cambió al sur de Z = 2350.
Desde el ojo de la sección 9 de #46, a 1 radián, la orilla pasa de 778 a 830 studs.

El workflow «Analizar modelos» mide la franja continua más larga en 61 cortes del Terrain construido (paso 10)
y lanza seis rayos contra la escena completa desde el futuro balcón. Revisar
PLAYA y BALCON. Confirmar en móvil la vista a 900 y 1400, la continuidad a pie,
el acceso a la marina, el tiempo de fotograma y la carga de decoración al recorrer la costa.

### Carga al conducir
Workspace pide un mínimo de 256 studs y apunta a 1280. PauseOutsideLoadedArea frena
la simulación al salir de una región cargada. VehicleService anticipa hasta 420 studs
por la trayectoria del coche con una petición a la vez. El cliente precarga mapas de
Sand 1 y asfalto. El nivel de detalle final depende del dispositivo y de Roblox.
La vegetación revisa tanto la posición actual como la prevista (hasta 85 % del radio).
La densidad nueva se aplica al cargar zonas sin vaciar las plantas visibles.

## Oleaje de El Guest

La superficie nativa de Westside sigue en Y=0 y conserva la natación y la detección de inundación. Usa el tono verde azulado, los reflejos y la transparencia de Playa también en el horizonte y en dispositivos sin malla. La ola nativa mide 0,08 para mantener movimiento de fondo. La malla usa Gerstner de Water Lab y comparte el sombreado de sol y cielo de `Physics/BeachLook`. La proximidad a la costa se calcula con la ocupación del Terrain.

`Physics/SeaSurface.height(x, z, t)` devuelve la altura teórica en studs o nil
en seco o sin Terrain cargado. Para el futuro casco, tomar una sola muestra de
`workspace:GetServerTimeNow()` por paso y usarla en proa, popa y ambos costados.
La consulta corrige el desplazamiento lateral. La exposición a las olas se
estima con las celdas de agua vecinas, también en la marina. La consulta simple
lee Terrain en cada punto. Reutilizar una región al implementar la flotación.

`OceanController` muestra las crestas sobre el agua nativa. Busca agua cargada hasta
480 studs frente a la cámara y adelanta el centro de la malla 48 studs desde el
primer contacto. SkyDev recibe «Malla de oleaje activa» al dibujar por primera vez
o un aviso si la malla falla. El aviso confirma la ejecución, no la calidad visual.
La malla sigue las celdas del mundo, reduce su extensión en táctil y se funde
en los bordes. La espuma avanza por las franjas de agua próximas a la costa y aparece en crestas altas. Faltan estelas y fuerzas
sobre el casco. El oleaje visual carece de colisión y no afecta a Open-Tire.

### Ondas finas (capa 2)
`Physics/Ripples` calcula un normal map de 128×128 que se repite cada 36 studs:
diez ondas con vectores enteros y dispersión de aguas profundas redondeada a ciclos
enteros, 64 fotogramas en un bucle exacto de 4 s. El fotograma sale del reloj del
servidor, igual en todos los clientes. `OceanController.ripples` lo genera repartido
entre fotogramas, crea las imágenes con `CreateEditableImage` y una SurfaceAppearance
con `CreateSurfaceAppearanceAsync` (rugosidad 22/255, sin metal). Con SurfaceAppearance
Roblox ignora los colores por vértice, salvo con AlphaMode Overlay y ColorMap
transparente: así se conservan el color y la espuma de la malla. Las UV van en
coordenadas del mundo. Sin mipmaps: si brilla de lejos, subir TILE o bajar SLOPE.
Medido en servidor real: 23 ms tablas + 1.er fotograma, 10 ms cada fotograma más.
Prueba local `luau tools/ocean/ripples.luau`. Si falla, queda el plástico y un aviso.
Referencias: Sea of Thieves (SIGGRAPH 2018), Uncharted (GDC 2012). Falta: espuma
con textura, rompientes, estela del barco y una ola artística para la llegada.

Para probar, revisar **Security → Allow Mesh / Image APIs** en la experiencia
privada. Si Roblox no permite crear la malla o agota su memoria, queda el mar
nativo y un aviso de El Guest en Output. No se necesitan assets de la tienda.
En Studio y iPhone, acercarse a la playa, mirar hacia el horizonte, caminar
por la orilla, nadar, sumergirse y salir. Comprobar el paso a la marina,
los bordes al girar la cámara y que las crestas coincidan entre clientes.
Verificar que un coche sigue inundándose al entrar el chasis en el agua.
