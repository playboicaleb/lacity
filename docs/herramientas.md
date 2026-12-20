# Herramientas, conexiones y procedimientos

## Credenciales (nunca imprimir ni copiar valores)
- `ROBLOX_API_KEY`: secreto de GitHub Actions del repo (lo puso Caleb; ningún agente lo lee).
  Permisos: publicar lugares (universe-places write), `luau-execution-sessions`, Assets read/write.
  NO puede bajar .rbxm (asset-delivery: "Scope not authorized").
- Experiencia privada: universe `8161362986`, lugar `122314625297538`. Dueño de los assets:
  usuario Calepi19 (userId 402034317), inventario público. InsertService solo carga modelos de su inventario.
- Los agentes NO llaman a la API de Roblox directamente: empujan a una rama y un workflow hace la
  llamada con la clave. Desde los contenedores de agentes `apis.roblox.com` suele estar bloqueado.
- GitHub: el agente necesita acceso al repo para empujar ramas y abrir PR (Codex: conectar GitHub
  en ChatGPT > Codex). Fusionar = publicar: solo Caleb autoriza.

## Workflows (`.github/workflows/`)
| Workflow | Se dispara con | Hace |
| --- | --- | --- |
| `ci.yml` | cualquier push/PR | `stylua --check src`, `selene src`, `rojo build` |
| `publish.yml` "Publicar en Roblox" | push a `main` (no si solo cambian `*.md`/`docs/**`) o manual | build + publica la versión en vivo. **Requiere permiso de Caleb** |
| `inventory.yml` "Analizar modelos" | push a `claude/**` o `codex/**` que toque `tools/cloud/**` | sube la rama como versión GUARDADA (no publicada) y ejecuta `tools/cloud/analyze_models.luau` en un servidor real; imprime los logs |
| `cars.yml` "Buscar coches" | push que toque `tools/cars/**` | busca en la tienda; resultados en la rama `claude/coches-datos` |
| `sky.yml` "Recursos del cielo" | push que toque `tools/sky/**` | HDRI de Poly Haven → skybox subido; resultados en `claude/cielo-datos` |
| `terrain.yml` "Texturas del terreno" | push que toque `tools/terrain/**` | baja/sube texturas CC0 o el modelo de variantes; resultados en `claude/terreno-datos` |
| `textures.yml` "Texturas de la ciudad" | push que toque `tools/textures/**` | sin marcas: hoja de candidatas (rama `claude/texturas-datos`); con `subir`: sube `chosen.txt`; con `probar`: versión GUARDADA + cuenta piezas por variante |
| `import.yml` "Importar modelos" | push que toque `tools/import/**` | baja modelos glTF CC0 de Poly Haven (`models.txt`: slug y ratio), los simplifica con gltf-transform (sin Blender), los sube como Model y comprueba en un servidor que conservan el PBR. `solo_comprobar` = no sube, solo comprueba |

Los artefactos de Actions no se pueden bajar desde los contenedores: por eso los resultados van a
ramas `*-datos` (leer con `git fetch origin claude/coches-datos` o `gh api`).
Leer logs: `gh api repos/playboicaleb/lacity/actions/runs?branch=<rama>` y luego los logs del job.

## Probar un cambio en un servidor real ("Analizar modelos")
1. En tu rama, edita `tools/cloud/analyze_models.luau` con el script de prueba (puede hacer
   `require(SSS.MapService).build()` y medir). `__IDS__` se sustituye por los assets del inventario
   de Calepi19 creados después de la fecha de `tools/cloud/since.txt`.
2. Empuja. El workflow guarda la versión (sin publicar) y ejecuta el script (timeout 290 s).
3. Lee el log del job. Tras modificar el terreno haz `task.wait()` antes de lanzar rayos.
4. Los scripts de modelos (p. ej. A-Chassis) no corren ahí: su física solo se prueba en el juego.

## Herramientas locales
- Rokit instala rojo/selene/stylua (`rokit install`). Sin Rokit: binarios de sus releases de GitHub.
  Selene necesita internet para la API de Roblox (si falla en local, confía en el CI).
- Lógica pura (RoadGraph, Scatter, SkyModel) se prueba fuera de Roblox con el binario `luau`
  (github.com/luau-lang/luau/releases).
- Leer .rbxl/.rbxm sin Studio: Lune (0.10 para leer; para ESCRIBIR .rbxm que lea Rojo 7.4.4 usa
  Lune 0.8.9, con 0.10 se pierden MeshId/texturas). Parser propio en Python (lz4 + zstandard) para
  sacar scripts. Si un archivo falla por `Attachment.Tags`, quitar esas propiedades.
- Studio en la Mac de Caleb: necesario para generar TexturePack de MaterialVariants de terreno
  ("Save to Roblox"), y para pruebas visuales.
- Generador del mapa: `tools/terrain_to_roblox.py` y `tools/osm_to_roblox.py` (ver README y
  `docs/sistemas/mapa-calles.md`). Datos OSM desde extract.bbbike.org (Overpass bloqueado).

## Publicar (solo con permiso)
1. PR con CI en verde y prueba en "Analizar modelos" si toca gameplay o mapa.
2. Pedir permiso a Caleb citando el PR. 3. Tras su "sí", fusionar: `publish.yml` publica solo.
4. Caleb lo prueba en el iPhone (Roblox) y manda capturas.

