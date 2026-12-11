# Trabajar con Claude y Codex (guía general, reutilizable en cualquier proyecto)

Este archivo no tiene nada específico del juego: se puede copiar tal cual a otro repo.

## Principio
Un solo cerebro compartido: `AGENTS.md` (índice + reglas) y `docs/` (detalle modular).
`CLAUDE.md` solo contiene `@AGENTS.md`. Ningún agente guarda contexto importante solo en su chat.

## Reparto del trabajo
| Quién | Para qué |
| --- | --- |
| Claude | Entender lo que pide el dueño, diseño, decisiones, planes, tareas ambiguas, revisión final, documentación |
| Codex | Implementar un encargo bien definido, corregir errores con pasos claros, tareas mecánicas largas, escribir y correr pruebas, segunda opinión en cambios grandes |
| El que tenga cuota | Si uno se queda sin cuota, el otro sigue desde `docs/estado.md` |

Encargo a Codex (plantilla para pegar en Codex o en `/codex:rescue`):
> Lee AGENTS.md y docs/estado.md. Tarea: <qué>. Archivos: <cuáles>. Hecho cuando: <criterio
> comprobable>. No fusiones ni publiques. Al acabar, actualiza docs/estado.md y abre un PR.

## Cambiar de agente a mitad de una tarea
1. El que para: commit + push de la rama, y rellena "En curso" en `docs/estado.md`
   (rama, hecho, siguiente paso exacto, cómo comprobarlo). Commit de eso también.
2. El que entra: lee `AGENTS.md` y "En curso", hace checkout de la rama y sigue desde el paso.
3. Con el plugin de Codex en Claude Code, `/codex:transfer` pasa la sesión entera a Codex.

## Modelo según la tarea
- Barato/rápido (Claude Haiku o Sonnet; en Codex un modelo mini o esfuerzo bajo): renombrar,
  formatear, cambios de una línea, leer logs, buscar en el repo, actualizar docs.
- Medio (Sonnet; Codex con esfuerzo medio): implementar una función o arreglar un error localizado.
- Caro (Opus; Codex con esfuerzo alto): diseño de un sistema nuevo, errores que nadie entiende,
  refactors grandes. Sube de nivel solo tras un intento fallido con el medio.

## Evitar gasto inútil y bucles
- Leer solo lo que indica la tabla de `AGENTS.md`; buscar con grep y leer rangos.
- Recortar salidas: `| tail -n 50`, `jq` con filtros, `--quiet`. Nunca volcar archivos de datos.
- Una sola revisión por cambio: si Codex revisó, Claude no repite la misma revisión (y al revés).
  La revisión automática de Codex en cada respuesta (review gate) queda APAGADA: duplica el gasto.
  Pedir `/codex:review` o `/codex:adversarial-review` solo en cambios grandes o delicados.
- Máximo 2 vueltas agente↔agente sobre el mismo problema. Si no se resuelve, parar y preguntar al dueño.
- Si una prueba falla, repetir solo la que falló.
- Ningún agente fusiona ni publica sin el permiso explícito del dueño.

## Medir uso y ahorro
No hay forma exacta de medir "tokens ahorrados" entre dos suscripciones. Método práctico:
1. Una vez por semana, apuntar en `docs/uso.md` el % usado de cada plan (páginas de uso de
   Claude y de ChatGPT/Codex) y las tareas cerradas (PR fusionados) esa semana.
2. Comparar "PR fusionados por semana" y "veces que se agotó la cuota" antes y después.
3. Si se instalan RTK o Context Mode, sus contadores locales (`rtk gain`, estadísticas de Context
   Mode) dan el ahorro de salida de comandos; anotarlo también.

## Herramientas externas (evaluar en la máquina del dueño, no instaladas todavía)
- Plugin oficial `openai/codex-plugin-cc` para Claude Code: `/codex:review`, `/codex:rescue`
  (delegar, admite `--model` y `--effort`), `/codex:transfer`. Usa la suscripción de ChatGPT
  (cuenta en los límites de Codex). Necesita Node 18.18+ y `codex login`.
- RTK (`rtk-ai/rtk`): comprime la salida de comandos (tests, diffs, logs). Licencia Apache-2.0 +
  BUSL-1.1. Revisar qué intercepta antes de instalar.
- Context Mode (`mksglu/context-mode`): plugin local (Claude Code y Codex) que guarda la salida de
  herramientas en un índice SQLite y solo pasa lo pedido. Necesita Node 24.15+. Solapa con RTK
  (ambos recortan salidas): probar uno, medir una semana, y luego decidir si añadir el otro.
