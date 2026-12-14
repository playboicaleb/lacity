# Coches

- Coche arcade propio (`VehicleService`) con la carrocería de un A-Chassis de la tienda soldada
  encima (`CarSkins.luau`): borra scripts/GUI/sonidos/asientos/uniones, quita logos y matrícula,
  orienta por `Wheels.FL/FR/RL/RR`. Las ruedas del A-Chassis son invisibles con llantas dentro:
  no borrar piezas transparentes con hijos. Las ruedas aún no giran.
- `adaptLibraryCar`: Move/Upright en el DriveSeat (atributos ArcadeCar, SeatDriven, CarModel).
  `VehicleController` destruye la GUI "A-Chassis Interface". A-Chassis AutoUpdate siempre en false.
- Coches (`Config/Cars.luau`, nombres provisionales): Gallardo kit 8616533377 → "Ventura Tormenta"
  (el primero), Aventador 14421783553 → "Ventura Furia", Chiron 84178602199680 → "Solari Monarca".
- Menú "Generar coche": `CarMenuController` (popup degradado morado-rosa, fuente Oswald).
- Buscar modelos: workflow cars.yml (`tools/cars/search.sh`, `inventory.sh`), resultados en
  `claude/coches-datos`. El pack 9432856072 tiene marcas reales: renombrar antes de usar.
- Física del A-Chassis solo se prueba en el juego (en Analizar modelos no corren sus scripts).

## Encuadre de conducción
[Vista de #44](https://github.com/playboicaleb/lacity/tree/7349ba06b695fef9dbc5ba81e2c4678af9d7bb04/docs/laboratorio) adaptada a DriveSeat. La cámara toma el centro
del coche y mide la calzada con un rayo. V o → alterna Paseo, Cerca, Panorama y
Conductor. M cambia entre Seguimiento y Libre (Fija descartada por Caleb, 2026-12-12). En pantalla táctil hay dos
botones. Ctrl alterna la órbita exterior. El seguimiento conserva el zoom y espera
0,85 s desde la última intervención. Se conserva la física de VehicleController.
Probar altura en los tres modelos, giros, reversa, puentes, salida y reaparición
en Mac e iPhone. Comprobar especialmente el encuadre interior de cada carrocería.

### Sincronización del seguimiento
DrivingView toma la pose del asiento y actualiza el foco antes de la cámara
nativa (prioridad Camera − 1). La órbita y el retorno usan esa misma muestra
en Camera + 1. Para probar, acelerar en recta, frenar y girar la cámara con
el coche en marcha. Comparar Seguimiento y Libre al soltar la órbita.
Comprobar que el coche mantiene la distancia en pantalla en una recta sin
obstáculos, incluso cuando cambia la tasa de fotogramas.

## Radio

Al cambiar de ArcadeCar, RadioDial sortea entre Raspa FM (Milán de Young Caleb, 94370401634465)
y Roblox Clasics FM. Puede repetirse. Al volver al mismo coche se enciende la última selección.
Cada ocupante elige localmente. GetServerTimeNow() módulo la duración de la lista sincroniza la emisión,
con corrección cada cuatro segundos si el desfase supera 350 ms.

Mantener ← o Q abre el selector. L1/R1 o coma/punto recorren las estaciones. Círculo (B) o F
apaga. Al soltar se oculta el menú. En móvil, tocar ← para abrir o cerrar y tocar el cuadro
para sintonizar. No hay indicador permanente de la emisora.

Roblox Clasics FM alterna [Candyland (Remix) de Tobu](https://create.roblox.com/store/asset/112791021679473)
del álbum Candyland (Remixes), distribuido por DistroKid, [Raining Tacos de Parry Gripp](https://create.roblox.com/store/asset/142376088) y [Crab Rave de Noisestorm](https://create.roblox.com/store/asset/5410086218) de Monstercat.
Usar dentro de Roblox. Al añadir pistas a RadioDial, medir su duración en el servidor de prueba.
