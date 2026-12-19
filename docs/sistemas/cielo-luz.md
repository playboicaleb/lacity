# Cielo, luz y materiales de calle

- `src/shared/Sky`: `SkyConfig` (momentos del día, climas, calidades), `Scattering` (Rayleigh/Mie/ozono),
  `SkyModel` (función pura), `SkyClock`. `SkyService` guarda hora y clima en atributos de
  `ReplicatedStorage.SkyState`; cada cliente calcula la hora con `GetServerTimeNow`.
- `SkyController` + `client/Sky/WeatherFX` + `DevPanel` (☀, solo el dueño del juego). En táctil, ☀ queda junto a la radio, a su derecha.
- En Roblox el sol sale a las 6, cenit 79.5° a mediodía, se pone a las 18.
- Skybox del HDRI Poly Haven `kloofendal_43d_clear_puresky` (`tools/sky/`, workflow sky.yml).
  Sol: disco liso 6196665106.
  El cliente conserva el cielo inicial mientras descarga las imágenes del skybox y cambia el
  fondo al completar la carga. La hora sincronizada se aplica desde el arranque.
- Ajustes de look (PR 30/31): bloom de día 0.12 umbral 2, Haze 1.6 (2.2 en horas doradas),
  saturación -0.1. Sin Blur ni DepthOfField.
- `Surfaces.luau`: texturas CC0 propias "LaCity ..." (default.project.json, Poly Haven/ambientCG,
  elegidas por Caleb 2026-12-12): acera concrete_pavement, cunetas y bordillos de parcela
  concrete_floor_worn_001, estuco beige_wall_001 + painted_plaster_wall, plazas PavingStones070.
  Overrides (Models.luau): Pavement/Brick/Pebble/Cobblestone/WoodPlanks/Slate → "LaCity ...".
  Del Realistic City Pack (99479110531330) quedan parches Asphalt 2, Old Brick, Sand 1, Mud, Ground 1.
  Nuevas texturas: workflow "Texturas de la ciudad" (`tools/textures`: candidatas → hoja, `subir`, `probar`).
- Arena y roca CC0 ya subidas (ids en la rama `claude/texturas-datos`, Sand y Rock) pero el
  TERRENO necesita pasarlas por Studio (TexturePack): pendiente con Caleb en la Mac.
- Farolas: `StreetLightController` (cliente) coloca de noche 28 focos (SpotLight hacia abajo +
  PointLight suave) en las farolas más cercanas con etiqueta `StreetLamp` (LibraryService.prop).
  Coste fijo aunque haya 332 farolas. Noches más claras (exposición y OutdoorAmbient) en SkyConfig.
- Pendiente: partícula de lluvia y decals de grietas/suciedad (Caleb tiene que descargarlos).
