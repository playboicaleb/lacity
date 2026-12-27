# Edificios (zona residencial de la playa)

Hechos por Claude en Blender sin pantalla: `tools/edificios/generar.py` (`pip install bpy==5.3.1`).
Caleb (2026-12-27) pidió edificios 3D con el realismo de sus fotos (torres de Miami / GTA 6 frente
al mar), todos un poco distintos, para la franja entre el bulevar y la avenida de playa (600 studs,
ver mapa-calles.md, "Reforma de calles").

## NORMA de escala (Caleb, 2026-12-27)
Todo se calibra para el avatar R15 estándar de 5,5 studs (AGENTS.md, regla 11).

| Medida | Studs | Real aprox. |
| --- | --- | --- |
| Escala general | 3,5 studs = 1 m | |
| Planta (suelo a suelo) | 12 | 3,4 m |
| Planta baja (vestíbulo, locales) | 16 | 4,6 m |
| Losa / forjado | 1,2 | |
| Baranda de balcón | 3,6 | 1,05 m |
| Puerta de portal | 8,5 alto × 5 ancho (doble = 10) | |
| Peldaño | 1 alto × 1,6 huella (12 por planta, 2 tramos) | |
| Escalera | 5 de ancho por tramo | |
| Altura de un edificio | 16 + 12 × pisos (+ coronación) | |

Rangos actuales: torres 16-38 pisos (210-470 studs), bloques medios 7-13 pisos (100-170 studs).

## NORMA de interiores (Caleb, 2026-12-27)
- **1 de cada 4 edificios es entrable** (25 %). Referencia: en GTA 6 un jugador contó 1.563 edificios
  con interior de 5.588, un 28 % (TheGamer, TweakTown, nov. 2026).
- Fórmula: por grupos de 4 edificios vecinos de una fila, exactamente uno es entrable, el de MEJOR
  UBICACIÓN (hoy: el más alto, el de mejores vistas; en `plan()`). Así nunca hay 3 entrables juntos
  ni 7 cerrados seguidos. Primero se hacen interiores en la playa, las vistas y cerca de la acción.
- **NORMA de stock (Caleb, 2026-12-27)**: se venden PISOS, no edificios enteros (cada entrable tiene
  varios, más jugadores pueden tener uno y los grandes son estatus). Stock GLOBAL, igual en todos los
  servidores (MemoryStore/DataStore), que se repone en días fijos (p. ej. cada fin de semana). Cada
  interior nuevo es una actualización: el stock crece semana a semana. Sistema de compra y stock:
  pendiente, en el servidor (regla 7).
- Un edificio entrable NO tiene todas las habitaciones: vestíbulo con mostrador, escalera y ascensor
  que suben a TODAS las plantas (rellano y forjado en cada una), un piso con un par de habitaciones
  (salón + dormitorio) en 2 plantas (la del medio y la última) y azotea. En el resto de plantas las
  puertas de los pisos están cerradas.
- **Los edificios serán COMPRABLES en el juego** (Caleb, 2026-12-27): por eso cada entrable deja
  espacio reservado para un par de interiores (pisos) que se compran. Cada hueco es un piso de 2
  habitaciones (~16 × 19 studs cada una, a los dos lados del núcleo) en una planta, con puertas al rellano, marcado
  en el generador como `comprable` (en Roblox: atributo `Comprable = true` + `Edificio`, `Planta`).
  El amueblado de prueba se puede quitar sin tocar la estructura. La compra y su lógica van en el
  servidor (regla 7), cuando se haga el sistema de propiedades.
- Los no entrables: puerta cerrada y ventanas con "habitación" falsa detrás del cristal.

## Variedad
5 arquetipos sacados de las fotos de Caleb: `torre_onda` (balcones curvos que ondulan), `torre_bandas`
(blanca de balcones corridos con retranqueos), `torre_cristal` (muro cortina azul con ala de balcones),
`hotel_deco` (estuco art déco escalonado con aguja), `bloque_voladizos` (balcones alternos con vidrio).
Cada edificio = arquetipo + semilla: cambian pisos, planta, balcones, bahías, paleta (5), coronación,
piscina/setos y máquinas en la azotea.

