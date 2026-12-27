# Arquitectura

## Árbol de Rojo (`default.project.json`)
| Carpeta | Destino en Roblox | Qué hay |
| --- | --- | --- |
| `src/shared` | ReplicatedStorage.Shared | `Config/` (números del juego), `Net/` (RemoteEvents), `Sky/`, `Vegetation/`, `Vendor/WindShake` (MIT, no lintear) |
| `src/server` | ServerScriptService.Server | `init.server.luau` + `Services/` |
| `src/client` | StarterPlayerScripts.Client | `init.client.luau` + `Controllers/` + `Sky/` |
| `assets/Props.rbxm` | ServerStorage.Props | Props de Fallstreet (escrito con Lune 0.8.9) |
| `src/server/MapData/<Zona>/` | — | Datos generados del mapa (enormes: no leer) |

Lighting y Workspace (StreamingEnabled) se configuran en `default.project.json`.

## Arranque
- Servidor: `init.server.luau` requiere `Shared.Net` y arranca en orden MapService, DataService,
  EconomyService, JobService, VehicleService, SkyService, VegetationService (`start()` con pcall).
- Cliente: HudController, VehicleController, SpeedController, SkyController; luego
  VegetationController (recibe el SkyController para la calidad).

## Servicios (servidor)
- `MapService`: construye terreno, calles (RoadGraph + RoadMesh), parcelas y props. `MAP_SCALE = 2`.
  Interruptores: `BUILDINGS`, `BUILD_SPECIALS`, `DROP_ROADS`. Guarda `lastMesh` para medir.
- `RoadGraph` (puro, sin APIs de Roblox): limpieza, unión de cruces, poda, rasante.
- `RoadMesh`: cintas de calzada y abanicos de cruce. `Surfaces`: MaterialVariants por superficie.
- `Architecture`: edificios por código (apagado). `LibraryService`: carga modelos de la tienda de
  `Config/Models.luau` por InsertService, borra sus scripts y los ancla.
- `DataService` (guardado con bloqueo), `EconomyService` (único sitio donde cambia el dinero),
  `JobService` (taxi), `VehicleService` + `CarSkins` (coches), `SkyService`, `VegetationService`.
- `MemoriaService`: marcas invisibles (`workspace.Memoria`, etiqueta `Memoria`) de lo que irá en el mapa
  y aún no está listo (edificios de la playa, palmeras, arbustos). Ver sistemas/edificios.md.
- Edificios especiales llevan la etiqueta CollectionService "Special" y el atributo
  `Special` = bank/jewelry/gas/dealer/police/mansion (para robos y propiedades).

## Reglas de código
- `--!strict`. Precios y ajustes en `Config`, nunca dentro del gameplay.
- El dinero solo cambia en `EconomyService`. Todo RemoteEvent se valida en el servidor.
- Modelos de la tienda: siempre sin scripts al cargar (pueden traer virus).
