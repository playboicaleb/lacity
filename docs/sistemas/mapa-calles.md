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
- Asfalto: ver "Asfalto realista" abajo.

## Asfalto realista (PR de `claude/asfalto-realista`)
- `Config/Asphalt.luau`: estilo por tipo de calle = MaterialVariant + tono de la pieza. El Color de la
  pieza MULTIPLICA la textura: el antiguo 52,52,55 la dejaba al ~20 % (negro). Tonos ahora claros.
- Solo 2 juegos PBR compartidos (6 imágenes, 1024, CC0), en `default.project.json` > MaterialService
  (en piezas funcionan sin Studio): `LaCity Asphalt Worn` = Poly Haven asphalt_04 (media 134,129,126,
  12 studs/tile) y `LaCity Asphalt Fresh` = ambientCG Asphalt031 (media 120, 10 studs/tile). Organic.
- Estilos: avenue (primary), secondary, coastal (trunk o altura media < `COAST_Y` = 24), motorway,
  fresh (14 % de avenidas/secundarias por calle, determinista), parking (reservado: aún no hay solares).
  Un cruce toma el estilo de la calle de más rango que llega (`Rank`).
- Desgaste (piezas `Wear` de 0.04, sin colisión, consulta ni sombra, cada tipo a su altura para no
  parpadear): suciedad lateral junto a la cuneta (0.03), parches nuevos/viejos (0.05), grietas
  selladas (0.07), frenadas en la llegada a cruces de avenidas (0.085). Pintura sigue a 0.1.
- RoadMesh: los quads de calzada llevan `road` y los triángulos de cruce `node` (o `road` en remates).
- Medido en servidor (versión guardada 113): build 9.0 s, 84.6k piezas, 7 252 Road + 2 931 Wear
  (+3.5 %); 225/226 rayos dan en Road (la física no cambia: Road sigue siendo la misma pieza).
- Texturas: workflow `asphalt.yml` (`tools/asphalt/run.sh`). Sin `upload.txt` baja vistas previas y
  medias de color (106 candidatas, hoja en `docs/asfalto/candidatos.jpg`); con `upload.txt` sube.
  Ya subidas (`subido.txt`): el workflow solo corre si existe `upload.txt` o `preview`. Ids en la rama
  `claude/asfalto-datos`. El pack Realistic City trae Asphalt 1-4 con patrón Regular (mosaico);
  no se pudieron ver sus imágenes (leer ColorMap pide capacidad Plugin), quedan solo como respaldo.

