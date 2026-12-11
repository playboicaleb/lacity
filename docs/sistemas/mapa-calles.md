# Mapa y calles

## Generación (fuera de Roblox, Python)
- `tools/terrain_to_roblox.py --area westside` (relieve, AWS Terrain Tiles) y después
  `tools/osm_to_roblox.py --area westside --input <extracto.osm.gz>` (calles, agua, costa).
  Zonas y densidades en `tools/areas.py` (`AREA_DESIGN`). Salida: `src/server/MapData/Westside/`.
- Créditos obligatorios en el juego: OpenStreetMap (ODbL) y AWS Terrain Tiles / USGS.

## Construcción (MapService, en el servidor)
- `RoadGraph`: `clean` (duplicados de OSM, extremos sueltos), `connectCrossings`, `prune`
  (fuera `DROP_ROADS` = residential/tertiary, ramales <320 studs, islas <1280), rasante por nodo
  (suavizado, pendiente máx. 12 %, cruces y curvas >25° planos), aplana el terreno bajo calles
  antes de `buildTerrain`. `smoothGround`: un solo suelo suavizado para la ciudad.
- `RoadMesh`: cintas de cruce a cruce con inglete + abanico por cruce (arco si >180°). Rectángulos o
  pares de WedgePart (cara alta en +Z).
- Aceras, bordillo bajo, piezas "Verge" de césped, parcelas "Plot". Playa: `widenBeach` (+280 studs).
- Asfalto con MaterialPattern Organic para que no parezca mosaico.

## Medir (Analizar modelos)
`analyze_models.luau` compara `MapService.lastMesh` con lo construido cada 2 studs: saltos >1.5,
huecos, piezas torcidas, acera sobre asfalto, zócalos altos, franjas repetidas; imprime `SEGS`
para dibujar el trazado. Cuidado: un rayo justo en la junta de dos cuñas da falso hueco.
Última medida: ~0.10 % de saltos, ~2.9 % de puntos de cruce sin asfalto, build ~20 s.

## Estado
En pausa por decisión de Caleb. Solo diagnóstico visual autorizado. Revisar con Caleb antes de corregir.

## Map Inspector · piloto del 11 de diciembre de 2026 (#43)
En Play local de Studio, Westside tardó 69,6 s. La cámara de edición se restauró al parar.
La sesión no identifica un commit de despliegue. No atribuir resultados al PR #42.
El esquema de 1 130 tramos de MiniMap es una proyección XZ redondeada, sin alturas.
Norte arriba (−Z), este +X. Columnas A–I desde X −4000, filas 1–10 desde Z −5000.
Cada celda mide 1000 studs por lado. No interpretar el dibujo como superficie construida.

- C3 · [Sector](../../tools/inspector/piloto/Sector.jpg) y [Conductor](../../tools/inspector/piloto/Conductor.jpg).
  Cámara (−1775,107,−2288), 3,1 studs sobre Road. Planta visible dentro del carril.
  Hipótesis previa sobre Sampler sin confirmar. Contrastar el punto de plantación con Road antes de proponer un filtro.
- C4 · [Cruce](../../tools/inspector/piloto/Cruce.jpg), [Detalle](../../tools/inspector/piloto/Detalle.jpg)
  y [Acceso](../../tools/inspector/piloto/Acceso.jpg). Cerca de X −1470, Z −1850 se ven aristas
  irregulares y cambio de material al llegar al tablero. Comparar secciones de buildBridges y RoadMesh
  antes de plantear una transición de anchos. No se comprobó discontinuidad física.

### Repetir sin editar el lugar
1. En Studio local iniciar Play. Esperar MapBuilt y MiniMap. En MCP Client devolver
   `game.ReplicatedStorage.MiniMap.Value` y guardar el texto sin comillas como mini.txt en otra carpeta.
2. Ejecutar [camera.luau](../../tools/inspector/camera.luau) en Client cambiando vista por cada nombre.
   Esperar estabilización, comprobar CFrame y usar screen_capture sin posición. Guardar Nombre.jpg.
   Igualar formato (1239 × 1080), luz y clima para comparar. Parar Play al terminar.
3. Desde la raíz ejecutar `python3 tools/inspector/atlas.py tools/inspector/piloto > /tmp/atlas.html`.
   Sustituir piloto por la carpeta nueva para repetir. Los textos describen solo el piloto.
4. A Y 620 solo quedaron copas visibles en C3. No diagnosticar vacíos desde altura.
   Falta un mosaico cenital con solape, control de carga por sector y recorrido continuo.
   No tocar src ni tools/cloud para ejecutar este inspector.
