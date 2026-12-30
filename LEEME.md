# NORA OS 11 — entorno público de diagnóstico

Este repositorio se utiliza para comprobar la infraestructura gratuita de GitHub Actions.

## Estado comprobado

- GitHub Actions: **diagnóstico aprobado** en el runner gratuito de Ubuntu.
- Ejecución verificada: el trabajo `diagnostico` completó todos sus pasos correctamente el 30-12-2026.
- Esta comprobación solo valida que el runner inicia y ejecuta el diagnóstico.

## Alcance y límites

Este resultado **no certifica** la ISO, el instalador, la compatibilidad con equipos, el rendimiento ni la estabilidad de Windows. Esas pruebas deben completarse primero en una máquina virtual y después en hardware real.

El código del constructor, las reglas internas, las imágenes ISO, los ejecutables y los datos privados no forman parte de los archivos actuales de esta rama pública.

> Nota de seguridad: borrar archivos de la rama actual no los elimina automáticamente del historial Git anterior. No uses este repositorio como almacén de secretos ni publiques credenciales. Para garantizar que los commits antiguos tampoco expongan contenido, el historial debe sanearse por separado.
