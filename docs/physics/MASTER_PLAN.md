LACITY WORLD PHYSICS ENGINE

1. Objetivo general

Quiero renovar integralmente las físicas de LaCity, tomando como referencia GTA IV, GTA V, GTA VI y Red Dead Redemption 2.

Busco un equilibrio entre realismo, diversión, inmersión, coherencia física y rendimiento en dispositivos móviles.

No quiero reinventar tecnologías existentes. Investiga, descarga, compara, adapta e integra los mejores recursos gratuitos disponibles en Roblox Creator Store, DevForum, GitHub y comunidades de desarrolladores.

El objetivo es construir un ecosistema físico modular, donde vehículos, personajes, agua, objetos y entorno funcionen de manera coherente.

No te limites a presentar propuestas. Implementa soluciones funcionales en el repositorio.

2. PROTOCOLO OBLIGATORIO DE AHORRO DE TOKENS

Tengo una cantidad limitada de tokens. Maximiza el progreso real por token consumido sin sacrificar la calidad técnica.

* Guarda este prompt en docs/physics/MASTER_PLAN.md.
* Divide el proyecto en fases y tareas pequeñas, independientes y verificables.
* No intentes completar todas las fases en una sola sesión.
* Aprovecha RTK, Context Mode, Headroom y las herramientas de optimización existentes cuando estén disponibles y sean compatibles con el entorno. No instales herramientas redundantes.
* Utiliza búsquedas específicas, índices, fragmentos y análisis estructural en lugar de leer archivos completos innecesariamente.
* No introduzcas repositorios externos completos en tu contexto.
* Descarga dependencias y analiza sus estructuras mediante scripts convencionales.
* Filtra recursos por licencia, características, mantenimiento y compatibilidad antes de analizarlos profundamente.
* Reutiliza implementaciones existentes siempre que sean suficientemente buenas.
* Utiliza programas deterministas para pruebas, conversiones, comparaciones, validaciones y telemetría.
* No utilices IA para operaciones que pueda resolver un programa convencional.
* Comprime las salidas de comandos y conserva registros extensos en archivos.
* No repitas investigaciones realizadas anteriormente por Claude o Codex.
* Evita documentación redundante, explicaciones innecesariamente largas y refactorizaciones ajenas al objetivo.
* Invierte razonamiento profundo en decisiones importantes de arquitectura, matemáticas, seguridad y rendimiento.
* Si el contexto empieza a crecer demasiado, guarda el progreso y prepara la continuación desde una sesión limpia.

Crea los siguientes archivos:

* docs/physics/MASTER_PLAN.md: plan maestro.
* docs/physics/STATUS.md: estado actual resumido.
* docs/physics/NEXT.md: siguiente tarea concreta y sus criterios de aceptación.
* docs/physics/DECISIONS.md: decisiones técnicas importantes.
* docs/physics/SOURCES.md: recursos externos, versiones, licencias y evaluaciones.
* docs/physics/BENCHMARKS.md: resultados de pruebas y comparaciones.

Mantén estos archivos concisos. No dupliques información entre ellos.

Las sesiones futuras deben poder continuar leyendo únicamente STATUS, NEXT y las secciones relevantes del plan maestro.

No confundas ahorrar tokens con hacer un trabajo mediocre.

3. Reglas fundamentales

* Lee AGENTS.md, CLAUDE.md, docs/estado.md y la documentación relevante.
* Comprende la arquitectura existente antes de modificarla.
* Aprovecha los sistemas que ya funcionan.
* No elimines funcionalidades innecesariamente.
* No desarrolles desde cero lo que podamos descargar, adaptar y mejorar legalmente.
* Todo debe ser gratuito.
* No utilices APIs de IA de pago durante la ejecución del juego ni del taller.
* El desarrollo debe poder realizarse desde la nube con mi Mac apagada.
* Prioriza iPhone, PC y mandos.
* Trabaja en ramas independientes y abre pull requests.
* No fusiones a main ni publiques sin mi autorización.
* Conserva mecanismos de reversión.
* Audita todos los scripts externos antes de ejecutarlos.
* Comprueba licencias y conserva atribuciones.
* Fija versiones o commits de las dependencias.
* No incorpores puertas traseras, telemetría externa ni servicios innecesarios.
* No afirmes haber probado algo que únicamente has investigado.
* No modifiques la estética, escala del avatar, mapa, radio u otros sistemas sin una razón técnica justificada.

