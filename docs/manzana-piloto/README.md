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

## 9. C con parque y balcón de B · 12 de diciembre de 2026

**Reservar el garaje al SE y el balcón frente al parque.** La entrada por la secundaria
aprovecha la cota baja y evita cruzar el pasaje de T1. La calle NE queda para servicio.
La bajada pública a la costanera necesita resolver casi 55 studs de altura.

![Plano a escala con recorridos y barra de 100 studs](plano.svg)

### 9.1 Replanteo y sección de la avenida

Base de [Map Inspector](https://github.com/playboicaleb/lacity/blob/78aec4acd93dc7cf29ae3df67e43b285e22152bc/tools/inspector/piloto/mini.txt)
y malla Westside de 551a3f8. Coordenadas locales en studs con origen en el eje T1.
Para pasar a mundo, X = −1987 + 0,720u + 0,694v y Z = −2105 − 0,694u + 0,720v.
El SVG usa una unidad por stud en ambos ejes. Se rectifican las curvas leves y se
recortan los tramos exteriores. Las huellas, puertas y conexiones de color son propuestas.

| Borde | Referencia de trazado | Límite interior |
|---|---|---|
| NO | Avenida v = 0, de 88 a 144 | v = 72 |
| SO | Calle u ≈ −291, calzada 57 y acera 8 | u = −254 |
| SE | Secundaria v ≈ 413, calzada 57 y acera 8 | v = 376 |
| NE | Local propuesta u = 147, a ~438 del eje SO, 30 + dos aceras de 8 | u = 124 |

Quedan **378 × 304 = 114 912 studs²** en esta reserva rectangular. Los 341 de §2
partían del fondo estimado de 369. Aquí la distancia entre ejes es 413 y se restan
72 y 37. En la cara opuesta de T1 reservar también de v = −44 a −72, sin dar por
libres las palmeras. Dársena de 9 dentro de la sección, sin acceso al garaje por T1.

### 9.2 Corte del acantilado · v = 96

Alturas Y por interpolación bilineal con `2 × Grid.at(X/2, Z/2)` de
`tools/terrain_grid.py`. Celda de 24 studs en mundo. Las muestras intermedias describen
la interpolación del suelo, con independencia de los tableros de carretera.

| u | −290 | −305 | −315 | −323 | −330 | −335 | −350 | −383 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| Y | 82,4 | 81,7 | 73,0 | 59,3 | 42,3 | 27,6 | 28,0 | 27,8 |

Entre ejes caen 54,6 en 93 horizontales. Solo entre −305 y −335 se pierden 54,1.
**Preferir ascensor** junto al balcón, desplazado del eje visual. Una escalera de
contrahuella 1 y huella 2 exigiría unos 110 de desarrollo más descansillos y varios
retornos. Reservar el cruce a nivel por v = 96 y un tablero a Y = 82,5 hasta
u = −323, unos 23 sobre el suelo. Antes de construir, revisar los apoyos y el
desembarco inferior. El eje exportado de la costanera se interrumpe cerca de v = 99.
No se presupone acera continua ni salida directa a la playa.

### 9.3 Corte del garaje · u = 0

| v hacia el SE | 72 | 96 | 136 | 176 | 216 | 256 | 296 | 336 | 376 | 413 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Y | 92,3 | 89,7 | 87,9 | 86,1 | 84,1 | 83,2 | 82,2 | 78,9 | 75,7 | 75,7 |

Pendiente media NO→SE **−5,46 %** (−16,6 / 304). Desde la secundaria hasta
el portón el suelo es casi horizontal en los extremos. Del portón a la plaza de
aparcamiento sube 3,2 en 40 (**8 %**). Reservar una rampa con transiciones y
nivelar la plaza a Y ≈ 79. El desnivel total no garantiza gálibo para un sótano
en los 66 de fondo del garaje. Comprobar los bajos del coche y el giro en el portón.

### 9.4 De puerta a puerta

Longitudes en planta por polilínea. Tiempos ideales a 60 studs/s en coche y 16 a pie,
sin frenadas, maniobras, espera del cruce ni interiores. El primer tramo parte del
extremo de autopista que muestra el minimapa. Los 44 iniciales punteados son una
conexión por comprobar, no una salida transitable confirmada.

| Tramo | Puntos (u, v) | Studs | Segundos |
|---|---|---:|---:|
| Coche hasta el portón | (−251,459) → (−246,415) → (0,413) → (0,376) | 327,3 | 5,5 |
| Portón → aparcamiento | (0,376) → (0,336) | 40 | 0,7 |
| A pie hasta casa | (0,336) → (−54,305) → (−54,260) → (−44,260) | 117,3 | 7,3 |
| Casa → plaza | (−44,260) → (−54,260) → (−165,165) | 156,1 | 9,8 |
| Plaza → balcón | (−165,165) → (−250,96) → (−323,96) | 182,5 | 11,4 |

Unos **6,1 s al volante y 28,5 s a pie**. Quedan apenas 2,7 studs de margen
hasta el límite de 120 entre coche y casa. Mantener la puerta a nivel de calle.
Desde la acera de T1 (0,72) el pasaje diagonal suma 189,4 hasta la plaza y
371,9 hasta el balcón. El objetivo de 200 se cumple desde la plaza.

### 9.5 Vista al agua

Adaptación del [ensayo de rutas](https://github.com/playboicaleb/lacity/blob/78aec4acd93dc7cf29ae3df67e43b285e22152bc/docs/rutas/README.md)
al tablero futuro. Ojo en (X,Y,Z) ≈ (−2152,94, 87,5, −1811,72), cinco sobre
el balcón. Para cada ángulo a y alcance d, muestrear cada stud el segmento
(−cos(a)·d, −87,5, sen(a)·d) desde el ojo. Contar solo líneas libres hasta
Y = 0 con suelo sumergido al final.

| Alcance | Direcciones libres de seis | Ángulos en radianes |
|---|---:|---|
| 500 | 0 | Ninguno |
| 900 | 5 | 0,4 a 1,6 en pasos de 0,3 |
| 1400 | 5 | Los mismos |
| 2100 | 6 | Se añade 1,9 |

**Orientar la vista a 1 rad** y dejar ese frente sin palmeras ni paneles opacos.
A 900 el fondo allí está en Y ≈ −46. El cálculo solo comprueba relieve. Para
verificar el primer impacto real, ejecutar en Server tras MapBuilt en Studio
con el tablero y la baranda presentes. Registrar si aparece Water antes que
edificios, vegetación o calzada y revisar el encuadre en móvil.

```luau
local eye = Vector3.new(-2152.936, 87.5, -1811.718)
local params = RaycastParams.new()
params.IgnoreWater = false
for i = 0, 5 do
    local a = 0.4 + i * 0.3
    for _, d in {500, 900, 1400, 2100} do
        local ray = Vector3.new(-math.cos(a) * d, -eye.Y, math.sin(a) * d)
        local hit = workspace:Raycast(eye, ray + ray.Unit, params)
        print(a, d, hit and hit.Material, hit and hit.Instance:GetFullName())
    end
end
```
