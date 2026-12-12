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
- Aceras, bordillo bajo, piezas "Verge" de césped, parcelas "Plot". Playa de ancho variable ([perfil y pruebas](terreno-vegetacion.md#playa-urbana)).
- Asfalto con MaterialPattern Organic para que no parezca mosaico.

## Medir (Analizar modelos)
`analyze_models.luau` compara `MapService.lastMesh` con lo construido cada 2 studs: saltos >1.5,
huecos, piezas torcidas, acera sobre asfalto, zócalos altos, franjas repetidas; imprime `SEGS`
para dibujar el trazado. Cuidado: un rayo justo en la junta de dos cuñas da falso hueco.
Última medida: ~0.10 % de saltos, ~2.9 % de puntos de cruce sin asfalto, build ~20 s.

## Estado
En pausa por decisión de Caleb. Si vuelve: pedir capturas concretas antes de cambiar nada.
