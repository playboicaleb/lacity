# Westside · ¿merece la pena conducir hasta aquí?

Propuesta del 11 de diciembre de 2026 para #43. Caleb prioriza el coche, una flota diversa y la sensación de ciudad costera viva de GTA VI. Mantener el relieve, la playa y la proximidad al mar de LaCity. Los nombres de destino describen funciones futuras. No se han construido tiendas, paradas ni vías.

**Decisión recomendada.** Probar A como referencia, reservar B para rediseño y aplazar cualquier expansión. El mayor beneficio potencial de B es cambiar de paisaje. Solo ahorra unos 4 s a 60 studs/s. No sacrificar una ladera para conseguirlo.

![Plano de las tres trazas](rutas.png)
![Comparación de alturas](perfiles.png)

## Qué cambió al medir en Studio

Prueba local en Server tras MapBuilt. Coordenadas X,Z en studs, altura Y. Rayos verticales desde Y 600 cada 5 studs en las tres comprobaciones, incluyendo extremos. Segunda pasada limitada a Road y Bridge para separar asfalto enterrado y terreno.

| Lugar | Medición | Interpretación |
|---|---|---|
| Costanera (−2032,−1592) → (−1867,−1596) | 165,05 en planta. Primeros 18 rayos sin Road/Bridge, primer impacto a 90, Y 62,39. Inicio Terrain 52,75. | Discontinuidad parcial en esa recta. No demuestra un túnel ausente ni 165 studs vacíos. El primer punto no cae en calzada. |
| Rampa (−2877,−2485) → (−2574,−2320) por el eje curvo | 378 aprox. Y vial 64,91 → 74,55, subida media 2,55 %. 77 impactos viales de 77. | No se reproduce el 24 % de la fuente. Entre 140 y 325 aparece terreno antes que el tablero en varias muestras. A 200, Terrain 74 frente a Bridge ≈70. Revisar cobertura y colisión antes de conducir. |
| Enlace B (−3247,2,−3061,4) → (−3345,2,−3167) | 144,07 en planta. Road 148,54 → Terrain 146,19, bajada neta 1,63 %. Solo 5 de 30 impactos viales. | El problema viene después. En B entre distancias 3400 y 3440 el terreno baja de 144,32 a 56,61, unos 87,71 en 40. No hay vía detectada allí. |

El corte está cerca de (−3432,−3065). Con el 12 % usado por el proyecto se necesitan al menos 731 studs horizontales para salvar solo ese desnivel, sin transiciones. Explorar un descenso lateral más largo o abandonar B. No aplanar la costa. El 219 % local es terreno, no pendiente de una carretera. La medición anterior de 75 % tampoco es evidencia de una vía construida.

## Cómo leer la propuesta

Se reconstruyeron ejes del Streets original ×2, sin residential/tertiary, por camino mínimo entre puntos impuestos. Ida por playa, rampa, (−2574,−2320), (−2193,−1905), centro, (−2173,−2458), cañón y mirador. La vuelta A desanda la montaña y baja por el cañón. B usa la línea al extremo de la calle 87 (índice desde cero), sigue 87 hasta el extremo compartido con 22 y conecta unos 28 studs con la costanera. Recorrer además la 22 completa sería un desvío. La vuelta comparte unos 3142 studs iniciales. Los trazados exactos de Claude no estaban adjuntos. Las diferencias de distancia se deben a los puntos elegidos y al ajuste a vértices. No se certifica transitabilidad.

