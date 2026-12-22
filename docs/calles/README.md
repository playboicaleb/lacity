# T1 · Prueba de calles

[![Misma cámara sobre el cruce y sobre la avenida](comparativa.png)](https://www.rockstargames.com/VI/_next/static/media/Vice_City_09.0~ng.c8ack3fp.jpg)

En Studio, inicia **Play** con un jugador. A la derecha, pulsa **T1 · Probar calles** y después **T1 · Volver a actual**. Funciona desde la misma posición y conserva el terreno. El servidor prepara la variante al terminar la carga. El servidor exige `SkyDev` y restaura la original si cambia la población. El minimapa sigue mostrando la red base.

## Cámaras y referencias

El inspector representa geometría con colores medios. Las cajas grises sustituyen los modelos. No sirve para juzgar las texturas, la iluminación o el rendimiento en un teléfono. Las dos series usan las mismas coordenadas de `tools/eyes/shots.json`. La decoración puede variar entre ejecuciones.

| Vista | Actual | Prueba | Referencia externa y criterio |
|---|---|---|---|
| Avenida | [Ver](antes/t1-avenida.png) | [Ver](despues/t1-avenida.png) | [VI · avenida urbana](https://www.rockstargames.com/VI/_next/static/media/Vice_City_03.0nqz~lrqdmlze.jpg) · jerarquía de calzada y arbolado |
| Cruce | [Ver](antes/t1-cruce.png) | [Ver](despues/t1-cruce.png) | [VI · esquina comercial](https://www.rockstargames.com/VI/_next/static/media/Vice_City_09.0~ng.c8ack3fp.jpg) · continuidad peatonal y mobiliario |
| Paseo | [Ver](antes/t1-paseo.png) | [Ver](despues/t1-paseo.png) | [VI · frente de playa](https://www.rockstargames.com/VI/_next/static/media/Vice_City_05.0~r~o0jzpp4a-.jpg) · hitos visibles desde la arena. La cámara muestra el acceso urbano |
| Cuesta | [Ver](antes/t1-cuesta.png) | [Ver](despues/t1-cuesta.png) | [V · carretera en pendiente](https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/271590/ss_d6b4c13c1f59fe3c3973a4289c64047c3d350201.600x338.jpg) · marcas legibles al cambiar de pendiente |

## Segunda fase propuesta

Recuperar **seis tramos** en dos tandas, sin abrir toda la red residencial. Primero dos enlaces de categoría tertiary entre playa, avenida y salida del aparcamiento y uno detrás de los futuros comercios. Después tres residential cortas entre el parque y el interior, alrededor de la zona de robos y en el retorno al puerto. Elegir en el grafo los enlaces que completen circuitos, evitando fondos de saco y manzanas de más de 350 studs cuando haya una conexión útil disponible.

Probar cada tanda en el mismo iPhone, con la misma cámara, ruta y tráfico. Medir tiempo de fotograma p95, memoria y tirones de carga en tres vueltas. Si el p95 empeora más del 10 %, reducir primero mobiliario lejano y repetir antes de recuperar más tramos. Es un presupuesto propuesto, pendiente de medir.

## Resultado del inspector

[La ejecución en Roblox](https://github.com/playboicaleb/lacity/actions/runs/50977687595) incluyó los 12 cruces. El [resumen](despues/resumen.json) quedó sin alertas en los puntos muestreados. Entre 0 y 9 la mediana interceptaba el rayo del eje. Ahora se comprueba también el asfalto bajo ella y cada carril. En el 6 se unificaron el ancho y la pendiente inicial de dos salidas casi paralelas. En 9 y 10 se conservaron los paños de acera y la rasante entre las bocas recortadas. Los conteos anteriores y nuevos emplean distintas muestras.

| Cruce | Actual | Prueba |
|---|---|---|
| 0 | [Ver](antes/cruce-0.png) | [Ver](despues/cruce-0.png) |
| 6 | [Ver](antes/cruce-6.png) | [Ver](despues/cruce-6.png) |
| 9 | [Ver](antes/cruce-9.png) | [Ver](despues/cruce-9.png) |
| 10 | [Ver](antes/cruce-10.png) | [Ver](despues/cruce-10.png) |
| Planta | [Ver](antes/planta.png) | [Ver](despues/planta.png) |
