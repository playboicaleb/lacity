# LaCity · referencia recuperada de cámara y movimiento

**Para retomar desde otro chat** abre [Vista.luau.txt](Vista.luau.txt). Es la fuente exacta de StarterPlayer → StarterPlayerScripts → Vista en la copia local LaCity-Shift.rbxlx del 11 de diciembre. Extracción verificada el 12 de diciembre de 2026. La copia de reserva se llama LaCity-Agil-original.rbxlx en outputs del chat de configuración de Studio. El lugar completo permanece local.

Caleb eligió **Ágil**, Shift mantenido y Ctrl alternable. La cámara de arranque guardada es Paseo con Seguimiento. Los cambios temporales durante Play no quedan registrados. Escala B (1/0,28 studs por metro), modo 6 costa, sedán, interfaz compacta y variante vial de 21 por carril. La escala del prototipo sigue separada de la calibración de vehículos definitivos.

## Diferencia con avenida-t1-pov

En [e748962](https://github.com/playboicaleb/lacity/commit/e748962), Movement usa 25 de sprint y Driving usa distancia 24, elevación 8 y FOV 70 a 76 según velocidad. Son provisionales. Para reproducir el laboratorio hay que trasladar también el objetivo, la órbita y los estados de energía. Mantener la validación de movimiento en servidor. Vista es una referencia local con PlaceId 0, dependencias de Escala, geometría y controles propios. Copiarla íntegra al juego desactivaría controles en pruebas locales.

## Coche

| V alterna | Altura sobre suelo | Retroceso | FOV PC y consola | FOV móvil |
|---|---:|---:|---:|---:|
| Paseo | 10,5 | 28 | 55° | 60° |
| Cerca | 8 | 23 | 50° | 55° |
| Panorama | 15 | 36 | 60° | 65° |
| Conductor | 4,35 | −0,9 | 65° | 70° |

- En las tres externas, mirar 2 studs delante del origen del coche a altura 4,8. En móvil táctil sin teclado sumar 2 tanto a la altura como al retroceso. Conductor mira a 35 hacia delante y altura 2,35.
- DrivingView usa distancia al foco. En Paseo son √(30² + 5,7²) = **30,537** y Rise = **5,7**. En móvil son **32,913** y **7,7**. Calibrar respecto al suelo y eje del coche, ya que el asiento cambia de altura y posición. El FOV en Seguimiento es constante, ExtraFov = 0.
- Seguimiento usa cámara Custom con zoom 12–48 tras fijar la entrada. Al moverse espera 0,85 s desde la última intervención y vuelve con factor 1 − exp(−7 dt), conservando distancia. M alterna Seguimiento, Roblox libre y Fija. Ctrl permite órbita bloqueada externa, radio 17–46, y al soltar vuelve con factor 1 − exp(−8 dt). V o R1 cambia la perspectiva. E o B del mando cambia entre coche y peatón. H oculta controles y R reinicia el coche.
- La maqueta simulaba 105 studs/s hacia delante y 32 en reversa, aceleración 46, inercia 23, inversión 106 y frenada 145 studs/s². Ver drive para curva de giro y límites. No sustituir la física de los vehículos de producción por el simulador.

## A pie

- Ágil parte de 12 studs/s y llega a 28. P recorre Anterior 7,6/24, Ágil 12/28 y Rápido 14/30. Se mantiene Shift, L3 y el botón táctil alternan. Al perder foco o abrir menú se corta el sprint.
- Aceleración 44 y deceleración 75 studs/s², mínimo de arranque 5 y límite de 7 al invertir dirección con producto escalar menor que −0,4. Con Ctrl hay límites de 8 hacia atrás y 13 lateral. Las pistas proceden de Animate del personaje, con mezcla por velocidad en stepMotion.
- Energía completa al inicio. Consume 1/18 por segundo solo en suelo, con sprint pedido, movimiento y velocidad efectiva mayor que 14. Agotado y pulsando sprint apunta a 14. Tras 0,65 s de pausa recupera una barra por 8 s quieto, 11 a paso normal, 15 por encima de 12 o 9 en coche. Se habilita de nuevo al 35 %.
- Cámara Custom sobre Humanoid. Zoom 13 al salir y 4–30 tras 0,25 s. Desplazamiento (0,65, 0,45, 0), suavizado exponencial 6. FOV quieto, caminando a 12 y corriendo a 28 de 65°, 66,5° y 71,5°. En móvil sumar 5°. Suavizado 5.
- Ctrl centra el ratón y gira el cuerpo, pivote 1,8 arriba y 1,55 a la derecha, radio 5–28. Sensibilidad horizontal 0,0038 y vertical 0,0035. Spherecast de radio 0,4. Esc y pérdida de foco liberan. No asignar Shift a dos funciones.

## Verificación al portar

Comparar la misma llegada, giro manual, salida, carrera completa, agotamiento, recuperación y reentrada. Verificar que no queden bloqueados ratón, AutoRotate, zoom ni velocidad al morir o cambiar de asiento. Mac, mando e iPhone siguen pendientes de validación en el juego. Esta recuperación solo verifica archivos.

SHA-256 de Vista en UTF-8 extraído del XML

`22cbba554876c9c964ec9a8fed7dbc75b9fc6317d182668ea746546781df2b28`

SHA-256 del lugar original

`fc0ed512d9b13a59d67f47077c536b78e62aff68c22e31044e6bdde08c4ede5f`