## Ojos en la nube · inspección de geometría (#43)

El workflow `eyes.yml` se activa al cambiar `tools/eyes/**` o el workflow en una
rama codex o claude. Usa la versión **guardada** de esa rama y no publica el juego.
Configurar `tools/eyes/zone.json` (solo números) antes de subir. Vistas fijas opcionales en
`tools/eyes/shots.json` (`[{name, from, to}]`, coordenadas del mundo). Si el workflow ya existe en la
rama predeterminada también admite ejecución manual. Por defecto toma T1, lado
1500 studs (múltiplo de 4 entre 64 y 2000) e intervalo de cámara de 240 studs.

- `capture.py` ensambla los bloques Zstd/Base64 numerados emitidos por
  `export.luau`. Si falta un bloque repite la parte correspondiente contra la
  misma versión. Un fallo impide sustituir la última escena. Cada ejecución
  reconstruye el mapa, por lo que la decoración no determinista puede variar.
- En la rama `codex/mapa-datos`, consultar `inspector/scene.json` (versión y
  commit), `cameras.json`, `planta.png` y `alertas.png`. El norte es −Z.
  Las marcas rojas son muestras sospechosas, no diagnósticos concluyentes.
  Revisar `issues` y los PNG de cruce y conductor más cercanos. Las juntas,
  pasos a distinto nivel y objetos interpuestos pueden dar falsos positivos.
- Cada pieza contiene nombre, clase, forma, CFrame (XYZ y matriz por filas),
  tamaño, color hex, material, variante y transparencia. El terreno se lee
  de NO a SE por filas de 4 studs. Altura = floor(valor / 2) / 10. Bit bajo
  = agua. El booleano false indica que el rayo no devolvió superficie.
- Para redibujar sin clave, copiar la escena en `out/scene.json`, disponer de
  `docs/rutas/{ida,A,B}.csv` de #44, instalar las versiones de Three.js y
  Playwright de `eyes.yml`, instalar Chromium con `npx playwright install chromium`
  y ejecutar `node tools/eyes/render.mjs`. La cámara sigue las alturas viales
  de los CSV a +6 studs. Si la red cambia hay que actualizar esas trazas.
- Las vistas de 1280 × 720 reconstruyen cajas, cuñas, cilindros y esferas.
  MeshParts y uniones se representan por sus cajas. No reproducen los
  materiales, el renderizado ni la iluminación de Studio. No usar para juzgar
  el color del asfalto o el rendimiento del cliente.

## Mudar el juego a otro dueño (assets)
- `assets.yml` "Auditar assets" (push que toque `tools/assets/**`): lista cada id del código con su
  dueño y si es gratis (API pública, sin clave). Resultado de 2026-12-20 en
  `/mnt/project-files/assets/assets-cuenta-nueva.md`.
- En una experiencia de otro dueño solo cargan sus propios assets o los compartidos con ella
  (Creator Hub > Asset Manager > Permisos > Experiencias). Audio igual.
- Un grupo no puede "obtener" modelos gratis: `tools/assets/crear-paquete.lua` (barra de comandos de
  Studio) los mete en un Model `AssetBundle`, que se guarda a nombre del grupo. Su id va en
  `Config/AssetBundle.luau`; `AssetLoader` busca ahí antes de llamar a InsertService.
- Juego del grupo (2026-12-20): experiencia "La City Test", universe 10791107789, lugar
  92105548457971, grupo Iverion Studios 13904439. Cosas que hoy viven SOLO dentro del lugar
  (publicado desde Studio, versión 11): materiales del terreno LaCity Grass/Leafy/Dry en
  MaterialService (texturas del grupo, Poly Haven), coches V001 y V003 en
  `ServerStorage.AssetsLocales/<id>` (AssetLoader los mira primero) y el cielo del grupo.
  OJO: publicar con `publish.yml` (build de Rojo) los borraría. Antes de cambiar publish.yml al
  universe nuevo hay que pasarlos a assets del grupo (clave de Open Cloud del grupo).

- 2026-12-20: los scripts de subida (`tools/textures`, `asphalt`, `terrain`, `sky`, `taller/ac/subir.sh`, `import`) suben a nombre del grupo Iverion Studios (`ROBLOX_GROUP_ID`, por defecto 13904439; vacío = usuario Calepi19). Necesitan la clave de Open Cloud del grupo en `ROBLOX_API_KEY`.

- 2026-12-20: **juego.env** guarda el universe y el lugar donde publican y prueban los workflows
  (hoy La City Test 10791107789 / 92105548457971, juego de PRUEBA del grupo). Para el juego de
  verdad: duplicarlo en Roblox y cambiar esos dos números. La clave `ROBLOX_API_KEY` es del grupo.
  Si alguien tiene el lugar abierto en Studio (Team Create), Roblox responde "Server is busy" al
  guardar versiones por Open Cloud: cerrar el lugar antes de publicar o analizar.
  Coches V001/V003 y materiales del terreno (138553491045047, con TexturePack, texturas del grupo) son Models del grupo
  guardados desde Studio con "Save to Roblox". En la experiencia está activado "Allow Mesh / Image
  APIs" (lo necesita el océano).