4. Investigación y descarga de recursos existentes

Investiga en:

* Roblox DevForum.
* Roblox Creator Store.
* GitHub.
* Documentación oficial de Roblox.
* Comunidades de desarrolladores.
* Proyectos de simulación vehicular.
* Documentación técnica de físicas de videojuegos.

Busca soluciones consolidadas y proyectos recientes.

Candidatos iniciales para vehículos

* OpenChassis: https://github.com/OpenDriveLabs/OpenChassis
* A-Chassis: https://github.com/lisphm/A-Chassis
* Improved Raycast Suspension System: https://github.com/infantry2kki/Improved-Raycast-Suspension-System
* Raycer: https://github.com/Ransomwave/Raycer
* KChassis: https://github.com/Kyariko/KChassis-for-Roblox
* Roblox Racing Template.

Candidatos iniciales para personajes

* ActionDoll: https://devforum.roblox.com/t/4533114
* RagdollService: https://devforum.roblox.com/t/4255978
* Active ragdolls.
* Animación procedural.
* Inverse Kinematics.
* Sistemas avanzados de locomoción y equilibrio.

Candidatos iniciales para agua

* Custom Medium Physics: https://devforum.roblox.com/t/1215306
* Ocean Deformation System: https://devforum.roblox.com/t/4719266
* Sistemas de flotación.
* Sistemas de natación.
* Sistemas de embarcaciones.
* Simulación de resistencia hidrodinámica.

Estas referencias son candidatos iniciales, no decisiones definitivas.

Verifica su existencia, disponibilidad, licencia y características reales. Busca alternativas superiores y versiones actualizadas.

Descarga los candidatos prometedores de cada fase y selecciona los mejores mediante pruebas objetivas.

No quiero únicamente una lista de enlaces. Quiero recursos funcionales que podamos probar.

Evita descargar dependencias de fases futuras hasta que realmente sean necesarias.

Si una licencia no permite reutilizar determinado código, descártalo como dependencia o utilízalo únicamente como referencia permitida.

5. LaCity Physics Lab

Construye un laboratorio temporal DENTRO de LaCity, en el mismo place y servidor del juego actual.

No quiero crear otra experiencia de Roblox.

Debe estar ubicado en una zona separada del mapa principal, suficientemente alejada para no interferir con la ciudad, evitando coordenadas extremas que provoquen problemas de precisión.

Genera el laboratorio mediante un módulo independiente, fácilmente activable, desactivable y eliminable.

El acceso debe estar restringido a propietarios y desarrolladores autorizados mediante validación del servidor.

Necesito poder entrar y salir desde el iPhone mediante una interfaz sencilla.

El laboratorio debe permitir:

* Generar cualquier vehículo del catálogo.
* Cambiar entre motores físicos.
* Modificar parámetros experimentales.
* Reiniciar pruebas.
* Restaurar vehículos y personajes.
* Consultar telemetría.
* Comparar diferentes configuraciones.
* Regresar a la ciudad.

Construye progresivamente las siguientes zonas:

* Recta de aceleración y frenado.
* Circuito de curvas cerradas y abiertas.
* Curvas de alta velocidad.
* Rampas.
* Baches.
* Reductores de velocidad.
* Pendientes.
* Terreno irregular.
* Asfalto.
* Arena.
* Césped.
* Tierra.
* Piscina y agua profunda.
* Pruebas de personajes.
* Pruebas de colisiones.
* Pruebas de objetos dinámicos.
* Espacio reservado para destrucción futura.

No dediques recursos excesivos al diseño visual del laboratorio. Es una instalación temporal de pruebas, no una nueva parte permanente de la ciudad.

Aprovecha StreamingEnabled, relevancia física y generación controlada para minimizar su impacto en los jugadores que permanecen en el mapa principal.

Cuando terminemos todo el proyecto y yo lo autorice, elimina completamente el laboratorio, geometría, interfaces y accesos, conservando los sistemas físicos definitivos y las pruebas automatizadas reutilizables.

6. FASE 1 — Physics Core

Construye una capa física universal sobre el motor nativo de Roblox.

No reemplaces innecesariamente su simulación de cuerpos rígidos.

