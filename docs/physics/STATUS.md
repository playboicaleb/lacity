# PR #141 · prototipo de conducción y R15
Rama codex/physics-core-lab. Laboratorio habilitado para SkyDev en el mismo place. Sin fusión ni publicación. Main publica automáticamente y exige permiso de Caleb. Solo pruebas privadas por licencias del catálogo.

## Desde el iPhone tras publicar
1. Con Calepi19 o un desarrollador autorizado, entrar a un servidor nuevo de LaCity. A pie, pulsar **Physics Lab** arriba a la izquierda. Admite un probador simultáneo. Si aparece «Cargando», esperar al catálogo y usar **Reiniciar**.
2. La barra ☰ abre y cierra el panel. Empieza en arcade-v1 con R15 actual. A pie, **Motor** alterna raycer → open-tire (neumáticos OpenChassis sobre Raycer) → arcade-v1. **Otro** cambia de coche, **Potencia** alterna 80/100 % de aceleración. Esperar un segundo entre pulsaciones.
3. Pulsar **Manejar** junto al coche. Recta central con muñeco R15 a 90 studs, arena y césped a la izquierda, baches y rampa a la derecha. El panel se pliega al sentarse. Bajar para cambiar ajustes.
4. **R15 · actual** cambia a **R15 · nuevo**. Probar giros, carrera y pendiente. **Caída** alterna alturas de aparición de 15/32 studs y **Impacto** lanza una caja. Comparar con el modo actual. **Reiniciar** repone coche, posición y blancos. **Ciudad** vuelve al origen y elimina la sesión.

## Relevo
- Solo pista. La ciudad conserva arcade-v1 y locomoción habitual. Reversión del laboratorio con ENABLED=false en Services/PhysicsLab. Ver DECISIONS y SOURCES para contratos y licencias.
- Validación de servidor en BENCHMARKS. Falta cliente real. Sin active ragdoll, IK de pies, chasis completo OpenChassis ni A-Chassis. Continuar con NEXT y §§5, 7, 9, 14, 15 y 17. Coordinar en el PR antes de editar.
