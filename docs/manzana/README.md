# T1 · tres formas de llegar a la misma manzana

**Mantendría C con el paseo de B.** Permite aparcar, volver a casa, comprar y quedar en la plaza sin depender de un evento. La primera mejora sería estudiar una puerta al sur de los apartamentos. La diagonal anterior cruza una plaza de aparcamiento y podría quedar bloqueada por un coche.

[Decisión de Caleb y plano de Claude y Codex, §8–9](https://github.com/playboicaleb/lacity/blob/5773162/docs/manzana-piloto/README.md) · [Mirador en #55](https://github.com/playboicaleb/lacity/blob/ba0e380/src/server/Services/Mirador.luau) · [Huellas en studs](huellas.csv)

Comparación documental del 12 de diciembre. C usa las dimensiones objetivo de los solares de Mirador, con giro aplicado. A y B son distribuciones de estudio basadas en las alternativas de Claude. La rama de pruebas avenida-t1-pov puede ocultar los edificios. Los planos no describen el estado en vivo.

| Opción y destino | Huella de edificios | Desde P | Ágil a 12 | Sprint a 28 |
|---|---:|---:|---:|---:|
| A · concesionario | 31,6 % | 191 | 15,9 s | 6,8 s |
| B · hotel | 29,8 % | 66 | 5,5 s | 2,4 s |
| C · puerta lateral | 28,6 % | 140 | 11,7 s | 5,0 s |
| C · acceso sur propuesto | igual | 65 | 5,4 s | 2,3 s |

Son tiempos ideales en planta según [Ágil](../laboratorio/README.md). Excluyen aceleración, desniveles, maniobras y entrada a interiores. P representa el centro del pasillo, no la puerta de un coche. Son destinos distintos con igual acceso. La línea común recorre 250 por la secundaria y 64 hacia P, unos 5,2 s ideales a 60 studs/s. El giro está esquematizado. Entrar y salir por SE, reservar NE para servicio y T1 para taxi. Evitar que la cola invada el cruce. En P el peatón comparte el pasillo hasta salir de las filas. Comprobar visibilidad y marcha atrás antes de adoptar esa solución.

## C · barrio y paseo costero

![Plaza conectada a viviendas y mirador](C.png)

La línea turquesa evita las plazas. Desde (0,336) pasa por (0,299), (−54,299) y (−54,260) hasta (−44,260). Suma 140 frente a 117,3 de la diagonal de §9.4. A v = 319 esa diagonal ocupa u ≈ −29,6, dentro de la banda de plazas. La alternativa corta en terracota pasa por (0,299), (−20,299) y (−20,291). Requiere una entrada nueva en la fachada sur. Mantendría también la entrada del lado de la plaza. El hueco entre edificio y P mide 14. Hay que comprobar el modelo real, el zócalo y la pendiente.

Desde la casa, la plaza queda a 156,1 y el balcón otros 182,5. Caminar ambos tramos a 12 toma 28,2 s. El café y la plaza dan motivos para interrumpir la caminata. Mantener despejado el eje al agua. El paso SO y el balcón son una propuesta de continuidad peatonal sobre una caída pronunciada. La bajada a la playa permanece sin resolver.

## A · galería del motor

![Patio de exhibición entre concesionario y taller](A.png)

El escaparate anuncia el destino desde T1. Se cruza el patio para recoger un coche y mostrárselo a otros jugadores. La distancia supera el objetivo de 120. Reservaría una entrega secundaria en el patio, con servicio desde NE y peatones separados. La joyería y el taller deben funcionar por sí solos cuando haya pocos jugadores. Usaría este conjunto una vez cerca de otra salida de autopista.

## B · terraza costera

![Hotel y jardín abiertos al acantilado](B.png)

El hotel recibe por la cara sur. El salón se abre al jardín y el paseo desemboca en el balcón. La terraza ofrece un punto de encuentro sin exigir vivienda. El volumen de 196 × 93 puede bloquear vistas desde el interior. Conservar el jardín y probar la vista antes de plantear altura, ascensor o aparcacoches. A diferencia de la idea inicial, se mantiene P en superficie para comparar con las otras dos.

## Qué trasladar a otro barrio

- Origen T1 (−1987, −2105). X ≈ −1987 + 0,720u + 0,694v. Z ≈ −2105 − 0,694u + 0,720v. Las calles se rectifican. Los límites interiores son u de −254 a 124 y v de 72 a 376. Quedan 378 × 304 = 114 912 studs². Referencia de dos píxeles por stud en el PNG original.
- La [sección de 144](../sistemas/mapa-calles.md#avenida-principal-del-laboratorio) quita 28 de fondo frente a 88 centrados. Aquí quedan 304. En un frente de fondo original 180 quedarían 152. Revisar cada solar antes de repetir. La mediana y la parada se mantienen fuera del carril de paso.
- Repetir la conexión entre aparcamiento, destino cotidiano y espacio común. Variar siluetas, actividad y orientación según relieve. Reservar el borde panorámico para lugares donde exista una vista real.
- Móvil por validar. C reparte nueve volúmenes, A cinco y B cuatro. El recuento no mide FPS. Comparar desde el acceso, el taxi y la plaza con igual cámara, revisar que el personaje no tape la señal y medir tiempos de fotograma y memoria en el mismo teléfono. Priorizar exteriores y abrir interiores según actividad.
