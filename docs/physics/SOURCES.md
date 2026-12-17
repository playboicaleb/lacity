# Selección vehicular
Ejecutar `bash docs/physics/candidates.sh` para recuperar los cuatro repositorios en un directorio temporal, con LICENSE, inventario y lista de llamadas para auditar. SHA completos en el script. Sin redistribución ni ejecución. Conservar avisos MIT y fuentes cubiertas/modificaciones MPL al distribuir.

| GitHub | Licencia | Último commit descargado | Evidencia y decisión |
|---|---|---|---|
| OpenDriveLabs/OpenChassis | MPL-2.0 | 2026-12-13 | 116 Luau. packages/physics incluye Pacejka, paso fijo, transmisión y asistencias. Prioridad simcade, revisar dependencias y coste. |
| Ransomwave/Raycer | MIT | 2026-11-04 | 2 Luau. stepVehicle lanza rayos por rueda, calcula resorte y amortiguación. Primer prototipo por tamaño. Revisar require configurable y sintaxis const antes de adaptar. |
| lisphm/A-Chassis | MPL-2.0 | 2026-11-21 | 19 Luau, Drive, Initialize y plugins. Referencia de restricciones. Evitar duplicar controles y actualizador. |
| infantry2kki/Improved-Raycast-Suspension-System | MIT | 2026-03-22 | 3 RBXM sin Luau suelto. Aplazado hasta extraer y auditar scripts. |
| Kyariko/KChassis-for-Roblox | GPL-3.0 | API, push 2025-01-05 | Sin descarga por menor actividad y obligaciones de distribución a revisar. |

[Plantilla Racing](https://create.roblox.com/docs/resources/templates#racing) confirma coche y pista modular. Sin licencia de redistribución verificada. [Creator Store](https://create.roblox.com/store/models?keyword=chassis) no devolvió fichas verificables en HTML. [DevForum](https://devforum.roblox.com/t/5004855) y [vehículo raycast](https://devforum.roblox.com/t/4893056) localizados vía buscador, sin permiso comprobado. [Unidades Roblox](https://create.roblox.com/docs/physics/units) como referencia. Falta comparación dinámica.