Centraliza:

* Unidades y conversiones.
* Escala.
* Gravedad.
* Masa y densidad.
* Fuerzas e impulsos.
* Fricción.
* Restitución.
* Resistencia.
* Materiales físicos.
* Grupos de colisión.
* Propiedad de red.
* Validación del servidor.
* Eventos físicos compartidos.
* Physics LOD.
* Presupuestos de rendimiento.
* Telemetría.

Actualmente existe una referencia aproximada de 2.9 studs por metro. Audita su coherencia antes de modificarla.

No cambies arbitrariamente la gravedad global ni la escala del mundo.

Crea una base de datos universal de materiales físicos:

* Asfalto seco y mojado.
* Hormigón.
* Arena.
* Césped.
* Tierra.
* Grava.
* Metal.
* Madera.
* Cristal.
* Agua.
* Plástico.
* Caucho.

Cada material podrá definir agarre, resistencia, elasticidad, densidad, sonidos, partículas y comportamiento ante impactos cuando corresponda.

Los demás sistemas deben consultar esta misma base de datos en lugar de duplicar parámetros.

Mantén el núcleo sencillo. No construyas abstracciones complejas sin una necesidad concreta.

7. FASE 2 — Vehicle Physics

Esta es la primera gran prioridad después de Physics Core.

Actualmente utilizamos arcade-v1, basado principalmente en LinearVelocity y AlignOrientation, con ruedas principalmente visuales.

Conserva arcade-v1 como respaldo.

Integra mediante adaptadores los motores descargados que superen la auditoría.

Necesito poder utilizar exactamente la misma carrocería con diferentes motores físicos dentro del laboratorio.

Compara las alternativas y selecciona los mejores componentes.

El sistema definitivo debe contemplar:

Chasis y suspensión

* Masa e inercia.
* Centro de gravedad.
* Distribución de peso.
* Transferencia de peso.
* Suspensión independiente.
* Raycast o Shapecast.
* Amortiguadores.
* Muelles.
* Compresión y extensión.
* Barras estabilizadoras.
* Inclinación natural de la carrocería.

Neumáticos

* Agarre longitudinal y lateral.
* Deslizamiento.
* Curvas de fricción.
* Modelos de neumáticos como Pacejka simplificado, si resultan adecuados.
* Pérdida progresiva de adherencia.
* Derrapes naturales.
* Subviraje.
* Sobreviraje.
* Diferentes superficies.

Motor y transmisión

* Potencia.
* Torque.
* Curvas de torque.
* RPM.
* Marchas.
* Transmisión automática y manual cuando corresponda.
* Diferenciales.
* Tracción FWD, RWD y AWD.
* Freno motor.
* Respuesta del acelerador.

Frenado y asistencias

* Resistencia aerodinámica.
* Carga aerodinámica.
* Comportamiento en el aire.
* Aterrizajes.
* Colisiones.
* Transferencia de fuerzas.
* Daños mecánicos.
* Interacción con objetos, personajes y agua.

Quiero sentir el peso, la potencia y la personalidad de cada vehículo.

No quiero convertir LaCity en Assetto Corsa. El objetivo es simcade: una conducción accesible como GTA, pero con profundidad física convincente.

Los sedanes, SUV, muscle cars, deportivos, superdeportivos, pickups y futuras motocicletas deben sentirse realmente diferentes.

Integra los nuevos motores con:

* Vehiculos.json.
* Cars.luau.
* VehicleService.
* VehicleController.
* WheelView.
* WorkshopBody.
* VehicleImpact.
* Cámara de conducción.
* Radio.
* Interiores.
* Volantes.
* Asientos.
* Menú de vehículos.
* Taller.
* Futuras modificaciones mecánicas.

Aprovecha la arquitectura modular y versionada existente.

No obligues a reimportar las carrocerías cuando cambiemos el motor físico.

8. Importación de físicas de Assetto Corsa

Nuestro taller ya admite modelos de Assetto Corsa.

Investiga cómo aprovechar los parámetros físicos de archivos accesibles y autorizados:

* car.ini
* engine.ini
* power.lut
* drivetrain.ini
* suspensions.ini
* tyres.ini
* brakes.ini
* aero.ini
* setup.ini
* ui_car.json

Desarrolla un importador determinista, sin IA, que pueda extraer cuando estén disponibles:

* Peso.
* Potencia.
* Torque.
* Curva de potencia.
* Distribución de masa.
* Marchas.
* Relaciones de transmisión.
* Tipo de tracción.
* Distancia entre ejes.
* Ancho de vías.
* Altura.
* Suspensión.
* Neumáticos.
* Aerodinámica.

No descifres archivos protegidos ni eludas restricciones.

Comprueba que tenemos autorización para reutilizar sus datos.

Normaliza y convierte los valores a las unidades de LaCity.

No copies parámetros ciegamente: las físicas de Assetto Corsa y Roblox son diferentes.

Adapta los resultados al modelo simcade de LaCity.

Si faltan datos, utiliza perfiles por categoría y marca claramente qué valores fueron importados, estimados o ajustados.

Quiero que incorporar un nuevo carro al taller pueda generar automáticamente una configuración física inicial razonable, sin consumir tokens de IA.

9. FASE 3 — Character Physics

Investiga, descarga y evalúa sistemas existentes antes de implementar uno propio.

Implementa progresivamente:

* Inercia.
* Aceleración y desaceleración.
* Cambios naturales de dirección.
* Equilibrio.
* Adaptación a pendientes.
* Inverse Kinematics.
* Reacciones a impactos.
* Tropiezos.
* Caídas.
* Ragdoll.
* Active ragdoll cuando resulte viable.
* Recuperación del equilibrio.
* Transiciones entre animación y simulación física.
* Interacción con vehículos y objetos.

Estudia la filosofía de Euphoria utilizada históricamente por Rockstar, sin intentar conseguir código propietario.

Revisa el ragdoll anterior de LaCity, las razones por las que fue desactivado y mis decisiones documentadas.

No reactives automáticamente sistemas que anteriormente rechacé.

Quiero resultados naturales, no movimientos que se vean excesivamente artificiales o Roblox.

Conserva la compatibilidad con los avatares, animaciones y controles actuales.

10. FASE 4 — Water Physics

LaCity es una ciudad costera inspirada en California. El océano y la playa son importantes.

Investiga y adapta recursos existentes para:

* Flotación.
* Resistencia hidrodinámica.
* Natación.
* Entrada y salida del agua.
* Cambios de velocidad al sumergirse.
* Interacción de vehículos con agua.
* Hundimiento cuando corresponda.
* Embarcaciones.
* Oleaje físico cuando sea viable.
* Interacción entre agua y objetos.

No confundas un océano visualmente atractivo con un sistema de físicas acuáticas.

Ambos deben complementarse.

Prioriza soluciones compatibles con el océano actual y eficientes en dispositivos móviles.

Evita fuerzas duplicadas entre la flotación nativa de Roblox y cualquier simulación personalizada.

11. FASE 5 — World Physics

Implementa las interacciones físicas generales del mundo:

* Objetos dinámicos.
* Puertas.
* Cajas.
* Objetos transportables.
* Mobiliario móvil.
* Reacciones a impactos.
* Transferencia de impulsos.
* Rodamiento.
* Deslizamiento.
* Viento.
* Fricción según superficies.
* Interacción entre vehículos, personajes y objetos.

Utiliza sistemas centralizados y eventos.

Evita que cada objeto tenga un script independiente ejecutándose permanentemente.

Aprovecha la suspensión de simulación para objetos inactivos y los mecanismos nativos de Roblox.

12. FASE 6 — Destruction Physics

Esta fase queda expresamente entre las últimas prioridades.

No la desarrolles antes de que los vehículos, personajes, agua y objetos dinámicos funcionen correctamente.

Investiga recursos existentes para:

* Cristales rompibles.
* Postes derribables.
* Mobiliario urbano destructible.
* Daños de carrocería.
* Piezas desprendibles.
* Deformaciones simuladas.
* Escombros.
* Restauración de objetos.
* Sincronización multijugador.

Prioriza destrucción localizada, convincente y optimizada.

No implementes destrucción indiscriminada de edificios completos si compromete el rendimiento.

13. FASE 7 — Advanced Physics

Esta será la última fase.

Implementa únicamente cuando las anteriores sean suficientemente estables:

