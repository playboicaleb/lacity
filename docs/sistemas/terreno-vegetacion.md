# Terreno y vegetación

## Texturas
- CC0 de Poly Haven / ambientCG: `tools/terrain/textures.sh` (workflow terrain.yml) las sube;
  ids en la rama `claude/terreno-datos`. Estado de moderación: `only_status`.
- **Regla:** una MaterialVariant para el TERRENO necesita el TexturePack que solo genera Studio.
  Proceso: crear el .rbxl con las variantes, Caleb lo abre en Studio en su Mac, "Save to Roblox",
  y el modelo resultante se carga en `Config/Models.luau` (actual: 103581471748300). En piezas
  (no terreno) las subidas por Open Cloud sí funcionan.
- `Terrain:SetMaterialSlot` funciona desde el servidor (ranuras 2-63).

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