- Red gris de MiniMap construido. Relieve de 23 360 rayos sobre Terrain cada 20 studs, sombreado sintético. Agua y ausencia de retorno en azul. Giros marcados si cambian más de 39° entre vectores de 60 studs con separación mínima de 120. No son instrucciones GPS.
- Desde 5 studs sobre el primer impacto, cada 100 de ruta se lanzaron rayos hacia el oeste y sur (0,4 a 1,9 rad desde −X hacia +Z), hasta 500, 900, 1400 y 2100 studs. Anillo si alguno toca Water primero. Indica agua visible geométricamente, sin identificar océano frente a canal ni garantizar encuadre, distancia de renderizado o vista desde el asiento. La franja más prometedora de B está después de 3600.
- T1 (−1987,−2105) avenida del centro, T2 (−3114,−2850) cañón bajo, T3 (−2920,−3396) y T4 (−3114,−3200) cañón alto. T1 primary y las demás secondary. Candidatas en rectas, con acera lateral comprobada por rayos en T1–T3 y geometría exportada de #44 en T4. T1 y T2 tienen palmera al otro lado. T3 y T4 sirven a ambas vueltas. Comprobar visibilidad, puerta, acceso a pie y espacio de apartadero. No parar en el carril.
- [Ida](ida.csv), [A](A.csv), [B](B.csv). Cada 20 studs, primera capa R calzada, B tablero, T terreno, S acera. y_vial es el primer impacto filtrado, incluso si está enterrado. Vacío significa sin impacto, no necesariamente agujero. En A fueron 81 muestras sin vía de 248 y en B 96 de 235. El camino de montaña original no coincide siempre con la red generada. Repetir sobre el eje construido antes de aprobar A. No hubo prueba al volante.

## Escala antes de ampliar el mapa

Separar carril pintado, espacio utilizable y distancia entre fachadas. La libertad de pasar junto a un autobús depende también del giro trasero, la cámara y los obstáculos. GTA VI es la referencia de experiencia. La costa, los barrios transitados, el tráfico mixto y las fachadas con actividad deben leerse a velocidad de coche. Evitar copiar geometría o assets.

