# Operación con presupuesto de $0

El taller conserva su API web, OAuth, biblioteca privada y cola SQLite. Una sola instalación
puede atender al iPhone y a los colaboradores. La reproducción, revisión y publicación usan
la misma interfaz. El procesamiento continúa en el worker después de cerrar Safari.

| Opción | Resultado |
| --- | --- |
| GitHub Actions estándar | Gratuito para repos públicos en runners estándar. Apto para CI y publicación del juego, incluido un ensayo ARM64 con audio generado. GitHub restringe el uso desproporcionado como parte de una aplicación serverless. Se mantiene fuera de la cola de inferencia para usuarios. |
| Oracle Always Free A1 ARM64 | Puede alojar los contenedores en una cuenta que ya tenga acceso a Always Free. Sus 1.500 OCPU-horas y 9.000 GB-horas mensuales equivalen aproximadamente a 2 OCPU y 12 GB continuos. Hay límites regionales de capacidad y Oracle puede recuperar instancias ociosas. |
| Hugging Face Spaces CPU Basic | La máquina CPU Basic figura con tarifa $0 por hora. Crear un Space con Gradio o Docker requiere un plan de pago según la documentación actual. |
| Safari con ONNX Runtime Web | WebAssembly permite inferencia local y evita transferir audio, pero la ejecución depende del teléfono y puede detenerse al cerrar o suspender Safari. El soporte WebGPU depende de versión y operadores. |
| GitHub Pages | Sigue siendo el acceso existente y puede enlazar el taller. Sirve contenido estático. |

## Compatibilidad del worker

La imagen oficial AMD64 de Sanitune sigue siendo una referencia, pero el taller construye
su propio worker. ARM64 conserva el separador Demucs, el diccionario de Sanitune y la
mezcla original con los fades de censura. En ARM64 se usa Faster Whisper con marcas por
palabra de CTranslate2. Estas marcas pueden diferir de la alineación fonética de WhisperX.
AMD64 sigue usando WhisperX por defecto. Ambos permiten ajustar cada fragmento.

PyTorch 2.8, TorchAudio, CTranslate2, ONNX Runtime, NumPy y SciPy tienen distribuciones
Linux ARM64 para el entorno fijado. TorchCodec 0.7 requerido por Pyannote 4.0.2 no ofrece
una rueda ARM64 equivalente. El perfil ARM64 evita Pyannote y TorchCodec y compila sphn durante la construcción. El proyecto
audio-separator sí publica imágenes ARM64 con modelos UVR. Conservar Demucs evita
cambiar el modelo que genera la instrumental y reutiliza la mezcla ya probada.

La cola limita la concurrencia a un trabajo, limita a 24 intentos por 24 horas móviles y
conserva las separaciones para reanudar. Las interrupciones del proceso se reintentan
hasta tres veces. El audio de usuarios queda en el volumen privado del taller. La prueba
de GitHub Actions genera su propia muestra y no recibe archivos ni credenciales.

Activa únicamente los recursos Always Free de una cuenta elegible y sigue el montaje
HTTPS y OAuth del [README](README.md). Se requiere acceso a esa cuenta y a su DNS o a
un subdominio gratuito. El código no crea cuentas, activa promociones ni habilita
facturación. El taller queda pendiente de activación hasta contar con ese acceso.

- [Cuotas y límites de runners estándar](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)
- [Términos de GitHub Actions](https://docs.github.com/en/site-policy/github-terms/github-terms-for-additional-products-and-features)
- [Oracle Always Free](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm)
- [Hugging Face Spaces](https://huggingface.co/docs/hub/en/spaces-overview)
- [ONNX Runtime Web](https://onnxruntime.ai/docs/get-started/with-javascript/web.html)
- [Audio Separator](https://github.com/hnyswamin/audio-separator)