* Movimiento secundario de ropa.
* Cabello.
* Cuerdas.
* Cadenas.
* Vegetación interactiva.
* Deformaciones avanzadas.
* Partículas físicas.
* Detalles secundarios de vehículos.
* Simulación ambiental adicional.

Investiga y descarga recursos existentes cuando sean necesarios.

No sacrifiques rendimiento por detalles que apenas se perciben.

14. Coherencia física entre sistemas

Este es uno de los requisitos centrales.

No quiero una colección de motores independientes que reaccionen de maneras incompatibles.

Todos los sistemas deben compartir convenciones físicas y contratos comunes.

Ejemplos:

* Si un carro entra en arena, cambia su tracción, resistencia, sonido y partículas.
* Si un carro golpea un objeto dinámico, ambos reaccionan coherentemente.
* Si un vehículo cae al agua, interactúan velocidad, masa, flotación y resistencia.
* Si un personaje cae sobre una pendiente, su reacción depende de la inclinación y superficie.
* Si un carro recibe daños, estos pueden modificar su comportamiento mecánico.
* Si un objeto tiene determinada masa, esta debe influir coherentemente en sus interacciones con vehículos y personajes.

Establece contratos compartidos para:

* Materiales.
* Fuerzas.
* Impulsos.
* Colisiones.
* Daños.
* Estados físicos.
* Eventos.
* Propiedad de red.

Evita simular dos veces la misma fuerza o colisión.

15. Optimización extrema para iPhone

El rendimiento móvil es una prioridad del proyecto, no algo que se arregla al final.

Implementa cuando corresponda:

* Physics LOD.
* Simulación basada en relevancia, distancia y actividad.
* Suspensión de objetos inactivos.
* Reutilización de objetos.
* Agrupación de cálculos.
* Límites de partículas y escombros.
* Reducción adaptativa de efectos secundarios.
* Gestión eficiente de raycasts y shapecasts.
* Streaming.
* Network ownership.
* Validación del servidor.
* Protección contra manipulación de estados físicos.
* Presupuestos máximos de simulación.

No reduzcas innecesariamente la calidad física del vehículo que está conduciendo el jugador.

No supongas que raycasting siempre es más eficiente que las restricciones físicas nativas. Compara ambas alternativas.

Objetivos:

* 60 FPS cuando el dispositivo lo permita.
* Experiencia estable a 30 FPS en dispositivos más limitados.
* Sin servicios de pago durante la ejecución.
* Sin degradación significativa del rendimiento de la ciudad por tener el laboratorio activo.

Mide estos objetivos. No afirmes haberlos alcanzado sin pruebas.

16. Physics Studio dentro del taller existente

No crees otra página web ni otra herramienta independiente.

Integra Physics Studio dentro del taller actual de LaCity.

Debe permitir progresivamente:

* Seleccionar motores físicos.
* Administrar configuraciones globales.
* Configurar cada vehículo.
* Editar peso y centro de gravedad.
* Editar suspensión.
* Editar neumáticos.
* Configurar potencia y torque.
* Configurar marchas.
* Seleccionar tracción.
* Modificar asistencias.
* Administrar materiales físicos.
* Guardar perfiles.
* Importar y exportar configuraciones.
* Comparar configuraciones.
* Consultar resultados de pruebas.
* Revisar versiones anteriores.
* Revertir cambios.
* Preparar actualizaciones mediante el sistema de publicación existente.

Prioriza una interfaz sencilla, organizada y responsive.

Debe funcionar desde Safari en iPhone.

Las operaciones habituales no deben requerir:

* Tokens de IA.
* Modificar código manualmente.
* Tener mi Mac encendida.
* Navegar innecesariamente a GitHub.
* Utilizar herramientas externas.

Conserva los flujos actuales de importación, garaje, ocultación, restauración y publicación.

No construyas un editor visual complejo si una interfaz sencilla consigue el mismo resultado.

17. Telemetría y pruebas automatizadas

Construye herramientas deterministas que registren métricas reales:

* FPS.
* Tiempo de procesamiento.
* Coste de simulación.
* Velocidad.
* Aceleración.
* Tiempo de 0 a 100 km/h.
* Distancia de frenado.
* RPM.
* Marcha.
* Deslizamiento por rueda.
* Compresión de suspensión.
* Fuerzas laterales y longitudinales.
* Inclinación.
* Estabilidad.
* Comportamiento en colisiones.
* Rendimiento multijugador.
* Errores de sincronización.

