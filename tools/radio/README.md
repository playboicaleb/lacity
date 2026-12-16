# LaCity Radio Studio
Herramienta web independiente del administrador de vehículos. URL prevista: https://playboicaleb.github.io/lacity/radio/ (después de habilitar Pages y fusionar este PR). El catálogo conserva los IDs y ajustes existentes; no hay IA en la ejecución.
 
## Activación
1. GitHub: Settings > Pages > Source: GitHub Actions. El workflow de Pages único también copia la carpeta radio; esto evita que dos despliegues se sobrescriban. No se modifica la interfaz de vehículos.
2. Para **IDs existentes**, no se requiere otro secreto. Inicia sesión en GitHub como propietario o colaborador con permiso write, maintain o admin, prepara pedido en el panel, abre el issue y envíalo. El workflow valida, crea rama y PR. Si la configuración impide PRs de Actions, el comentario contiene enlace para abrirlo manualmente.
3. Para **subir archivos**, crea el repositorio PRIVADO playboicaleb/lacity-radio-private (inicializado) e invita también a los colaboradores que deban subir música. No pongas audios en lacity (público).
4. Crea un token de acceso fino limitado al repositorio privado con Contents: read-only y guárdalo como secret RADIO_SOURCE_TOKEN en lacity > Settings > Secrets and variables > Actions. El token solo se usa para descargar el archivo.
5. Para el panel, crea otro token limitado al repositorio privado con Contents: read/write y expiración corta. Introdúcelo solo en tu propia página HTTPS después de revisar el código. No se almacena en localStorage ni se incluye en issues. Se borra del campo tras la subida. También debes tener ROBLOX_API_KEY con Assets read/write, ya documentada en docs/herramientas.md.
6. El archivo se conserva en el historial privado; si no deseas conservarlo, usa importación por ID y sube desde Creator Dashboard. Los colaboradores pueden usar la subida web de GitHub en el repo privado si su cuenta no permite tokens finos para repos ajenos: el panel genera una ruta única, suben con ese nombre, vuelven y envían el pedido. No compartas tokens. Solo sube música propia o autorizada.
 
## Uso
- Control Young Caleb: oculta/restaura todas sus canciones en una sola actualización mediante `artist_visibility`. `hiddenArtists` es independiente de `enabled` por canción: no modifica títulos, IDs, emisoras, ganancias ni recortes y conserva las desactivaciones individuales al restaurar. Las canciones nuevas del artista también quedan ocultas mientras dure el bloqueo. El catálogo JSON sigue conservando las pistas; solo el Luau publicado las omite. El repo es público: esto no oculta el historial ni cambia los permisos de Roblox. El botón crea un pedido; la fusión y publicación siguen el flujo habitual.
- Cada emisora tiene su propia tarjeta y botón Añadir canción; los borradores aparecen también ahí y se seleccionan automáticamente como destino. Si no tienes un borrador, selecciona + Crear nueva emisora dentro del editor y escribe su nombre. El botón Publicar emisora + canción genera un solo pedido con createStation=true. Se recuerda la selección al recargar.
- Escribe un nombre y pulsa Publicar emisora sin canciones para enviar un pedido solo de emisora (sin Audio ID). O pulsa Guardar emisora como borrador: aparece inmediatamente, guardada en ese navegador. El editor de canciones queda cerrado hasta elegir Añadir canción o una pista existente. Añade la primera canción y el pedido registra emisora y canción en el mismo PR. También puedes publicar la emisora vacía por separado. El botón de envío abre GitHub directamente; pulsa Submit new issue y fusiona el PR generado. Los borradores desaparecen al detectar el nombre en el catálogo publicado.
- Selecciona una pista para editar título, artista, ID, emisora, duración, inicio/final, ganancia y estado. Desactivar la oculta sin borrar el catálogo.
- El volumen base es global; el efectivo se calcula como clamp(base * gain, 0, 10). La escucha local prueba la ganancia relativa, no reproduce exactamente el mezclador de Roblox.
- El audio local permite preescucha y forma de onda si el navegador puede decodificarlo. La opción automática calcula una ganancia con FFmpeg (objetivo -14 LUFS, máximo -1 dBTP; no modifica el archivo). No puede analizar un ID privado sin archivo.
- Una subida nueva se registra con duración 0; RadioService mide TimeLength en Roblox y omite los audios no disponibles. Una operación creada no significa que la moderación haya terminado; el panel solo muestra si falta medir, no un estado en vivo.
- Cada pedido genera PR independiente. No hay merge automático. Caleb autorizó a colaboradores con escritura a fusionar PR de radio y publicar en Roblox, respetando protecciones de main y revisiones configuradas. No se amplían permisos de otros sistemas. Evita enviar varios cambios simultáneos sobre la misma canción. Revisa el diff y prueba en Roblox; fusionar activa la publicación existente. Los servidores ya abiertos pueden necesitar reinicio.
- Si una subida falla después de iniciar la operación, revisa el registro antes de reintentar: puede existir ya un asset. Puedes registrarlo por ID.
 
## Código
catalog.json es la fuente única; gestionar.py genera solo el bloque marcado de RadioDial.luau. No edites manualmente ese bloque. El motor conserva mezcla, reloj, disponibilidad y emisora por coche. El final opcional endAt se usa también para calcular la siguiente transición del cliente.
 
Pruebas sin clave:
    python3 tools/radio/gestionar.py check
    python3 -m unittest discover -s tools/radio -p 'test_*.py'
    node --check tools/radio/app.js
 
La prueba de subida real, permisos de reproducción, Pages y transición en dos clientes está pendiente de activación y aprobación.

## Taller con biblioteca compartida

La implementación nueva vive en [studio/](studio/README.md). El taller con servidor mantiene una
biblioteca común para colaboradores, organiza varias estaciones por canción y publica los cambios
desde una sola pantalla. GitHub Pages puede enlazarlo mediante `RADIO_BRIDGE_URL`. El catálogo
publicado y los identificadores de audio existentes se importan al abrir por primera vez.
