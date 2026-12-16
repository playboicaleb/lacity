# LaCity Radio Studio con servidor

Un taller HTTPS reúne Estaciones, Biblioteca, Song Cleaner y Publicación. Los colaboradores
autorizan una vez su cuenta de GitHub y operan dentro del taller. El permiso de escritura,
mantenimiento o administración del repositorio habilita el acceso. Al confirmar una publicación,
GitHub aplica los requisitos de revisión de la rama con la identidad del colaborador.

## Datos y audio

- SQLite en un volumen privado guarda el borrador, las relaciones entre estaciones y canciones,
  la papelera, las operaciones de Roblox y el historial. La instalación conserva una copia
  `catalog-before-migration.json` antes de importar el catálogo de main. La migración conserva
  identificadores, cortes, orden, artistas, visibilidad y ganancia. Un audio histórico disponible
  solo por Asset ID requiere adjuntar el original autorizado para escucharlo o procesarlo aquí.
- Cada archivo se identifica por SHA-256. El volumen monta archivos de audio privados y mantiene
  originales y versiones limpias guardadas, incluso después de archivar una estación o canción.
  Se aceptan pistas mono o estéreo en MP3, WAV, OGG, FLAC, M4A o AAC, con menos de 20 MB y siete
  minutos. La biblioteca permite hasta 2 GB por omisión. FFmpeg mide LUFS y pico real. Aplicar la
  ganancia recomendada cambia los metadatos de reproducción en Roblox.
- Cada estación puede mantener la mezcla histórica de LaCity o reproducir su lista en orden.
  Su logo se registra con un ID de imagen de Roblox. La papelera permite restaurar borradores y
  relaciones sin recrear assets. El control global de Young Caleb conserva las desactivaciones
  individuales. Los borradores que existían únicamente en el navegador anterior se pueden
  volver a crear en el servidor.
- Song Cleaner usa Sanitune 0.5.3, Demucs `htdemucs`, WhisperX 3.8.6 `small` en CPU con int8
  y Silero VAD. Separa voces e instrumental. Para Spanglish hace dos pasadas y combina candidatos
  alineados por tiempo. El diccionario inicial reúne español, inglés y variantes de Panamá, Puerto
  Rico, República Dominicana y Colombia. Las excepciones tienen prioridad y la revisión manual
  sigue disponible cuando la letra, mezcla o pronunciación dificulta el reconocimiento.
- El modo predeterminado quita la voz dentro de los intervalos seleccionados, conserva la
  instrumental de Demucs y usa fades de 12 ms a los lados del fragmento. El pitido es opcional.
  Fuera de esos límites se toma la mezcla original. La salida MP3 es aparte. La reproducción
  permite comparar el original y la versión limpia, o escuchar ambos lados de un intervalo.
- Un proceso independiente toma trabajos de la cola aunque Safari se cierre. Los checkpoints
  de separación sobreviven al reinicio. Hay un trabajo en ejecución a la vez, hasta diez
  trabajos pendientes o activos, hasta ocho separaciones recientes y siete días para volver
  a renderizar desde un checkpoint disponible. Los audios guardados e historiales sobreviven
  a la limpieza de temporales.

## Publicación y recuperación

El taller crea un PR determinista con la proyección a `catalog.json` y `RadioDial.luau`.
Solo la confirmación de un colaborador permite fusionar ese PR. El workflow del juego comprueba
la versión devuelta por Open Cloud y, si el puente está configurado, solicita a Roblox que
compruebe la carga de cada audio en esa versión. Los jugadores pueden seguir en servidores
de una versión anterior. Un ID, la moderación y el permiso de uso son estados distintos.
La autorización opcional de audio se concede solo a la experiencia de LaCity.

Los archivos nuevos se entregan al workflow de Assets mediante un puente autenticado. Se
registra la operación de Roblox antes de comprobar su resultado. Una caída posterior retoma
esa operación. Si la red se interrumpe durante la creación y Roblox no devuelve operación, el
archivo queda en estado incierto. Verifica el registro de la ejecución o el inventario de
Roblox e introduce el Asset ID existente antes de reintentar. Así se evita crear duplicados
cuando la API no confirma la respuesta. El análisis y la limpieza se ejecutan en el servidor
de audio. Actions se usa únicamente para las integraciones que requieren la clave de Roblox
y para el despliegue existente del juego.

Si alguien publica por el flujo anterior, el nuevo taller compara la huella del catálogo
contra main antes de publicar. Con un borrador limpio, **Importar el catálogo de main** incorpora
los cambios y conserva los archivos. Si ambos flujos cambiaron simultáneamente la programación,
el taller detiene la operación y conserva el borrador. Respaldar el volumen antes de reconciliar
los cambios reduce el riesgo de perder ediciones locales.

## Despliegue

El taller previo usa GitHub Pages. Puede entregar la interfaz, pero carece de un proceso
persistente para SQLite, Demucs o WhisperX. Esta implementación requiere un anfitrión
Linux AMD64 persistente con Docker Compose, DNS y HTTPS. Como punto de partida para pruebas,
usa 2 vCPU, 8 GB RAM y 25 GB de disco con un solo trabajo. Mide el consumo con canciones
cercanas a siete minutos antes de admitir producción. Las pruebas locales se ejecutan en
Linux AMD64, no en la VM de producción.

