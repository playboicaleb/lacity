# Relevo · primera sesión
Base c4e1cdd, rama codex/physics-core-lab. Codex implementó el mínimo de §6 y la primera recta de §5.
Sin publicación. No fusionar sin Caleb (main publica automáticamente). Coordinar en el PR antes de editar.

- Shared/Physics contiene conversiones, fuerza e impulso por eje y 13 superficies de ensayo. HUD y velocímetro usan Core. Faltan calibración, presupuestos, eventos y contratos de red comunes.
- VehicleEngines solo registra arcade-v1. OpenChassis y Raycer preseleccionados, sin código externo activo.
- PhysicsLab.ENABLED (constante local en Services/PhysicsLab) queda en false. Para probar en build privada autorizada, cambiar a true y reconstruir. SkyDev del servidor habilita el botón Physics Lab (en Studio todos son desarrolladores según SkyService).
- A pie, entrar y usar Otro para recorrer Cars.MENU cargado. Potencia alterna aceleración 100/80 %. Reiniciar repone coche y posición. Usar Manejar, observar km/h y pico, bajar antes de pulsar Ciudad. Si falta catálogo, reintentar Reiniciar tras la carga. Una sesión simultánea. Cerrar al salir o reaparecer.
- CI y matemáticas correctos. Pendientes Roblox, dispositivos y segundo motor. Continuar con NEXT y §§5–7, 15, 17, 19. Mantener los mods AC sin licencia en pruebas privadas.