Crea pruebas repetibles bajo las mismas condiciones.

Compara:

* Arcade-v1 y los motores candidatos.
* Diferentes categorías de vehículos.
* Diferentes superficies.
* Un vehículo.
* Seis vehículos.
* Cantidades superiores según la capacidad real.
* Diferentes tasas de actualización.
* Diferentes condiciones de red.

Utiliza las herramientas nativas de Roblox, pruebas automatizadas y workflows gratuitos cuando sea posible.

Distingue claramente:

* Pruebas matemáticas.
* Pruebas estáticas.
* Pruebas automatizadas.
* Pruebas ejecutadas realmente en Roblox.
* Pruebas pendientes en dispositivos físicos.

No inventes resultados ni confundas una simulación externa con una prueba real de Roblox.

No utilices servicios externos de pago para almacenar o analizar las métricas.

18. Colaboración entre Claude y Codex

Quiero aprovechar dos inteligencias diferentes, no duplicar el trabajo.

GitHub debe funcionar como fuente compartida de conocimiento.

* Registra investigaciones y decisiones.
* Comparte recursos descargados y sus licencias.
* Registra alternativas descartadas y sus motivos.
* Documenta problemas pendientes y resultados.
* Permite que Claude revise decisiones importantes de Codex y viceversa.
* Evita que ambos trabajen simultáneamente sobre los mismos archivos sin coordinación.
* Reparte tareas según las capacidades de cada agente.
* Aprovecha el trabajo anterior.
* No dependas de Claude para continuar si no está disponible.
* Mantén la colaboración compatible con sesiones nuevas y contextos reducidos.

Las pruebas, conversiones y publicaciones habituales deben funcionar mediante código convencional, no mediante una IA ejecutándose permanentemente.

19. Orden obligatorio de ejecución

1. Auditoría de la arquitectura actual.
2. Investigación y selección inicial de recursos.
3. Physics Core.
4. Laboratorio temporal dentro de LaCity.
5. Integración de candidatos vehiculares.
6. Comparación y pruebas de conducción.
7. Selección y perfeccionamiento del motor vehicular.
8. Character Physics.
9. Water Physics.
10. World Physics.
11. Destruction Physics.
12. Advanced Physics.
13. Validación integral.
14. Eliminación del laboratorio cuando yo lo autorice.

Trabaja mediante fases y pull requests independientes.

No avances a una fase posterior si existen problemas críticos de la anterior que comprometan su funcionamiento.

Las investigaciones de fases futuras pueden adelantarse cuando no produzcan consumo innecesario.

20. ALCANCE DE ESTA PRIMERA SESIÓN

Para controlar el consumo de tokens, en esta primera sesión concéntrate exclusivamente en:

1. Auditar la arquitectura física actual.
2. Guardar este plan maestro.
3. Configurar los archivos de continuidad entre Claude y Codex.
4. Investigar, seleccionar y descargar los candidatos vehiculares más prometedores.
5. Implementar la base mínima funcional de Physics Core.
6. Construir la primera versión del laboratorio temporal dentro de LaCity.
7. Preparar la arquitectura para integrar motores intercambiables.

Si queda capacidad, integra el primer motor candidato para obtener un prototipo jugable.

No intentes completar las siete fases en esta sesión.

Antes de terminar:

* Ejecuta las pruebas disponibles.
* Documenta los resultados reales.
* Actualiza docs/estado.md.
* Actualiza STATUS.md.
* Deja NEXT.md con la siguiente tarea exacta.
* Abre el pull request correspondiente.
* Identifica cualquier bloqueo que realmente requiera mi intervención.
* Conserva el juego estable y sin modificaciones experimentales activadas automáticamente.

Completa todo lo técnicamente posible sin detenerte a preguntarme por decisiones menores.

Si necesitas que pruebe personalmente la conducción, prepara una alternativa funcional que pueda probar desde mi iPhone una vez autorizada su publicación.

No quiero que simplemente me expliques cómo lo harías.

Empieza a ejecutarlo.

La filosofía del proyecto es aprovechar al máximo lo que ya existe, invertir tokens únicamente donde aporten valor y conseguir que LaCity destaque por sus físicas sin perder rendimiento, accesibilidad ni facilidad de desarrollo.