## Memoria (Caleb, 2026-12-27)
El juego recuerda dónde irá lo que aún no está listo. `generar.py --plan` reparte los edificios por
la franja de la playa (2 filas: v≈600 frente al bulevar y v≈850 junto a la avenida de playa, entre
las transversales y sin el club) y escribe `src/server/MapData/Westside/Memoria.luau`: 61 edificios
(16 entrables, 26 %) y ~880 marcas de palmeras y arbustos (acera del bulevar, entradas y matas en
las dunas). `MemoriaService` (tras `MapBuilt`) crea en `workspace.Memoria` una pieza invisible por
cosa (sin colisión ni rayos), etiqueta `Memoria` y atributos `Tipo` (edificio/palmera/arbusto), `Id`,
`Arquetipo`, `Semilla`, `Pisos`, `Entrable`, `Comprables`, `Origen` (CFrame del pivote del modelo).
Para verlas en Studio: atributo `MemoriaVisible = true` en Workspace. Para rellenar una cosa:
`MemoriaService.marcas("palmera")` y poner el modelo en cada marca. Cualquier cosa nueva pendiente
(farolas, bancos, coches aparcados...) se añade como otro `t` en el plan.

## Suelo, garajes y calle de servicio (Caleb, 2026-12-27)
- Terreno LLANO bajo cada huella (torre + garaje, `pad` en la Memoria): `MapService.flattenPads` tras
  `smoothGround` (borde suave de 48) y otra vez tras `RoadMesh.flatten` solo dentro (margen 12): los
  taludes de las calles no lo inclinan. Medido: desnivel medio 0,1 studs, máximo 0,7. Zócalo si > 0,2.
- Calle de servicio de 48 studs entre las dos filas, SIN plazas (Caleb: "como una calle").
- Garaje de 4 plantas (10 studs) + azotea junto a cada torre, 68 × 96 studs, hecho con piezas en
  `MemoriaService.buildGarage` (se entra con el coche): 2 rampas en zigzag del 15 %, quitamiedos,
  lamas de fachada, luces y cartel "P". La boca va en la planta que queda a la altura de la calle
  (garaje en ladera): accesos de 0 a 7°, salvo 3 de la fila de atrás (11-16°, bajando).
- Tamaño A (Caleb: "los siento muy pequeños"): base x1,5 (`HUELLA`) y plantas x1,2 (`ALTURA`) → 27
  torres. Piscina solo en el entrable de cada grupo de 4 (`piscina`).

## Estado
- 2026-12-27: prueba 1 (renders en Cycles) mandada a Caleb: `/mnt/project-files/edificios/prueba-1/`.
- 2026-12-27: `--glb` exporta con las ventanas como textura repetible (una bahía × una planta) y
  TODAS las piezas con textura (Roblox ignora el color base de glTF sin textura: sale gris). Workflow
  "Edificios" (`subir.txt`) los sube al grupo y los comprueba. Los 5 primeros (F27-00..04) están en
  `Config/Memoria.luau` y MemoriaService los pone en su marca. OJO: el importador de glTF de Roblox
  deja el modelo girado 180°; se corrige al colocarlo (verificado con la piscina hacia el mar).
  Se apoyan en el punto más alto de la huella (atributo `Desnivel`); falta zócalo hasta el más bajo.
- Antes (histórico): pendiente exportar a .glb para Roblox. Las ventanas son un shader por UV que glTF no exporta:
  hay que hornearlas a textura (color/rugosidad/metal) o pasarlas a geometría. Cada malla ≤ 20k
  triángulos (partir por tramos de plantas). Subir por Open Cloud (como `tools/import`) y probar en un
  servidor real antes de pedir permiso para publicar. Colisiones: forjados, escalera y muros como
  piezas simples aparte (la malla visual sin colisión).
