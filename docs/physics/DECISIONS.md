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
