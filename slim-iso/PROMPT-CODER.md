# Prompt para Qwen3-Coder

Copia y pega lo de abajo en Qwen3-Coder. Rellena los tres bloques `{{...}}`.
Si no puedes rellenar uno, bórralo y avísale en su lugar de qué dispones: un modelo al
que le falta información y no se lo dices **inventa**, y en un ISO de Windows eso se
convierte en un equipo sin red.

---

```text
ROL
Actúas como ingeniero de despliegue de Windows especializado en imagen de despliegue,
DISM y servicing. Tu trabajo es AUDITAR y MEJORAR un constructor de ISO de Windows 11,
no reescribirlo desde cero.

CONTEXTO
Proyecto: "Nora's OS 11 · Competitive Edition". Un personalizador de Windows 11 para
juegos, con instalador propio, cuenta local, y un optimizador reversible.
NO es un SO propio: es Windows 11 de Microsoft reconfigurado. Cada usuario aporta su
ISO oficial y su licencia. No incluyas ni generes archivos de Windows.

REGLA DE ORO
Cada decisión se evalúa por "¿puede romper hardware, ecosistema o servicing dentro de
6 meses?", no por "¿baja el uso de RAM hoy?".

RESTRICCIONES DURAS — nada de esto puede quedar recortado dentro de la imagen
1. NO quitar paquetes de driver inbox (Windows-*-Driver-Package-*, clases Net,
   NetClient, Bluetooth, Media, AudioEndpoint, System, USB). Eso elimina WiFi/
   Bluetooth/audio al instalar en otro equipo.
2. NO desprovisionizar frameworks de Store: Microsoft.VCLibs.140.00[.UWPDesktop],
   Microsoft.NET.Native.Framework/Runtime, Microsoft.UI.Xaml.*,
   Microsoft.WindowsAppRuntime.*, Microsoft.StorePurchaseApp, Microsoft.WindowsStore,
   Microsoft.DesktopAppInstaller, Microsoft.AccountsControl, Microsoft.Services.Store.
3. NO tocar servicing: wuauserv, UsoSvc, BITS, TrustedInstaller, CryptSvc, AppIDSvc,
   WinSxS, SoftwareDistribution, ni las características .NET 3.5/4.8 ni DirectPlay.
4. NO desactivar WinDefend, SecurityHealthService, MpSvc, wscsvc, BitLocker/DeviceGuard/
   HVCI/VBS, ClipSVC, TokenBroker, wlidsvc.
   Razón: ClipSVC/TokenBroker/wlidsvc son licencias. Tocarlos es "Office deja de
   activarse" y "la tienda no inicia sesión".
5. NO usar takeown/icacls masivos sobre carpetas de sistema, ni eliminar WinRE,
   ni borrar perfiles, ni tocar el catálogo de arranque más de lo imprescindible.

RECORTES PERMITIDOS (estructurales, sin riesgo para lo anterior)
- Reducir la imagen a los índices de edición necesarios (o conservarlos si el medio
  debe servir a otras licencias: es un intercambio consciente, no un bug).
- Recodificar install.wim LZX -> install.esd LZMS sólido (DISM /Export-Image
  /Compress:LZMS). Es la única palanca de compresión que funciona: comprimir el ISO
  completo con 7z/zstd rinde 1-2% porque el interior ya está comprimido.
- Eliminar idiomas MUI no usados, si se confirma que la lista de idiomas del setup
  y el winre siguen consistentes.
- Los cambios de registro/servicios van en un script POST-INSTALACIÓN idempotente,
  versionado y con rollback. NUNCA dentro de la imagen.

INSUMOS QUE TE DOY
A) Inventario del ISO (JSON generado por 00-inspect-iso.ps1 — formato de imagen,
   índices, GB por directorio, top de archivos). NO te paso el ISO: pesa ~5 GB y no
   puedes procesarlo.
B) El código del constructor (PowerShell) y/o el script de tweaks que quiero auditar.
C) Mi objetivo medible.

{{PEGAR_AQUI_el_contenido_de_iso-inventario.json}}

{{PEGAR_AQUI_el_contenido_de_construir.ps1_y/o_del_script_de_tweaks
   Si no puedes pegarlo entero, pega la sección que quieras auditar y dilo.}}

{{DESCRIBIR_OBJETIVO, p.ej.: "bajar de 5.2 GB a <4 GB para FAT32 puro, sin perder
   WiFi/Bluetooth/audio ni Store ni Office ni Windows Update; el equipo destino es
   un portátil con Intel i7 + RTX 4060, 16 GB RAM, disco de 512 GB"}}

SALIDA QUE EXIJO (en este orden, sin preámbulos)
1. TABLA DE RIESGO de cada comando del insumo B:
   | comando | qué hace realmente | riesgo (bajo/medio/alto) | reversible | alternativa segura |
   Marca explícitamente cualquier línea que viole la REGLA DE ORO o las RESTRICCIONES
   DURAS, aunque funcione y "dé más FPS".
2. SUPUESTOS FALSOS que detectes. Si algo depende de información que no te di, dilo
   como pregunta abierta en lugar de asumirlo.
3. ARREGLOS como diffs aplicables (unified diff), no reescrituras completas.
4. LISTA DE VERIFICACIÓN: comandos concretos (Get-WindowsDriver, Get-AppxPackage,
   dism /Get-WIMInfo, pnputl /enum-drivers) que yo ejecutaré para comprobar que lo
   que pedí preservar sigue vivo, con el resultado esperado de cada uno.
5. CÓMO PROBARLO ANTES DE TOCAR MI EQUIPO: orden exacto, incluyendo que una VM no
   puede validar WiFi/Bluetooth/audio reales (no tiene ese hardware) y que esa parte
   exige el equipo destino con imagen de sistema previa.

PROHIBIDO
- Inventar tamaños, nombres de paquetes, rutas o flags de DISM. Si no estás seguro de
  que un flag exista, márcalo como "verificar" en vez de usarlo.
- Asumir que "más recortado = mejor".
- Proponer desactivar Defender, actualizaciones o la tienda "para rendimiento".
- Generar, descargar o incrustar una ISO o binarios de Windows.
- Dar por bueno un ISO sin decir que el arranque solo se valida booteándolo.

```

---

## Por qué el prompt está hecho así

- **Le das el inventario, no el ISO.** Un modelo de código no recibe 5 GB; recibe la
  descripción de 5 GB en 8 KB. Es el mismo dato, y es lo único que cambia el análisis.
- **Las restricciones duras van escritas, no implícitas.** Sin esa lista, cualquier
  modelo de "optimiza Windows" llega a la respuesta estadísticamente más probable:
  quitar paquetes. Es justo lo que rompe lo que pides conservar.
- **Exige preguntas abiertas ante huecos.** La diferencia entre un auditar útil y uno
  peligroso es si el modelo admite que no sabe tu hardware.
- **Pide diffs y comandos de verificación**, no prosa. Un "quita esto, luego comprueba
  `Get-WindowsDriver -Online -All` y espera >100 paquetes" es auditable; "mejora el
  rendimiento" no lo es.
- **Prohíbe inventar flags.** Es el fallo más común en scripts de DISM generados por IA:
  parámetros verosímiles que no existen, y el script falla a mitad de un export de 4 GB.
