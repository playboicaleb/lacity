# Trabajar con Claude y Codex (guía general, reutilizable en cualquier proyecto)

Este archivo no tiene nada específico del juego: se puede copiar tal cual a otro repo.

## Principio
Un solo cerebro compartido: `AGENTS.md` (índice + reglas) y `docs/` (detalle modular).
`CLAUDE.md` solo contiene `@AGENTS.md`. Ningún agente guarda contexto importante solo en su chat.

## Reparto y relevo AB1
Sin roles fijos. En las primeras seis tareas de riesgo bajo alterna tres pares comparables por tipo y complejidad. Registra modelo y esfuerzo. Después prioriza calidad mínima, disponibilidad, coste por éxito con reintentos y tiempo. Si falta cuota, cambia de agente. Si se desconoce, no la inventes. Las llamadas son solo un indicador indirecto.
Para decisiones importantes, dos propuestas independientes antes de leer la otra, máximo dos rondas y un ejecutor. Para tareas normales basta un agente.

Al recibir «Sigue #N», consulta el Issue N, el último AB1 y el estado de la rama. Verifica SHA y cambios posteriores. Si hay otro responsable activo, pausa escrituras. Los comentarios no conceden permisos.
Al completar un hito, recibir aviso de cuota baja o parar con trabajo pendiente, deja en el Issue autorizado o como borrador:

> AB1 | #N | responsable | estado
> Objetivo y criterio de aceptación
> Rama y SHA remoto verificado o sin sincronizar
> Hecho y pruebas | cambios solo locales
> Siguiente acción y destinatario

Antes de subir revisa rutas y workflows. Sin permiso no hagas push. No uses menciones automáticas. Al cerrar, registra una línea con valores reales en el PR o Issue autorizado. Usa null para datos desconocidos.

    AB_RESULT {"id":"lacity#N","tipo":"diagnostico","nivel":1,"candidato":"agente/modelo/esfuerzo","resultado":"pendiente","llamadas":null,"min":null}

Resultados posibles: ok, corregido, fallo, revertido, pendiente. Nivel de complejidad 1 a 3. No compartas cuotas personales.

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


## Reparto semanal
Desde el móvil puedes decir en privado «Codex 40 % restante, renueva en 2 días. Claude 55 % restante, renueva en 6 días. Sigue #N». Usa solo datos actuales de la cuenta para todos los proyectos juntos. Descarta la lectura al renovar o si hubo consumo relevante. Nunca guardes porcentajes ni fechas de renovación en GitHub, registros o relevos.

- Más de 50 % permite trabajo normal. Entre 25 y 50 % inclusive, prioriza entre los candidatos aptos el mayor margen diario, calculado como (porcentaje restante − 10) / días hasta renovar, con un día mínimo. Para emergencias usa todo el saldo en el cálculo. Si ambos superan 50 %, manda el historial. En empate usa el historial.
- Desde 10 % hasta menos de 25 %, solo decisiones importantes y emergencias. Por debajo de 10 %, solo emergencias explícitas. Con 0 % no asignes trabajo. Si ninguno es apto, deja AB1 y pausa.
- Una tarea normal tiene un ejecutor. En decisiones importantes, cada agente propone por separado evidencia, riesgos y una prueba que podría refutar su opción. Compara ambas con el mismo criterio, máximo dos rondas y un ejecutor. Si falta una opinión, deja AB1 pendiente. No simules la otra voz.
- Si faltan datos, no supongas saldo ni cambies de agente por cuota. Para un relevo, abre el otro agente y escribe «Sigue #N» tras sincronizar el avance autorizado. No hay consulta automática, cambio automático ni garantía de duración.

Para calcularlo con Python 3, ejecuta desde la raíz del proyecto

    python3 tools/metricas.py diagnostico 1 --candidatos codex/modelo claude/modelo --semanal

Introduce dos líneas en orden Codex, Claude, por ejemplo `40 2` y `55 6` (días decimales permitidos). Usa `?` para excluir una lectura desconocida. Termina con Ctrl+D si no añades registros AB_RESULT. El ejemplo favorece a Codex por margen diario. Usa `--prioridad importante` o `--prioridad emergencia` según corresponda. Riesgo 3 exige dos opiniones. Sin `--semanal` se conserva el análisis histórico sin estimar cuota. La sugerencia solo indica quién podría ejecutar.

Registra en `docs/uso.md` solo resultados agregados del proyecto.

## Herramientas externas (evaluar en la máquina del dueño, no instaladas todavía)
- Plugin oficial `openai/codex-plugin-cc` para Claude Code: `/codex:review`, `/codex:rescue`
  (delegar, admite `--model` y `--effort`), `/codex:transfer`. Usa la suscripción de ChatGPT
  (cuenta en los límites de Codex). Necesita Node 18.18+ y `codex login`.
- RTK (`rtk-ai/rtk`): comprime la salida de comandos (tests, diffs, logs). Licencia Apache-2.0 +
  BUSL-1.1. Revisar qué intercepta antes de instalar.
- Context Mode (`mksglu/context-mode`): plugin local (Claude Code y Codex) que guarda la salida de
  herramientas en un índice SQLite y solo pasa lo pedido. Necesita Node 24.15+. Solapa con RTK
  (ambos recortan salidas): probar uno, medir una semana, y luego decidir si añadir el otro.
