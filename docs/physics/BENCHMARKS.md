# Evidencia inicial
- Luau CLI 0.659, `luau docs/physics/check.luau` pasó. Conversión de 29 studs, ida y vuelta de cinco velocidades, fuerza, impulso, resolución de 13 perfiles congelados y superficie desconocida.
- StyLua 0.20.0 y Rojo 7.4.4 pasaron localmente. Selene 0.27.1 local no pudo descargar API-Dump. [CI 49969060335](https://github.com/playboicaleb/lacity/actions/runs/49969060335) pasó formato, Selene y construcción.

## PR #141 · pista activada
- Luau CLI pasó también choque inelástico, separación y nueve combinaciones de torque y paso de tiempo de TireContact (30, 60, 120 Hz). Magnitud acotada por agarre, resistencia al deslizamiento y residuo inferior a 0,001. Son pruebas matemáticas.
- [Servidor Roblox, versión guardada 214](https://github.com/playboicaleb/lacity/actions/runs/50037158451). Se crearon LC04, V001, V002 y V003 en los tres modos. Solo arcade-v1 instaló Move/Upright. Raycer y open-tire detectaron 4 contactos por coche en plano en un paso de 1/60 s. R15 desactivó 14 articulaciones y recuperó estado y recuento de instancias.
- El manejador de servidor con dos dobles de Player y remoto simulado pasó acceso, acción inválida, exclusión, ráfaga, cambios de motor, activación R15, órdenes de caída/caja, reinicio y vuelta sin pista. No prueba red real ni la reacción temporal al impacto.
- Sin cliente ni iPhone. Pendientes FPS, streaming, control, tiempos de aceleración, estabilidad y comparativa multijugador. La interfaz muestra velocidad local y pico a 5 Hz.
- [Ensayo con piloto](https://github.com/playboicaleb/lacity/actions/runs/50037526990) repitió los resultados sobre la misma versión guardada. RunService:IsRunning() devolvió false. Se omitió el tramo dinámico de aceleración y frenada.

## #142 · [servidor Roblox v217 guardada](https://github.com/playboicaleb/lacity/actions/runs/50043385814)
V001, V002, V003 y LC04 con Raycer y Open-Tire. Ocho casos con cuatro fuerzas de apoyo en plano y cero contactos y fuerzas tras elevar el coche 20 studs. Se desmontaron los actuadores. Cambio repetido sobre el mismo chasis, rechazo de otro propietario, fricción de estacionamiento y ausencia de Move/Upright verificados. Pasaron CI, construcción y check.luau. Sin simulación continua. Pendiente fluidez en iPhone, vuelo y aterrizaje reales.

## #143 · [análisis de servidor](https://github.com/playboicaleb/lacity/actions/runs/50044152679)
Cinco casos matemáticos de aterrizaje pasaron en Luau. En Roblox, con R15 real y posiciones y velocidades de prueba, el contacto superior, la velocidad vertical y el roce leve no activaron la caída. El golpe lateral fuerte activó 14 articulaciones sin crear instancias en el contacto. Se verificó recuperación y limpieza. Sin simulación continua ni cliente. Falta medir la fluidez del atropello y ejecutar saltos reales en iPhone.

### [Aceras y recuperación en Roblox](https://github.com/playboicaleb/lacity/actions/runs/50046467303)
V001, V002, V003 y LC04 con Raycer y Open-Tire, avance y reversa. En 16 posiciones de prueba el chasis libró la altura nominal del bordillo y aumentó la carga de la rueda próxima al borde antes de cruzarlo. Con jugador simulado, se rechazaron aparcamiento, falso atasco, pared sin intento y dueño incorrecto. Se reconocieron atasco contra pared y vuelco, con destino libre y posterior desactivación. Sin simulación continua. Falta conducir sobre aceras y probar la interfaz en iPhone.
