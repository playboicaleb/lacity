# Auditoría · c4e1cdd
- MapService aplica MAP_SCALE=2 a datos ya transformados y documenta ≈2,9 studs/m. Cars, HUD y velocímetro coinciden. Conservamos esta convención local. Falta contraste topográfico. Gravedad nativa sin tocar, masa de ensamblaje en unidades Roblox, sin asumir kg.
- Vehiculos.json → Cars.MODELS combina perfil y tune. CarSkins carga el menú. WorkshopBody y WheelView separan apariencia de contacto. El chasis actual usa densidad 0,6, fricción y rebote cero. VehicleController integra en Heartbeat, VehicleImpact gestiona impactos y VehicleService entrega propiedad al ocupante. Esto no valida la trayectoria del cliente. No usar métricas locales para recompensas.
- Extraer solo actuadores y parada. Mantener asientos, cámara, daños y propiedad comunes. Cada motor futuro debe excluir el controlador arcade y evitar aplicar dos veces fuerzas nativas. Los coeficientes de superficie son hipótesis, sin efecto sobre manejo urbano.
- Pista de cinco piezas, modelo Atomic a Y=2200 (radio objetivo 1280), bajo demanda. La separación vertical evita depender de los límites horizontales del mapa. Verificar visibilidad y streaming reales. Un probador limita carga y colisiones. El servidor elige posición, coche y ajuste.

## Prototipos del PR 141
- Adelantar R15 y habilitar la pista por petición del propietario. SkyDev se valida en el servidor. Sin cambios en el catálogo o el ragdoll desactivado.
- ArcadeCar sigue siendo la etiqueta que esperan cámara, streaming, taller y radio. PhysicsEngine decide si se instalan Move/Upright o cuatro contactos con impulsos en PreSimulation del conductor. El coche aparcado descansa sobre su chasis. Solo el suelo anclado soporta suspensión. Roblox resuelve contactos dinámicos.
- open-tire sustituye la fuerza tangencial de Raycer por TireContact. Longitudes convertidas con Core, masa nativa coherente. No sumar dos modelos de fricción. El servidor estima severidad por masa y velocidad de cierre para gatillar caídas, sin segundo empujón.
- R15 mantiene PlayerModule, SprintService y Animator. Se filtra la dirección después de la entrada táctil. La recuperación restaura articulaciones y colisión. En AJU se reutilizan sockets existentes. Sin active ragdoll ni IK aún.

## #142 · calle
Por petición posterior de Caleb se retira Arcade, incluida la comparación de tienda desactivada. Mantener el atributo histórico para compatibilidad. La selección urbana se guarda solo en el servidor actual. El cliente instala cuatro VectorForce en los puntos de contacto y los destruye al bajar. Sin apoyo, fuerza cero. El chasis aparcado recupera fricción. La cámara sigue una referencia del chasis durante el vuelo para evitar saltos al perder la lectura del suelo.

## #143 · sensibilidad R15
En pista el aterrizaje exige al menos 16 studs de caída efectiva, 75 studs/s descendentes y suelo a 1,5 studs o menos de los pies. Para golpes se usa la componente horizontal de cierre y se excluye el contacto superior con la caja. Valores iniciales para prueba.
Las restricciones se preparan desactivadas al entrar y se eliminan al salir. Mientras conduce el probador autorizado se asigna a su cliente la simulación del muñeco de prueba. El servidor mantiene la decisión de caída, barre hasta un paso por delante y espera a que el muñeco se estabilice antes de recuperarlo. Sin impulsos extra ni recompensas.

### Aceras y recuperación
El bordillo de 0,8 studs superaba los 0,663 libres bajo el chasis bajo. El apoyo objetivo pasa a 1,12 studs (1,35 en altos). Hasta 65 studs/s, con movimiento o acelerador, cada rueda apoyada consulta por delante el arco del neumático. El muelle existente absorbe el desnivel. No hay fuerza adicional de escalada. Desniveles mayores que 0,95 quedan sin asistencia.
El cliente avisa de aceleración sostenida sin avance. El servidor decide si ofrecer la recuperación y vuelve a validar al pulsar. Busca apoyo en cinco puntos y espacio libre en destino. No acepta posiciones ni identificadores de coches del cliente.

## #144 · ciudad
- StreetEngine independiente del remoto de pista. El servidor selecciona el coche del solicitante y revalida propietario, distancia y ocupación. No recibe ID de coche ni motor.
- El montaje de carrocería, asientos y ruedas descuenta una sola vez la altura libre del chasis. Recorrido visual limitado a ±0,24 studs. Cuatro apoyos sin masa solo colisionan aparcados. Mantener la altura física para aceras.
- CityRagdoll comparte R15Body y la detección de caída con la pista. Muestreo central hasta 30 Hz. Preparar articulaciones urbanas bajo demanda y liberarlas al entrar a pista o cambiar de personaje. El servidor comprueba contacto, proximidad y velocidad. Sin orden de derribo desde cliente.
- La fuerza de suspensión permanece aplicada hasta el siguiente paso físico. Suspension.gains limita la rigidez por dt² y la amortiguación por dt sin alterar el soporte de gravedad. Se conserva la respuesta nominal a 60 Hz y se suaviza al alargarse el paso.
