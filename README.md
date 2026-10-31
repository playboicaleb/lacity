# LaCity (nombre provisional)

Juego de Roblox de mundo abierto en una ciudad ficticia inspirada en el Los Ángeles real.
Los nombres de la ciudad, distritos, marcas y moneda son provisionales: los elige el fundador del proyecto.
Todo el mapa, los nombres y las marcas son originales. No se usa material de otros juegos.

## Empezar

1. Instala [Rokit](https://github.com/rojo-rbx/rokit) y ejecuta `rokit install` en esta carpeta.
2. Instala el plugin de Rojo en Roblox Studio (`rojo plugin install`).
3. Ejecuta `rojo serve`, abre un lugar vacío en Studio y pulsa **Connect** en el plugin.
4. Pulsa Play. Arriba a la derecha verás tu dinero y el botón "Trabajar de taxi".

Para guardar datos en Studio: Game Settings > Security > Enable Studio Access to API Services.

## Estructura

| Carpeta | Va a | Qué contiene |
| --- | --- | --- |
| `src/shared/Config` | ReplicatedStorage | Números del juego: precios, pagos, destinos |
| `src/shared/Net` | ReplicatedStorage | Lista de RemoteEvents |
| `src/server/Services` | ServerScriptService | Lógica con autoridad: datos, dinero, trabajos |
| `src/client/Controllers` | StarterPlayerScripts | Interfaz y control local |

## Reglas del proyecto

- El dinero solo cambia en `EconomyService`, en el servidor.
- Todo RemoteEvent se valida en el servidor (distancia, tiempo, tipos).
- Los precios se cambian en `Config`, nunca dentro del gameplay.
- Nada de assets, nombres o capturas de GTA u otros juegos. Referencias: fotos y mapas del LA real.
- Antes de cada pull request: `stylua src` y `selene src`.