## Calles por zonas con texturas propias (Caleb, 2026-12-27)
- **APAGADO Y GUARDADO PARA DESPUÉS** (Caleb, 2026-12-27, tras publicarlo en PR 215: "regresa a las calles como
  estaban antes... eso va pero después"). `Config/Asphalt.ZONES = false` y las 7 MaterialVariant movidas a
  `tools/calles/variantes.json`. Para volver: `ZONES = true` y copiar ese JSON dentro de MaterialService.
- Caleb vio 4 modelos hechos por Claude (`tools/calles/texturas.py` + fotos con `tools/calles/render.py`,
  Blender por pip) y eligió MEZCLAR POR ZONAS el 1 (nuevo), 2 (gastado) y 3 (costero). Descartado el de
  hormigón: "demasiado liso".
- Solo en la reforma: `Config/Asphalt.Zones` en unidades del boceto (marco u/v). Costa (v < 700) =
  costero; centro (u −700..1300, v 700..1450) = nuevo; autopista y ramales = nuevo; resto = gastado.
  El estilo se decide por punto (tramo, triángulo de cruce, pintura y acera), no por calle entera.
- MaterialVariant propias en `default.project.json` (en piezas funcionan sin Studio): `LaCity Asfalto
  Nuevo/Gastado/Costero` (Asphalt, 12 studs, Organic), `LaCity Pintura Nueva/Gastada` (Plastic, 8,
  Regular; la pieza tiñe blanco/amarillo) y `LaCity Acera`/`Acera Gastada` (Concrete, 7, Regular, junta
  en el borde). Grietas grandes y parches siguen siendo piezas Wear (no en la tesela, se repetirían);
  la zona "nuevo" no lleva parches ni brea. Si falta una variante, vuelve al gris único (`fresh`).
- Subida: workflow `calles.yml` (crear `tools/calles/subir`); ids en la rama `claude/calles-datos`.
- Medido en servidor (versión guardada): build 16.9 s; Road 522 nuevo, 1 721 gastado, 1 123 costero.

## Medir (Analizar modelos)
`analyze_models.luau` compara `MapService.lastMesh` con lo construido cada 2 studs: saltos >1.5,
huecos, piezas torcidas, acera sobre asfalto, zócalos altos, franjas repetidas; imprime `SEGS`
para dibujar el trazado. Cuidado: un rayo justo en la junta de dos cuñas da falso hueco.
Última medida: ~0.10 % de saltos, ~2.9 % de puntos de cruce sin asfalto, build ~20 s.

## Estado
En pausa por decisión de Caleb. Si vuelve: pedir capturas concretas antes de cambiar nada.

## Manzana piloto (#43)
En Westside, Mirador conecta la calle local de 30 studs tras la poda, antes de calcular
la rasante y el minimapa. El resto se coloca por rayos sobre Terrain. Origen T1 y ejes
del [plano §9](https://github.com/playboicaleb/lacity/pull/46). Aparcamiento abierto al SE.
Los locales, la vivienda y el taxi son referencias visuales sin mecánicas ni interiores.

### Avenida de T1
En el tramo de primaria entre los dos cruces de T1 se aplica la sección elegida
en el [laboratorio](https://github.com/playboicaleb/lacity/pull/44). Son 144 studs
con dos aceras de 16, aparcamiento de 9 por lado, cuatro carriles de 21 y mediana
de 10. El minimapa recibe 112 de calzada. El resto mantiene su ancho original.

Mientras se rediseña T1, SHOW_LOTS en Mirador mantiene ocultos los edificios,
zócalos y rótulos. TRAFFIC_LIGHTS en MapService desactiva los semáforos de
la red. Se mantienen los pasos, las señales ordinarias y los recorridos.

En la [variante C con paseo B](https://github.com/playboicaleb/lacity/tree/7349ba06b695fef9dbc5ba81e2c4678af9d7bb04/docs/manzana) la salida a pie del aparcamiento
sigue el pasillo hasta (0,299). La ruta a la puerta sur prevista mide 65 studs
y la lateral 140. Son reservas de acceso mientras no haya edificios. El camino
de la plaza a la calle NE pasa entre los dos solares de viviendas.

Las calles se generan sin tapas de alcantarilla ni rejillas metálicas en los cruces.
Se conservan las cunetas de hormigón y la distribución del mobiliario.

### Comparación dev en T1 (PR #195)

[Imágenes, referencias y propuesta de conectividad](../calles/README.md). La sección anterior sigue activa al entrar. En Westside el servidor prepara la variante al terminar la carga si hay un único jugador con `SkyDev`. El botón **T1 · Probar calles** cambia los modelos con sus colisiones y conserva la posición del jugador. La variante queda fuera de Workspace al desactivarse. El terreno, el minimapa y la poda del grafo permanecen como estaban.

`StreetProfiles` aporta cinco secciones a `RoadMesh.build` mediante su último argumento opcional. `inside` limita la selección a cintas completas en T1 y la boca contigua del oeste. Las entradas exteriores conservan su sección. El perfil de avenida mantiene 144 studs (6 × 12 de circulación, 10 de mediana, 2 × 9 de reserva y 2 × 22 de acera). La rampa baja el borde interior hasta 0,04. Los radios se inscriben si hay espacio y se mantienen las uniones existentes en ángulos extremos. La rasante se suaviza en una ventana de 40 studs con cambio máximo de 0,25 para respetar el terreno compartido.

Para probar sin Roblox, ejecutar `luau tools/eyes/test_profiles.luau`. En Ojos, la variante comprueba los seis carriles de la avenida, además del asfalto bajo la mediana. Los avisos antiguos del eje incluían la propia mediana. Las vistas no validan el comportamiento del vehículo ni el presupuesto del móvil.

## Reforma de calles
- Caleb (2026-12-22) quiere quitar todas las calles de OSM y rehacer la red. Base elegida: boceto v5e (u a lo largo de la costa, v tierra adentro). El juego ya construye el mapa al doble de los datos (`MAP_SCALE = 2`): el boceto mide lo mismo que el juego; solo se añade terreno al este para el aeropuerto.
- Fase actual, por decisión de Caleb: solo carreteras grandes (bulevar costero, avenidas, autopista, accesos al aeropuerto, subida a las colinas, entrada a la marina). Dentro de cada manzana grande queda terreno, sin calles de barrio ni parcelas. Todo el asfalto en el mismo gris (estilo `fresh`); el asfalto por zonas está guardado para después (ver "Calles por zonas"). La avenida de playa va a 600 studs del bulevar: en medio irán locales y pisos frente al mar.
- Datos: `tools/reforma/base.py` y `tools/reforma/trazado.py` generan `src/server/MapData/Westside/Reforma.luau` (`SOLO_GRANDES=0` exporta también calles de barrio y parcelas). `tools/reforma/vista.py [planta.json]` dibuja la planta y, si se le da, la medida en Roblox encima.
- Juego: desde 2026-12-27 la reforma es el mapa normal (`MapService.layout = "reforma"` por defecto; `"actual"` = calles OSM, solo con el botón dev de StreetLab, y es lo que usa «Ojos en la nube» sin `layout`). La reforma cambia calles, parcelas y puntos de interés, amplía la rejilla al este (`extendEast`), allana la explanada (`flattenAirport`) y construye un aeropuerto provisional. El botón dev de StreetLab alterna los dos trazados (≈10 s) y lleva al jugador al punto de aparición. T1 solo funciona en el trazado actual.
- Pruebas: `tools/cloud/analyze_models.luau` servía para construir la reforma en un servidor real (ver historial de PR 196-197); el workflow «Ojos en la nube» acepta `layout=reforma` y deja las fotos como artefacto (no toca `codex/mapa-datos`).
- Autopista elevada (PR 197): carretera con `b` y `e` (altura sobre el suelo en datos, 14 = 28 studs) sobre pilares cada 140 studs, con barreras; baja al suelo en sus extremos (420 studs). Rampas con `ramp = "a"|"b"` (extremo apoyado en el tablero): ramal al aeropuerto y salida a la avenida alta. No cruza ninguna calle a nivel. Glorieta de 220 studs de radio en el centro: las avenidas terminan en el anillo.
- Relieve y agua (Caleb, 2026-12-27): `Reforma.luau` trae `frame` (marco u/v), `flat` (rectángulos u/v de zonas de edificios: suavizado fuerte, mitad de desnivel y 15 % de ondulación, fundido en 500 studs; la playa por debajo de v=450 no se toca), `water` (solo la dársena de la marina) y `fill` (cauce del canal, que toma la altura media de alrededor). Medido en servidor real: pendiente mediana 2,7 % y p95 8,5 % en la ciudad.
- Pendiente: los cruces de la glorieta salen con placas grandes en dos lados; el resto de vistas en `tools/reforma/shots.json` (fotos en la rama `claude/reforma-fotos`).

