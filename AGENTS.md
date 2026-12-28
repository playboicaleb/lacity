# AGENTS.md: índice para cualquier agente (Codex, Claude u otro)

Fuente única de contexto. `CLAUDE.md` solo importa este archivo. No dupliques información:
cada dato vive en UN archivo de `docs/` y aquí solo hay punteros y reglas.

## Proyecto en 5 líneas
- Juego de Roblox de mundo abierto (crimen urbano + RP, multijugador) en una ciudad ficticia
  inspirada en el Los Ángeles real (Santa Mónica + Venice + Marina del Rey). Nombre provisional.
- Código Luau con Rojo 7.4.4 (`default.project.json`), lint con StyLua + Selene (`rokit.toml`).
- Cada fusión a `main` se PUBLICA SOLA en Roblox (`.github/workflows/publish.yml`).
- El dueño (Caleb) prueba en el iPhone y en una Mac con Roblox Studio. Responde en español, corto.
- Estado actual y tareas: `docs/estado.md`. Léelo siempre primero.

## Reglas que no se rompen
1. **Nunca fusionar a `main` ni publicar en Roblox** sin autorización explícita de Caleb para ese
   PR concreto. Trabaja en una rama (`codex/<tema>` o `claude/<tema>`) y abre un PR. Excepción autorizada por Caleb: colaboradores humanos con permiso de escritura pueden fusionar PR de Radio Studio para publicar cambios de radio; los agentes nunca fusionan por su cuenta.
2. No tocar secretos ni imprimirlos. La clave de Roblox solo la usan los workflows (`docs/herramientas.md`).
3. Los vehículos se diseñan en el taller propio. Ver docs/sistemas/coches.md. Para otros sistemas
   se prioriza la tienda cuando proceda. Ver `docs/decisiones.md`.
4. GTA / Rockstar solo como referencia visual: ningún asset, nombre, marca, mapa ni HUD copiado.
   Los modelos de la tienda con marcas reales se renombran y se les quitan logos.
5. Todos los nombres (ciudad, barrios, coches, moneda) son provisionales: los elige Caleb.
6. Probar en un servidor real con el workflow "Analizar modelos" antes de pedir permiso para publicar.
7. Dinero y lógica con autoridad solo en el servidor; todo RemoteEvent se valida (`docs/arquitectura.md`).
8. Antes de cada PR: `stylua src` y `selene src` (el CI también hace `rojo build`).
9. Al terminar una tarea importante: actualiza `docs/estado.md` y el doc del sistema que tocaste.
   Si algo se descarta, apúntalo en `docs/descartado.md` con el motivo.
10. Si Caleb tiene que descargar algo de la tienda (modelo, decal, pack), díselo siempre.
11. **Avatar único: R15 estándar** (altura, anchura, profundidad y cabeza 100 %, sin Rthro). Lo
    impone `AvatarService` al entrar. Todo lo que tenga que ver con el cuerpo (cabinas de coches,
    puertas, techos, asientos, cámaras de primera persona) se calibra para ese avatar.
12. Las decisiones de Caleb que afecten a varios sistemas se apuntan aquí como norma, y su detalle
    en `docs/decisiones.md`. Si no está escrito, pregúntale antes de suponer.
13. Coches de mods de Assetto Corsa u otros sin licencia: solo pruebas privadas. Nunca en el repo
    (es público) ni cuando el juego se abra al público. Ver coches.md, "Taller AC".
14. **Vehículos**: el id del vehículo es único y no cambia; LC01–LC08 son solo perfiles de chasis.
    Geometría, materiales, chasis, físicas, sonido y mod kit son módulos versionados en
    `Vehiculos.json`. Se gestionan con el administrador (coches.md) y su workflow; no a mano.
15. **Edificios** (Caleb, 2026-12-27; escala cambiada el 2026-12-28): misma escala que los coches,
    4,8 studs = 1 m, planta 15 studs, planta baja 22 (torres) o 18 (barrio), puerta 10,5 × 6. **1 de
    cada 4 edificios es entrable** (por grupos de 4 vecinos), con escalera y ascensor a todas las
    plantas y solo un par de habitaciones. Los edificios serán COMPRABLES: cada entrable reserva
    espacio para un par de pisos que se compran. Se venden PISOS (no edificios) por STOCK global que
    se repone en días fijos; interiores según la ubicación (playa, vistas), nunca al azar. Todos
    distintos. En la zona de playa: torres solo en la primera fila (en su jardín), barrio bajo de 2-6
    plantas detrás, y **1 de cada 4 con parking a la vista, nunca el entrable**. **La calle se
    respeta siempre**: ninguna parcela ni edificio pisa calzada ni acera (lo comprueban el generador
    y la prueba en servidor). Ver `docs/sistemas/edificios.md`.

## Qué leer según la tarea (no leas el resto)
| Tarea | Archivos |
| --- | --- |
| Empezar o retomar cualquier cosa | `docs/estado.md` |
| Cambiar de agente a mitad de una tarea | `docs/estado.md` (sección "En curso") + `docs/agentes.md` |
| Estructura del código, arranque, servicios | `docs/arquitectura.md` |
| Workflows, clave de Roblox, probar, publicar | `docs/herramientas.md` |
| Por qué algo es así / qué ya se probó y falló | `docs/decisiones.md`, `docs/descartado.md` |
| Mapa, calles, parcelas, generador OSM | `docs/sistemas/mapa-calles.md` |
| Cielo, luz, clima, materiales PBR de calle | `docs/sistemas/cielo-luz.md` |
| Terreno, texturas, vegetación, viento | `docs/sistemas/terreno-vegetacion.md` |
| Coches, menú de coches, buscar modelos | `docs/sistemas/coches.md` |
| Edificios, escala de plantas, interiores | `docs/sistemas/edificios.md` |
| HUD, minimapa, economía, trabajos | `docs/sistemas/hud-economia.md` |
| Música/Spotify (gamepass, crédito, radio gratis) | `docs/sistemas/musica-spotify.md` |
| Reparto Claude/Codex, modelos, gasto | `docs/agentes.md`, `docs/uso.md` |

## Ahorro de contexto
- Lee solo los archivos de la tabla. `src/server/MapData/**` son datos generados enormes: no los abras.
- Busca con `grep -n`/`rg` y lee rangos de líneas; no vuelques archivos enteros ni logs largos
  (`| tail -50`, `jq` con filtros).
- No repitas una revisión que ya hizo el otro agente (mira el PR y `docs/estado.md`).

«Sigue #N» activa el relevo AB1 de `docs/agentes.md`. Un solo responsable. No dupliques investigaciones ya verificadas.
