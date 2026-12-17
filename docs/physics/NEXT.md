# Próximo PR · validar el circuito de entrada y salida
En rama desde la versión revisada, añadir prueba de servidor de PhysicsLab con dos jugadores y catálogo controlado. Usar el flujo Analizar modelos para comprobaciones de servidor compatibles, sin publicar. Validar aparte la interfaz y conducción en cliente.

Criterios de aceptación
- Apagado implica cero pista, remoto e interfaz. Encendido, denegar jugador sin SkyDev, acción falsa y ráfaga. Segundo dev no ocupa pista activa.
- Verificar con streaming entrada, espera de catálogo, cambio de coche y potencia, salida, muerte y desconexión. Cero piezas o coches de prueba residuales. Coche urbano intacto y retorno sin caída.
- Verificar en cliente que solo el conductor posee el chasis, se conserva el control táctil y hay un único Move/Upright. Registrar límites de la prueba en BENCHMARKS.
- Mantener false en el PR. Después, auditar el subconjunto de Raycer fijado en candidates.sh y sus dependencias antes de ejecutar. PR separado para comparar con arcade-v1 en la misma carrocería.
