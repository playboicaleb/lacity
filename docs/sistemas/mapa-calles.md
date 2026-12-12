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

## Inspector 3D reutilizable · borrador #44

El trazado es provisional. No guardar coordenadas fijas como reglas ni arreglar las calles sin revisión.
El visor funciona sin red. Usa caras superiores XYZ en studs de bloques y cuñas, proyección
ortográfica y orden de dibujo por profundidad media. En solapes puede ocultarse una cara.
No reproduce el terreno, volúmenes completos ni la física de un vehículo.

1. Iniciar Play local en Studio. Esperar MapBuilt. Usar MCP **Server** para evitar streaming del cliente.
2. Ejecutar tools/inspector/export.luau por lotes con first 1, 301, 601… hasta el último lote corto.
   Concatenar las filas sin comillas en geo.csv, una por pieza. No cambiar de sesión ni regenerar
   City durante la extracción. Verificar totales R, S, B contra Road, Sidewalk, Bridge en City.
   Si cambia MapService revisar nombres, geometría y orientación de cuñas antes de reutilizarlo.
3. Ejecutar tools/inspector/bridges.luau en el mismo servidor y guardar su salida en Puentes.csv.
   Detener la prueba. Conservar juntos ambos CSV por versión fuera de src y de tools/cloud.
4. Desde la raíz ejecutar `python3 tools/inspector/viewer.py geo.csv Puentes.csv > LaCity3D.html`.
   Abrir en navegador, escoger tablero, girar, comparar cenital y perfil a escala vertical 1.
   Las mediciones usan studs originales. El número de tablero solo identifica la sesión.

El rayo recorre desde 100 studs sobre el centro superior hasta 500 por debajo y toma la primera
Road colisionable que detecta. clearance = Y superior del tablero menos grosor vertical menos
Y de esa Road. Vacío indica falta de impacto. Si Road queda por encima, el valor negativo no
mide penetración. Verificar capas, dirección y continuidad en varios puntos antes de diagnosticar.

Piloto del 11 de diciembre de 2026, 7 252 caras Road, 7 062 Sidewalk y 34 Bridge.
19 centros con valor no positivo, 15 sin impacto. De esos 19, seis detectaron Road por debajo
de la cara superior, trece a la misma altura o encima. No son 19 puentes defectuosos.
En C4 (X −1393,5, Z −1810,3), Y superior 81,375 y Road 80,406. Con grosor vertical 2,
la cara de Road queda 1,031 studs dentro del intervalo vertical del tablero. Ambas piezas tienen
CanCollide. Falta comprobar si debían pasar vehículos por debajo o si es un empalme.

## Visión de conducción · decisión de Caleb y propuesta para Claude

Caleb eligió combinar identidad de Los Ángeles, placer de conducir y vida de barrio para RP.
Conservar la elevación, las colinas, la playa ancha, la línea de costa y la cercanía de la ciudad
al mar. El trazado vial es provisional. Se puede proponer simplificar distancias y giros si mejora
la experiencia. Esta decisión no autoriza modificar el mapa, fusionar ni publicar.

**Propuesta para evaluar en papel.** Escoger sobre la red actual una ruta desde la playa hasta un
mirador, pasando por una avenida comercial, y volver por otra calle. Dibujar dos alternativas
sobre el mismo relieve, una que reutilice las avenidas actuales y otra con una conexión local
selectiva. Mostrar en qué punto se ve el mar, dónde se entiende el próximo giro sin minimapa
y dónde un taxi puede recoger a alguien sin bloquear la vía. Explicar qué gana y pierde cada ruta
al recorrerla en ambos sentidos. Evitar reintroducir toda la red residencial descartada en #24.

Usar Santa Mónica, Venice y Marina del Rey como referencia geográfica. GTA V y VI sirven para
conversar sobre ritmo, vistas y ambiente, sin copiar mapas, capturas ni recursos. El inspector
de #44 permite revisar pendientes y cruces. C3/C4 es una muestra técnica, no una ubicación elegida.
Antes de construir, presentar a Caleb las alternativas, las dudas y una recomendación.
Cuando se autorice un piloto, comparar las mismas cámaras y el mismo coche en Mac e iPhone.

## Revisión posterior de Claude y Codex

[Plano, perfiles, medidas MCP, escalas y tiempos](../rutas/README.md). B queda en estudio por el corte de terreno posterior al enlace.

## Avenida principal del laboratorio

El 11 de diciembre de 2026 Caleb eligió la variante de **21 studs por carril** para diseñar avenidas principales. Es una referencia de jugabilidad de LaCity. Las letras del laboratorio son independientes de las rutas costeras A y B. Las medidas del mapa existente siguen en el informe de rutas.

| Elemento | Distribución en studs | Total |
| --- | --- | ---: |
| Carriles de circulación | 2 por sentido × 2 sentidos × 21 | 84 |
| Mediana con palmeras | 1 × 10 | 10 |
| Estacionamiento lateral | 2 × 9 | 18 |
| Aceras | 2 × 16 | 32 |
| **Ancho de borde exterior a borde exterior** | **112 entre aceras + 32 de aceras** | **144** |

En la copia local de Studio se alternaron 18 y 21 studs con la misma cámara y el mismo sedán provisional. El suelo de asfalto medido bajo la mediana abarcaba 102 y 114 studs respectivamente. El prototipo dibujó 2 studs extra en total al calcular los bordes. De ahí salen los 146 del laboratorio. Para el plano usar 144 según el desglose elegido y ajustar la geometría si se reutiliza la maqueta. Caleb dio por cerrada la comparación sin otra ronda con tráfico o peatones. La flota final, los giros y el rendimiento móvil siguen sin validar.

### Encargo para Claude en #43

- Proponer dónde cabe esta avenida conservando elevaciones, cercanía a la playa y vistas al mar. Señalar conflictos con parcelas, fachadas, cruces y pendientes. Cuestionar la sección donde quite demasiado espacio a los edificios.
- Diferenciar avenidas, secundarias y residenciales. Comparar recorridos puerta a puerta en coche y a pie, con prioridad al coche y acceso peatonal útil desde el estacionamiento. Considerar la variedad de vehículos sin fijar la escala por el modelo temporal.
- Entregar alternativas y una recomendación a Caleb. Codex puede revisar la geometría con Map Inspector. Mantener la propuesta en documentación hasta recibir autorización.

## Revisión de T1 del 12 de diciembre

[Planos A, B y C con recorridos desde el aparcamiento](../manzana/README.md) y [cámara y movimiento originales del laboratorio](../laboratorio/README.md). El acuerdo posterior está en el PR #46.
