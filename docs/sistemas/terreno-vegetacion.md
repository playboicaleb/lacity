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
- Propuesta en `codex/reemplazar-sicomoro`: los parques usan `Fig` (`Fig1` del mismo pack Mediterranean) en lugar de `Sycamore`, conservando el peso 0.008; pendiente de fusión.
- Error conocido: plantas sobre el asfalto de algunas avenidas (en pausa).