Oracle ofrece dos Ampere A1 y 12 GB equivalentes de uso continuo gratis al momento de la revisión.
Esa máquina es ARM64. El artefacto oficial `drumsergio/sanitune:0.5.3` solo publica Linux AMD64
y la combinación fijada para WhisperX 3.8.6 requiere TorchCodec 0.7.0, que carece de rueda
para Linux ARM64 con Python 3.12. PyTorch, TorchAudio y CTranslate2 sí ofrecen ruedas para
esa arquitectura. Las formas AMD64 gratuitas
pequeñas de Oracle ofrecen alrededor de 1 GB, por debajo de este perfil de procesamiento.
La composición incluida requiere AMD64. No provisiona recursos, no activa APIs de paga
ni valida tarifas de un proveedor para el proyecto. Una VM fuera de una cuota gratuita,
el dominio, el almacenamiento y el egreso pueden tener costo según su proveedor.

Para activar el taller:

1. Prepara una VM AMD64 con Docker Compose y un dominio que apunte a la VM. Abre 80/443 para
   el proxy HTTPS y mantén privado el volumen de datos y el acceso SSH.
2. Crea una aplicación OAuth de GitHub. El origen es `https://TU_DOMINIO` y el callback
   `https://TU_DOMINIO/oauth/callback`. La autorización usa `public_repo` para permitir al
   colaborador confirmar el PR con su identidad. El token queda en SQLite, con una sesión
   de ocho horas y una cookie opaca HttpOnly/Secure. Protege y respalda el volumen como datos
   sensibles. La sesión puede cerrarse en el taller.
3. Crea un token de servicio de GitHub limitado al repositorio público LaCity, con acceso a
   lectura de metadatos y colaboradores, Contents y Pull requests de escritura para preparar
   revisiones, y Actions de escritura para despachar consultas/reintentos. Mantén ese token,
   el secreto OAuth y el token de puente de al menos 32 bytes fuera del repositorio. Pasa las
   variables `RADIO_DOMAIN`, `RADIO_GITHUB_CLIENT`, `RADIO_GITHUB_SECRET`,
   `RADIO_GITHUB_TOKEN` y `RADIO_BRIDGE_TOKEN` mediante un archivo privado.
4. En GitHub Actions, configura la variable `RADIO_BRIDGE_URL` con el origen HTTPS y el secreto
   `RADIO_BRIDGE_TOKEN` con el mismo valor del servidor. Conserva `ROBLOX_API_KEY` solo en Actions.
   Requiere permisos de Assets y publicación de versiones. Para comprobar disponibilidad en
   Roblox, habilita la API de ejecución Luau de la experiencia. Para conceder permisos de uso a
   los audios nuevos, añade el alcance `asset-permissions:write` y activa la variable
   `RADIO_GRANT_PERMISSION=1`.
5. Desde la raíz de la revisión aprobada, ejecuta
   `docker compose --env-file /ruta/privada/radio.env -f tools/radio/studio/compose.yml up -d --build`.
   La primera inferencia descarga los modelos públicos y datos de alineación. Verifica los
   permisos con la cuenta de un colaborador y usa un audio autorizado en un entorno de prueba
   antes de entregar el enlace de producción.

Respalda el volumen de biblioteca con una instantánea consistente de SQLite y los archivos
de `/data/audio`. Para una copia completa y consistente, detén temporalmente web y worker,
copia el volumen de biblioteca y vuelve a arrancar. El volumen de modelos puede descargarse
otra vez. Guarda el respaldo cifrado y prueba su restauración antes de migraciones operativas.

## Dependencias y pruebas

La última release estable upstream comprobada fue [v0.5.3](https://github.com/GeiserX/Sanitune/releases/tag/v0.5.3),
publicada desde `238ac22e0916e364767514f6d366f2bceea2e9a3`. Su repositorio está archivado. El
servidor de inferencia usa GPL-3.0-only para el adaptador y distribuye la licencia upstream.
El Dockerfile descarga su código fuente con SHA-256, fija las dependencias de CPU por versión
y hash y descarga la instantánea exacta del modelo Whisper. Se usa una imagen reducida, sin
Gradio, Seed-VC ni APIs de voz de terceros. La voz, los archivos y la transcripción se
procesan localmente en el worker. Los checkpoints de Demucs y de alineación vienen de los
registros que definen las dependencias fijadas. Revisa parches de seguridad antes de actualizar
la imagen y repite una prueba integral de audio después de cambiar dependencias o modelos.

- `python3 tools/radio/gestionar.py check` valida que el catálogo produce el Luau publicado.
- `python3 -m unittest discover -s tools/radio -p 'test_*.py'` ejecuta los flujos anteriores.
- Con dependencias web, `python3 -m unittest discover -s tools/radio/studio -p 'test_*.py'`
  prueba migración, revisiones de borrador, biblioteca, subida por rango, permisos,
  recuperación de trabajos y comunicación idempotente con una API GitHub de prueba.
- `python3 tools/radio/studio/check_mobile.py` usa Playwright con un servidor HTTP real y
  datos aislados. `CHROME_BIN` selecciona un Chromium local. `RADIO_BROWSER=webkit` selecciona WebKit.
