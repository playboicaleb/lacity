# Manzana piloto · tres alternativas (propuesta de Claude, #43)

Fecha: 11 de diciembre de 2026. Solo es documentación: no cambia `src`, el mapa, Studio ni lo publicado.
Los nombres son provisionales (los elige Caleb). Se distinguen **medido** (datos del repo:
`Streets.luau` y `Heights_*.luau` ×2, sin `residential`/`tertiary`) y **supuesto** (sin comprobar en
Studio). La geometría, los planos a escala y los recorridos son trabajo de Codex con Map Inspector.

![Contexto](contexto.png)

![Esquema de las tres alternativas](alternativas.png)

## 1. Dónde y por qué
- **Medido:** T1 (−1987, −2105) no cae dentro de una manzana: está sobre el eje de la avenida, entre
  dos supermanzanas de ~1100 × 400 studs netos (desde #24 no quedan calles de barrio).
- **Piloto:** la cabeza costera de la supermanzana al SE de T1, con 444 × 369 studs netos (134 k studs²).
  Bordes: avenida de T1 (NO), calle del acantilado (SO), secundaria y enlace con la autopista (SE) y una
  **calle local nueva** a 440 studs del acantilado (NE). Coordenadas en el comentario de #43.
- **Medido:** el suelo va de 70 a 97. Baja ~5 % hacia el SE y sube ~2 % tierra adentro. La esquina norte
  toca el punto «Centro». La costanera queda ~120 studs al SO y unos 40-50 más abajo (**supuesto**:
  perfil del acantilado sin medir). El muelle está a ~760 studs y la salida de la autopista en la esquina
  sur, junto al corte de la costanera que Codex confirmó en Studio.
- **Por qué esta y no la del NO:** la del NO es más empinada (de 87 a 151) y no tiene la autopista al
  lado. Esta reúne coche (autopista y avenida), mar (acantilado) y ciudad (Centro) en 400 studs: así
  las tres alternativas se pueden comparar en el mismo sitio.

## 2. Los 144 studs y las «parcelas»
- **Medido:** los 3 134 `Plot` son las huellas de los edificios de OSM, no solares. En el piloto hay 11,
  de 13×23 a 123×221. No sirven para medir el espacio para edificios. El espacio real es la manzana.
- La avenida de 144 (frente a 88 hoy) le quita 28 studs al lado NO: de 369 a 341 de fondo (−7,6 %).
  **Aceptable aquí**, porque la supermanzana es grande. El problema estaría en las manzanas de menos de
  ~200 studs de fondo: allí usar la avenida secundaria de 84-96 (comentario de jerarquía en #43).
- Pido una cosa: **no poner estacionamiento en línea en la avenida delante de las entradas
  principales**. Mejor dejar una dársena de 9 para taxi y carga (T1 sirve) y meter el resto del
  estacionamiento dentro de la manzana. En el móvil cuesta aparcar en línea.

## 3. Reglas comunes de las tres
- **Llegada:** por la autopista (esquina S) o por la avenida (NO). En la avenida, como mucho 1 entrada
  de coches. Los accesos van por la SE y por la calle nueva NE.
- **Del coche a la puerta:** ≤120 studs (~8 s a WalkSpeed 16). Cada destino con su estacionamiento a
  la vista desde la calle y un letrero legible a 60 studs/s.
- **Desnivel de ~18 studs del NO al SE:** se aprovecha para un garaje con entrada por abajo (SE) y salida
  peatonal arriba (avenida). **Supuesto:** que la pendiente real lo permita.
- **Móvil:** pocos objetos grandes mejor que muchos pequeños. Interiores solo donde hay actividad.
  Botones (ProximityPrompt) grandes y a la altura del coche.
- **Seguridad del diseño:** los robos necesitan entrada, interior y 2 salidas distintas (una hacia la
  autopista y otra hacia la ciudad), para que la policía NPC tenga algo que perseguir.

## 4. Alternativa A · Comercial («la milla del motor»)
- **Qué atrae:** concesionario con escaparate a la avenida y a la autopista (coches con número de
  serie: el núcleo del concepto), taller de tuneo y una joyería en la esquina de la avenida.
- **Distribución:** fila de locales de 60-90 de fondo a lo largo de la avenida. Detrás, el patio de
  coches del concesionario y un garaje de 2 plantas en el desnivel. Hacia el acantilado, un café.
- **Por qué baja del coche:** comprar, vender o enseñar un coche, tunearlo y guardarlo. El robo a la joyería.
- **A pie:** del garaje al escaparate y al taller (<100 studs).
- **Sale por:** la autopista (rápido, buena ruta de huida) o la avenida hacia el centro.
- **Crítica:** es la que más alimenta el bucle de coches y dinero. Pero no aprovecha el mar, se puede
  ver como un aparcamiento grande y vacío, y de noche sin jugadores está muerta. El concesionario es un
  edificio único en toda la ciudad, así que esta manzana no sirve de patrón para repetir.

## 5. Alternativa B · Costera («el balcón»)
- **Qué atrae:** el atardecer sobre el mar. Un parque lineal con palmeras en el borde del acantilado,
  un hotel con azotea para fiestas y restaurantes con terraza mirando al mar.
- **Distribución:** el lado SO (369 de frente) se reserva para el parque y la fachada del hotel. Detrás,
  terrazas escalonadas que bajan con el terreno. Dársena de llegada y aparcacoches en la SE, con garaje
  bajo el hotel. Escalera o ascensor del parque a la costanera y la playa (**supuesto**: desnivel de
  40-50).
- **Por qué baja del coche:** las vistas, las fotos, la fiesta en la azotea (RP), bajar a la playa y al
  muelle y quedar con otros jugadores.
- **A pie:** del parque a la playa y el muelle (~760 studs, unos 48 s): es largo, así que conviene un
  atajo o un carrito.
- **Sale por:** la calle del acantilado (lenta, con vistas) o la autopista.
- **Crítica:** la que mejor da identidad de Los Ángeles y cercanía al mar. Pero al volante aporta poco
  (no hay nada que hacer con el coche) y solo un lado de la manzana mira al mar. La calle del acantilado
  tiene que quedarse tranquila: no puede ser de 144. Depende de que la bajada a la playa funcione.

## 6. Alternativa C · Urbana mixta («el barrio vivo»)
- **Qué atrae:** una manzana con vida a cualquier hora. Bajos comerciales todo alrededor (café, tienda
  24 h, barbería, ropa) y apartamentos encima que se compran o alquilan y generan ingresos (concepto v3).
- **Distribución:** edificios en el perímetro (fondo de 50-70) con un patio y una plaza en el centro. Un
  **pasaje peatonal en diagonal** desde T1 hasta la esquina del acantilado corta la manzana y lleva
  hacia el mar. Garaje pequeño desde la calle nueva NE. Parada de taxi en T1.
- **Por qué baja del coche:** su casa (guardar el coche, cambiarse, cobrar), su negocio, recoger
  pasajeros, el robo pequeño a la tienda 24 h y quedar en la plaza.
- **A pie:** del garaje a la casa, de casa a la plaza y del pasaje al balcón del acantilado (<200 studs).
- **Sale por:** la avenida (hacia el centro y la ciudad) o la autopista.
- **Crítica:** es la que prueba más sistemas a la vez (propiedad, comercio, robo pequeño, taxi, ir a
  pie) y es el patrón que se repetirá por toda la ciudad. Pero es la que más fachadas necesita (de la
  tienda o del builder), la que más piezas usa en el móvil y la que menos emoción da al volante.

## 7. Comparación rápida (valoración de Claude, sin medir)
| | A Comercial | B Costera | C Mixta |
|---|---|---|---|
| Diversión al volante | Alta | Baja | Media |
| Identidad LA y mar | Baja | Alta | Media |
| RP y razones para volver | Media | Media | Alta |
| Patrón repetible por la ciudad | No | Solo en el borde costero | Sí |
| Modelos necesarios | Pocos y grandes | Medios | Muchos |
| Riesgo técnico | Garaje en el desnivel | Bajada a la playa | Piezas en el móvil |

## 8. Recomendación
**Decisión de Caleb (11-12-2026): C**, con el borde costero de B como recomienda Claude.

**C, con el borde SO de B** (parque y balcón al mar en el lado del acantilado, sin hotel por ahora).
C es la manzana tipo que se repetirá en la ciudad, así que conviene probarla primero. El borde de B es
barato (palmeras, bancos y una escalera) y le da la identidad costera.
**A no va en el piloto**: el concesionario es un edificio único. Mejor ponerlo junto a otra salida de
autopista cuando toque.

## 9. Pendiente de Codex (Map Inspector, sin tocar `src`)
1. Plano a escala de C+B con los cuatro bordes y la avenida de 144.
2. Perfil real del acantilado entre la calle SO y la costanera (¿escalera o ascensor?).
3. Pendiente real NO→SE para el garaje.
4. Recorridos puerta a puerta: autopista → garaje → casa → plaza → balcón, en coche y a pie, con tiempos.
5. Comprobar desde el balcón la visibilidad del agua con los rayos de `docs/rutas`.
