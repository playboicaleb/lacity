# Estado del juego

Actualizado: 2026-12-12 (documentación #43 y #44). Quien termine una tarea importante, actualiza este archivo.
Mantenlo corto: lo terminado se resume en una línea; el detalle va al doc del sistema.

## En curso (para cambiar de agente a mitad de tarea)
Rellena esto al parar si la tarea no está acabada. Bórralo al terminarla.
- Tarea: diagnóstico visual #43. Mapa en pausa. No publicar ni fusionar.
- Rama / PR: codex/map-inspector, borrador #44. Independiente del PR #42 de vegetación.
- Hecho: piloto C3/C4 y visor 3D reutilizable con auditoría de tableros. Ver docs/sistemas/mapa-calles.md.
- Caleb eligió la [sección de avenida principal](sistemas/mapa-calles.md#avenida-principal-del-laboratorio) en Studio. Laboratorio en pausa.
- [Laboratorio recuperado](laboratorio/README.md) con Vista original, POV y Ágil. Comparar con avenida-t1-pov antes de integrar.
- [Planos para móvil](manzana/README.md). Caleb eligió C con paseo B según #46. Revisar acceso a pie desde P con Claude. Solo propuesta.
- Cómo comprobarlo: seguir la sección 3D de docs/sistemas/mapa-calles.md.

## Qué hay publicado en Roblox (main)
- Mapa "westside" generado desde OpenStreetMap + relieve real, solo avenidas y calles principales
  (PR 24), calles como superficie continua (PR 17/20), playa ancha (PR 23).
- Parcelas vacías con bordillo en lugar de edificios (`BUILDINGS = false`, PR 23).
- Mobiliario de Fallstreet en aceras (PR 21), materiales PBR por superficie (PR 22).
- Cielo con ciclo de 24 h, dispersión física, 6 climas, 4 calidades y panel ☀ de pruebas solo
  para el dueño (PR 32/33). Luz cálida tipo atardecer de LA (PR 30/31).
- Terreno con texturas CC0 propias guardadas desde Studio (PR 38). Vegetación 3D por chunks con
  viento (PR 34); hierba apagada por ahora (`GRASS = false`, PR 39).
- 3 coches de la tienda con menú "Generar coche" (PR 28), HUD con minimapa (PR 25-27).
- Economía en servidor, guardado seguro (DataService) y trabajo de taxi (código base).

## Apagado a propósito (no lo enciendas sin que Caleb lo pida)
- Ragdoll (`RagdollService`/`RagdollController` fuera de los init).
- Edificios normales (`BUILDINGS = false`) y especiales (`BUILD_SPECIALS = false`) en `MapService`.
- Hierba (`GRASS = false` en `Config/Vegetation`).

## Pendiente (en orden aproximado de Caleb)
1. Jugabilidad: Caleb no quiere más cambios de mapa hasta tenerla (robos, policía NPC, propiedades).
   Concepto: RP + policías/ladrones con policía NPC + coches valiosos con suerte e identidad única
   (nº de serie, historial) + propiedades/negocios con ingreso con tope. Sin casino de apuestas.
2. "Calle viva": postes, cables, semáforos, señales (Road Signs Pack 3), coches aparcados.
3. Asfalto gastado: faltan decals de grietas/suciedad (Caleb tiene que descargar un pack).
4. Edificios en las parcelas (de la tienda; más adelante un builder contratado).
5. Lluvia: falta una partícula de gotas de la tienda (Caleb tiene que descargarla).
6. Plan de mejora de calles (en pausa por decisión de Caleb).
7. Caleb: añadir colaboradores en Roblox y GitHub.

## Errores conocidos
- Salen plantas encima del asfalto de algunas avenidas (el rayo del Sampler probablemente
  atraviesa la calzada y da con el césped de debajo). Caleb: "por ahora déjalo así".
- Calles: Caleb aún ve errores visuales (la medición automática casi no encuentra saltos;
  pedirle capturas concretas antes de tocar nada). ~2.9 % de puntos de cruce sin asfalto medido.
- Ruedas de los coches de la tienda no giran (van soldadas al coche arcade).
- Toda MaterialVariant nueva para el TERRENO sale blanca si no pasa por Studio (ver terreno-vegetacion).