| Referencia | Qué aporta y qué no |
|---|---|
| [GTA V · estudio de METU](https://open.metu.edu.tr/bitstream/handle/11511/119054/260111FBE-%C3%96Z%C3%9CM-U%C3%87AN.pdf#page=144) | El extracto indexado sitúa algunos carriles en 5–6 m. No se pudo comprobar muestra o método en el PDF. Confianza baja, sin promedio oficial. |
| [GTA VI · entrevista sobre el mundo](https://www.gamesradar.com/games/grand-theft-auto/we-dont-consider-ourselves-to-be-the-masters-of-anything-gta-6s-rob-nelson-on-building-lived-in-open-worlds/) | No encontré un dato métrico reproducible por tipo de calle. No deducir metros de una toma en perspectiva. Para contrastar material propio, medir carril/coche en la misma sección rectificada y repetir en varias avenidas, calles y curvas. |
| [Cities: Skylines](https://cslmodding.info/scale/) | Guía comunitaria, vía básica de 16 m y carril de 4 m. Referencia de ocupación urbana, no de conducción. |
| [Euro Truck Simulator 2](https://blog.scssoft.com/2011/03/euro-truck-simulator-2-roads-and.html) | SCS explica que amplió carriles por la imprecisión del teclado a costa de la percepción de escala. En LaCity comprobar el táctil por separado. |
| [BeamNG](https://www.documentation.beamng.com/world_editor/tools/road_architect/profile_editing/) | Su editor separa ancho y función por carril. Sirve para diseñar secciones distintas sin escalar todo el mundo. |
| [Los Ángeles, Avenue I](https://planning.lacity.gov/odocument/353f3ac5-7e31-4847-887c-bbc2c0dc05c5/ENV-2021-7160-I.pdf#page=104) | Ejemplo de 70 pies de calzada dentro de 100 totales, unos 21,34 y 30,48 m. No toda la sección es espacio de circulación. |

[Roblox](https://create.roblox.com/docs/physics/units) usa 0,28 m/stud como referencia. El comentario de Cars usa 2,9 studs/m y la geografía tiene compresión radial. Usar studs y proporción respecto a la flota para decidir. A 0,28, 72 studs ya son 20,16 m de calzada. Con dos aceras de 8 quedan 88 studs de sección, 24,64 m. Ensanchar asfalto no garantiza espacio para comercios.

En MiniMap 557 de 1130 segmentos tienen ancho 57 y 479 tienen 72. Es recuento de segmentos, no porcentaje de longitud. MapService pinta cuatro carriles desde 56 y reserva visualmente 2,4 de cuneta por borde con acera. La cuneta no es una barrera física. Estimación de carril exterior sin cuneta, antes de descontar pintura.

| Calzada | Carril nominal | Exterior | Margen por lado con ancho 8 / 10 / 12 studs |
|---|---:|---:|---:|
|57|14,25|11,85|1,93 / 0,93 / −0,08|
|72|18|15,60|3,80 / 2,80 / 1,80|
|78|19,50|17,10|4,55 / 3,55 / 2,55|

8, 10 y 12 son hipótesis de sensibilidad. En Studio el Ventura temporal dio caja visual 9,38 y chasis 8,63. No fija la escala final. El salto entre 55 y 56 puede reducir bruscamente espacio por carril. Probar redistribuir 57 en dos carriles y espacio de servicio antes de ensanchar. Mantener 72 como control de cuatro carriles. Validar motos, sedanes, SUV, pickups, furgones, autobuses y camiones, incluidos giros de 90°, dos vehículos grandes en paralelo, adelantamientos, aparcamiento y cámara. Reservar recorridos especiales para articulados solo si lo exige el barrido medido.

De 3134 Plot, medianas por dimensión ordenada 15,2 y 26,6. Solo 44 admiten 60 × 60 y 8 admiten 100 × 100 por tamaño declarado. Son sondas, no requisitos. El rectángulo no verifica pendiente, retiros ni propiedad del suelo. Revisar agrupación de solares contiguos y acceso de servicio antes de extender Los Ángeles. Ensayar un edificio grande con entrada, aparcamiento y parada sin invadir la acera. Ampliar solo si no cabe el programa o falta una experiencia de conducción distinta.

## Tiempo de jugador y prueba de decisión

Modelo de distancia horizontal dividido por velocidad media efectiva, en segundos. A pie se midió WalkSpeed 16 en Studio. Las velocidades de coche son escenarios, no telemetría. No usar velocidad máxima de ficha. La columna a pie mide coste de distancia, sin garantizar aceras. Los tiempos no incluyen buscar coche, estacionar ni llegar a la puerta.

| Recorrido | Studs | A pie 16 | Coche 40 | Coche 60 | Coche 90 |
|---|---:|---:|---:|---:|---:|
| Ida |7807|488|195|130|87|
| A |4925|308|123|82|55|
| B |4673|292|117|78|52|
| Ida + A |12732|796|318|212|141|
| Ida + B |12480|780|312|208|139|

En una sesión hipotética de 10 minutos, un circuito a 60 consumiría cerca del 35 %. Es razonable si conducir es la actividad y costoso si solo se busca comprar algo. La parte común de vuelta consume unos 52 s a 60. El primer cambio de ruta llega tarde. Probar un motivo para detenerse en el mirador y una decisión de camino antes, sin añadir kilómetros por defecto.

**Hipótesis para probar con Caleb, sin fijar objetivos finales.** De estacionamiento a puerta, 5–15 s (80–240 studs a pie). Entre actividades cercanas, 30–60 s de coche. Para un paseo voluntario, probar el circuito de 3–5 min. Registrar también tiempo parado y caminata obligatoria. Si una gestión exige 45 s conduciendo, 15 buscando plaza y 15 andando por sentido, ya cuesta 2 min 30 ida y vuelta antes de jugar la actividad.

Primero validar un barrio con volúmenes provisionales, sin modificar el relieve. Comparar con la misma hora, tráfico, cámara y flota en iPhone y Mac, cinco pasadas por sentido por variante como piloto. Tomar mediana y peor caso de tiempo puerta a puerta, invasiones, choques, retrocesos, giros perdidos, tiempo sin decisiones y FPS. Preguntar qué punto recuerda el jugador y si repetiría el paseo sin recompensa. Si falla un giro, revisar radios y aparcamiento antes de aumentar el ancho global. Si falta espacio tras agrupar solares, simular otra extensión de LA y comparar tiempo jugable, vistas y coste móvil. Ninguna prueba futura está autorizada por este documento.
