# Selección vehicular
Ejecutar `bash docs/physics/candidates.sh` para recuperar los cuatro repositorios en un directorio temporal, con LICENSE, inventario y lista de llamadas para auditar. SHA completos en el script. El script solo descarga y genera índices. Conservar avisos MIT y fuentes cubiertas/modificaciones MPL al distribuir.

| GitHub | Licencia | Último commit descargado | Evidencia y decisión |
|---|---|---|---|
| OpenDriveLabs/OpenChassis | MPL-2.0 | 2026-12-13 | 116 Luau. packages/physics incluye Pacejka, paso fijo, transmisión y asistencias. Prioridad simcade, revisar dependencias y coste. |
| Ransomwave/Raycer | MIT | 2026-11-04 | 2 Luau. stepVehicle lanza rayos por rueda, calcula resorte y amortiguación. Primer prototipo por tamaño. Revisar require configurable y sintaxis const antes de adaptar. |
| lisphm/A-Chassis | MPL-2.0 | 2026-11-21 | 19 Luau, Drive, Initialize y plugins. Referencia de restricciones. Evitar duplicar controles y actualizador. |
| infantry2kki/Improved-Raycast-Suspension-System | MIT | 2026-03-22 | 3 RBXM sin Luau suelto. Aplazado hasta extraer y auditar scripts. |
| Kyariko/KChassis-for-Roblox | GPL-3.0 | API, push 2025-01-05 | Sin descarga por menor actividad y obligaciones de distribución a revisar. |

[Plantilla Racing](https://create.roblox.com/docs/resources/templates#racing) confirma coche y pista modular. Sin licencia de redistribución verificada. [Creator Store](https://create.roblox.com/store/models?keyword=chassis) no devolvió fichas verificables en HTML. [DevForum](https://devforum.roblox.com/t/5004855) y [vehículo raycast](https://devforum.roblox.com/t/4893056) localizados vía buscador, sin permiso comprobado. [Unidades Roblox](https://create.roblox.com/docs/physics/units) como referencia. Falta comparación dinámica.

## Código usado en el prototipo
Licencias completas en [licenses](licenses). Los SHA vehiculares siguen en candidates.sh. Revisión limitada al código incorporado.
- Ransomwave/Raycer MIT · getDriveAcceleration y stepVehicle adaptados en Physics/Raycer. Excluidos plugins, require configurable, sonido, interfaz y autoenderezado.
- OpenDriveLabs/OpenChassis MPL-2.0 · packages/physics/src/TireContact.luau (matemática pura, bucles acotados) bajo src/shared/Vendor, con aviso y formato local. Fuente pública en esta rama. Se usa solveWheel + force. No incluye su chasis completo ni su transmisión. A-Chassis implicaría otro montaje, controles y plugins para las mismas carrocerías, sin ventaja demostrada en esta prueba.
- [RagdollService](https://devforum.roblox.com/t/4255978) · Brawldude2/RagdollService aa2088aad00f4ddc6cb538aeab16368d68594d91, MIT. Solo datos R15Legacy de articulaciones y exclusiones adaptados en LabLimits. Sin su remoto. No se ejecutaron los paquetes completos.
- [ActionDoll](https://devforum.roblox.com/t/4533114) · autor permite uso con crédito. Descargado ns_beanz, SHA256 285cce4e92b94e3b6e0c95e3a717ecd0a83554594fddcbf61332df52ab49ed39. Place binario con enfoque sin Humanoid, no ejecutado. Incompatible como sustitución directa de R15 y asientos.
- skyzwrl/procedural-animation c507147a706569b9b8a3ecb0439f0f7102f75f5b, MIT, descargado. IK de dos huesos y apoyo de pies requieren cadena TypeScript. Aplazado hasta evaluar marcha actual. Creator Store (ragdoll) sin fichas verificables en respuesta HTML. No se incorporaron modelos opacos.
