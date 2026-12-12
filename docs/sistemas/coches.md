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
DrivingView se activa con DriveSeat de un ArcadeCar. Encuadre provisional en tercera
persona a 24 studs del foco y 8 por encima. FOV de 70° a 76° al llegar a 120 studs/s.
El módulo de cámara de Roblox gestiona la órbita y las colisiones. Las cifras son de
prueba, el laboratorio de #44 solo documentó la sección vial.
Probar en cliente con los tres coches, girar y ajustar zoom, pasar bajo un puente,
bajar, reaparecer y verificar que se recuperan la vista y el FOV previos.
