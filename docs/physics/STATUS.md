# Conducción y R15 en ciudad
> En codex/water-lab, la pista queda archivada. Ver [Water Lab](WATER.md).
Rama codex/mar-playa. Main publica automáticamente y exige permiso de Caleb para este PR. Mantener experiencia privada por licencias del catálogo.

## Ciudad tras publicar
Los coches urbanos usan Open-Tire sin selector. R2 y L2 a la vez permiten girar con el stick izquierdo mientras patina la trasera. El autocentrado se pausa al retroceder. El laboratorio conserva la comparación de motores.

Ragdoll automático al sufrir caídas fuertes o atropellos, con recuperación. La inercia de marcha y la caja de prueba siguen en la pista. Ver NEXT para validación móvil.

- Ambos motores anticipan el borde de la acera. Bordillo de ensayo a la izquierda de la salida, 60 studs adelante, antes de la arena.
- **Voltear coche** aparece abajo al salir del coche propio si queda volcado o atascado. Para comprobar el atasco, mantener acelerador o reversa al menos 1,5 s sin avanzar y bajar enseguida. El servidor exige bloqueo físico o falta de apoyo. Acercarse a menos de 30 studs y dejar el coche vacío. Si no hay sitio, apartarse e intentarlo de nuevo.

## Levantarse y coche de morro
- La caja del chasis tiene el morro plano y de punta se sostenía sola. En `Raycer`, si el coche roza el suelo con `|LookVector.Y| > 0.7`, se deja de frenar el giro, se empuja hacia las ruedas (hasta 2,5 rad/s) y se frena el deslizamiento. Solo mientras alguien conduce; vacío queda **Voltear coche**.
- Al acabar el ragdoll, `R15Body` pone la raíz de pie (anclada) donde quedó el cuerpo, mirando a la cabeza (boca abajo) o a los pies (boca arriba), y marca el modelo con la etiqueta `LaCityGetUp` y los atributos `R15GetUp`/`R15GetUpAt`. Cada cliente (`GetUpController`) dibuja las poses de `Shared/Physics/GetUp` sobre las Motor6D durante 1,9 s; después se suelta la raíz y pasa a `GettingUp`. Si el cuerpo no queda tumbado o no hay suelo firme, se levanta como antes. Los reinicios del laboratorio usan `recover(true)` (sin animación).
- Las sesiones de "Analizar modelos" no simulan física (caída libre 0): ahí solo se comprueba la lógica.

## Laboratorio en iPhone
1. Con Calepi19 o un desarrollador autorizado, entrar a un servidor nuevo de LaCity. A pie, pulsar **Physics Lab** arriba a la izquierda. Admite un probador simultáneo. Si aparece «Cargando», esperar al catálogo y usar **Reiniciar**.
2. La barra ☰ abre y cierra el panel. Empieza en Open-Tire con R15 actual. A pie, **Motor** alterna Raycer y Open-Tire (neumáticos OpenChassis sobre Raycer). **Otro** cambia de coche, **Potencia** alterna 80/100 % de aceleración. Esperar un segundo entre pulsaciones.
3. Pulsar **Manejar** junto al coche. Recta central con muñeco R15 a 90 studs, arena y césped a la izquierda, baches y rampa a la derecha. El panel se pliega al sentarse. Bajar para cambiar ajustes.
4. **R15 · actual** cambia a **R15 · nuevo**. Probar giros, carrera y pendiente. **Caída** alterna alturas de aparición de 15/32 studs y **Impacto** lanza una caja. Comparar con el modo actual. **Reiniciar** repone coche, posición y blancos. **Ciudad** vuelve al origen y elimina la sesión.
