# Decisiones técnicas y de diseño (vigentes)

Formato: fecha · decisión · motivo. Añade al final; si una se revoca, muévela a `descartado.md`.

- 2026-10-31 · Ciudad original inspirada en el LA real (OSM + relieve público), no en Los Santos. · Propiedad intelectual / DMCA.
- 2026-12-10 · Rojo + GitHub como fuente; publicación automática con Open Cloud al fusionar a `main`. · Caleb trabaja desde el móvil.
- 2026-12-10 · Método: tomar modelos gratis de la tienda (inventario Calepi19), cargarlos con InsertService desde `Config/Models.luau` sin scripts, y pulirlos. · Lo creado desde cero se ve "muy Roblox".
- 2026-12-10 · Zona: Santa Mónica + Venice + Marina del Rey; compresión radial `0.6·d/(1+d/6000)`, colinas x1.3, `MAP_SCALE = 2`. · Escala de mundo abierto.
- 2026-12-10 · Concepto: RP + policías y ladrones con policía NPC, coches valiosos con suerte e identidad única, propiedades con ingreso con tope. Sin casino de apuestas. · Reglas de Roblox y visión de Caleb.
- 2026-12-10 · Primera versión "con todo" y algo jugable cuanto antes, puliendo por iteraciones. · Preferencia de Caleb.
- 2026-12-10 · Probar con "Analizar modelos" (versión guardada) antes de pedir permiso para publicar.
- 2026-12-11 · Trazado solo avenidas y calles principales (opción C); manzanas grandes = parcelas.
- 2026-12-11 · Calles como superficie continua (RoadMesh) sobre un suelo suavizado único (smoothGround).
- 2026-12-11 · Edificios fuera hasta que las calles estén bien; parcelas vacías. Los edificios vendrán de la tienda o de un builder contratado.
- 2026-12-11 · Gráficos: Future + PBR + atmósfera (Roblox no tiene shaders). Sin Blur/DepthOfField (móvil).
- 2026-12-11 · Texturas CC0 propias (Poly Haven / ambientCG) subidas por Open Cloud; para el terreno, pasar por Studio. Presupuesto $0.
- 2026-12-11 · HUD con la distribución de GTA 6 pero piezas propias; minimapa con ViewportFrame.
- 2026-12-11 · Ningún agente fusiona ni publica sin permiso explícito de Caleb. Documentación compartida en AGENTS.md + docs/.
- 2026-12-12 · Asfalto claro y cálido por tipo de calle con 2 texturas CC0 compartidas + tono por pieza (no un juego de texturas por tipo: memoria del iPhone).
- 2026-12-12 · Modelos glTF/glb subidos por Open Cloud conservan el PBR (SurfaceAppearance con color, normal, rugosidad y metal): probado con Barrel_01 y coast_rocks_01 de Poly Haven (1,27 M → ~15 k triángulos con gltf-transform). Escala: 1 m del glTF = 1 stud (hay que escalar ×~3,5). Ver `recursos-externos` en la memoria del proyecto.
- 2026-12-15 · Coches propios por piezas y arquetipos. La antigua prioridad de tienda deja de aplicar a coches completos. Se permiten componentes con licencia compatible, trazabilidad y revisión. Conservar proporciones del avatar.
- 2026-12-15 · Avatar único R15 estándar (Caleb): todos los jugadores entran al 100 % de altura, anchura, profundidad y cabeza, sin proporciones Rthro; usan las seis piezas base de HumanoidDescription, incluida la cabeza. Conservan ropa, pelo, accesorios y cara clásica. La geometría de cabezas dinámicas se sustituye. Sombreros y calzado pueden modificar la silueta visible. Motivo: que quepan todos en los coches sin agrandarlos de más. Los coches se calibran para ese avatar.
- 2026-12-15 · Caleb: los datos importantes se registran como normas (AGENTS.md) para que ningún agente tenga que preguntarlos otra vez.

- 2026-12-20 (Caleb): en el juego del grupo, es admin (SkyDev: paneles ☀, 🔧, laboratorios) todo el que tenga en el grupo el mismo rango que corocotiki19 o uno mayor (`SkyConfig.DeveloperRankOf`).
- 2026-12-27 · Edificios de la playa hechos por Claude en Blender (Caleb lo pidió con fotos de referencia). Escala 3,5 studs/m, planta 12; 1 de cada 4 entrable (GTA 6 ≈ 28 %), con escalera/ascensor a todos los pisos y un par de habitaciones. Ver sistemas/edificios.md.
