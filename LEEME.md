# NORA'S OS 11 — pruebas privadas
Este repositorio es privado y contiene solo el código de construcción y las reglas de configuración necesarias para QA estática.

No se suben aquí:
- ISOs de Windows ni imágenes instalables.
- Ejecutables compilados de NORA.
- Contraseñas, claves de licencia ni datos personales.

GitHub Actions ejecuta comprobaciones estáticas en un runner Windows: sintaxis PowerShell, edición Pro, formato y duplicados de reglas, conservación de componentes y presencia de comprobaciones críticas.

**Límite:** estas pruebas no equivalen a una instalación interactiva. Mouse/teclado, UEFI, particiones, drivers reales, Wi-Fi, Bluetooth, audio, GPU, Windows Update, recuperación y rendimiento deben validarse después en una VM descartable.
