# LaCity (nombre provisional)

Juego de Roblox de mundo abierto en una ciudad ficticia inspirada en el Los Ángeles real.
Los nombres de la ciudad, distritos, marcas y moneda son provisionales: los elige el fundador del proyecto.
Todo el mapa, los nombres y las marcas son originales. No se usa material de otros juegos.

Agentes de IA (Claude, Codex): empezar por [AGENTS.md](AGENTS.md).

## Empezar

1. Instala [Rokit](https://github.com/rojo-rbx/rokit) y ejecuta `rokit install` en esta carpeta.
2. Instala el plugin de Rojo en Roblox Studio (`rojo plugin install`).
3. Ejecuta `rojo serve`, abre un lugar vacío en Studio y pulsa **Connect** en el plugin.
4. Pulsa Play. Arriba a la derecha verás tu dinero y el botón "Trabajar de taxi".

Para guardar datos en Studio: Game Settings > Security > Enable Studio Access to API Services.

## Estructura

| Carpeta | Va a | Qué contiene |
| --- | --- | --- |
| `src/shared/Config` | ReplicatedStorage | Números del juego: precios, pagos, destinos |
| `src/shared/Net` | ReplicatedStorage | Lista de RemoteEvents |
| `src/server/Services` | ServerScriptService | Lógica con autoridad: datos, dinero, trabajos |
| `src/client/Controllers` | StarterPlayerScripts | Interfaz y control local |

## Reglas del proyecto

- El dinero solo cambia en `EconomyService`, en el servidor.
- Todo RemoteEvent se valida en el servidor (distancia, tiempo, tipos).
- Los precios se cambian en `Config`, nunca dentro del gameplay.
- Nada de assets, nombres o capturas de GTA u otros juegos. Referencias: fotos y mapas del LA real.
- Antes de cada pull request: `stylua src` y `selene src`.

## Mapa del Los Ángeles real (relieve + calles)

El mapa se genera con datos públicos del Los Ángeles real. Solo se usa la forma del terreno, las calles y los edificios, nunca nombres ni material de otros juegos.

1. **Relieve** (colinas, playa, mar): `python tools/terrain_to_roblox.py --area westside` (necesita `pip install pillow`).
2. **Calles y edificios**: `python tools/osm_to_roblox.py --area westside`. Si la descarga directa falla, pide el extracto en [extract.bbbike.org](https://extract.bbbike.org) (formato OSM XML gzip) y usa `--input archivo.osm.gz`. También acepta el JSON de Overpass y el GeoJSON de overpass-turbo. Hazlo siempre después del relieve: este paso decide dónde hay ciudad según la distancia al mar, traza la carretera al mirador y aplana el terreno bajo las calles (si regeneras el relieve, vuelve a correr este paso).
   Con ese mismo archivo, `terrain_to_roblox.py --osm archivo.osm.gz` usa la línea de costa real para el mar y el puerto.
3. **Construir en Studio**: abre el lugar con Rojo conectado y escribe en la barra de comandos:
   `require(game.ServerScriptService.Server.Services.MapService).build()`
   Luego guarda el lugar. Al jugar ya no se reconstruye.

- Zona principal: `westside` (Santa Mónica, Venice y Marina del Rey). Compresión radial `d_juego = 0.6·d / (1 + d/6000)`: el centro casi a escala y las orillas más apretadas (unas 10:1 en área en total), colinas x1.3 y solo avenidas y calles largas (`--detail juego`). Zonas de densidad, torres y puntos de interés en `AREA_DESIGN` de `tools/areas.py` (desactivar con `--no-design`). Otras: `santa-monica`, `downtown`, `hollywood-hills`. Otra zona: `--bbox sur,oeste,norte,este --name Venice`.
- `--scale` = studs por metro (1.5). MapService multiplica todo por `MAP_SCALE` (2) al construir, para que el mapa quede a escala de avatar (~3 studs por metro). `--vertical 1.3` exagera las colinas.
- Todo queda en `src/server/MapData/<Zona>/`. El relieve se esculpe con Terrain (hierba, roca en pendientes, arena en la playa, agua en el mar); las calles se pintan de asfalto sobre el terreno.
- Créditos obligatorios en el juego: "Datos de mapa © colaboradores de OpenStreetMap (ODbL)" y "Elevación: AWS Terrain Tiles / USGS".
