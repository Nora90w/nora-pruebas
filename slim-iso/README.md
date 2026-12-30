# Windows 11 Pro — Slim ISO (structural only)

Objetivo: reducir un ISO de Windows 11 Pro **sin tocar nada que pueda romper drivers,
audio, WiFi, Bluetooth, Ethernet, Microsoft Store u Office**.

## Principio rector

Un ISO de Windows 11 (~5.2 GB) ya está comprimido por dentro. `install.wim` usa LZX,
`install.esd` usa **LZMS sólido**. Aplicar 7z/zstd/xz encima del ISO completo rinde
**1–2 %**: no estás comprimiendo datos, estás reintentando comprimir datos ya comprimidos.

Por tanto solo hay dos palancas que funcionan:

| Palanca | Qué hace | Ganancia esperada | ¿Riesgo para tu lista de "no romper"? |
|---|---|---|---|
| **A. Un solo índice** | Conserva únicamente *Windows 11 Pro*; elimina Home, Education, Pro Education, Pro Workstations, N, etc. | 0.3–0.8 GB | No |
| **B. WIM (LZX) → ESD (LZMS sólido)** | Recodifica la imagen con diccionario sólido | 20–35 % de `install.*` | No |
| C. Quitar idiomas | Recorta MUI/PES | 0.1–0.4 GB | Sí (posible) → **desactivado por defecto** |
| D. `Remove-Package` / quitar appsx preinstalados | Debloat dentro de la imagen | 0.5–2 GB | **Sí, alto → NO se hace aquí** |

**D es exactamente lo que rompe lo que tú quieres preservar.** Los drivers inbox de
red/audio/Bluetooth viven en paquetes `Windows-*-Driver-Package-*`; las apps de Store
dependen de `VCLibs`, `Microsoft.NET.Native.*`, `Microsoft.UI.Xaml.*`. Recortarlos dentro
del ISO es la causa nº 1 de "mi Windows optimizado perdió WiFi y la tienda no abre".

Ver: `docs/whitelist.md`.

## Resultado esperable

Aquí está la distinción que conviene tener clara, porque hay dos preguntas distintas:

- **¿Se puede comprimir el ISO tal cual con 7z/zstd/xz?** No. Rinde 1–2 %, porque
  `install.wim` ya está comprimido.
- **¿Se puede reducir el ISO re-empacando la imagen interior?** **Sí**, y eso es lo que
  hace `10-build-slim-iso.ps1`: recodifica a LZMS sólido y deja un solo índice.

| Tu ISO contiene | Qué hace el script | Resultado |
|---|---|---|
| `install.wim` multi-edición (lo normal en el ISO oficial de MS) | WIM→ESD solid LZMS + solo índice Pro | **≈ 5.2 GB → 3.7–4.1 GB (−20 a −30 %)** |
| `install.wim` ya de un solo índice | solo recodificación | ≈ −15 % |
| `install.esd` | casi nada que rascar | ≈ 0 % (ya está en LZMS sólido) |

**Efecto colateral útil:** si la imagen resultante queda por debajo de 4 GB, el pendrive
puede ser FAT32 puro y arrancar por UEFI sin el apaño de particiones mixtas de Rufus.
Ese es normalmente el motivo real por el que conviene un ISO más pequeño.

Si alguien te promete un ISO de Windows 11 Pro "funcional" por debajo de ~3 GB, está
haciendo D: quitando componentes, y lo pagarás en drivers, Store u Office.
Ver: `docs/expectativas.md`.

**Lo primero es `00-inspect-iso.ps1`:** decide si hay ganancia en TU caso antes de
gastar 40 minutos en un export.

## Un mismo `install.esd`, instalado con ISO o sin ISO

El ISO es solo transporte. La imagen generada se puede consumir de cuatro formas —
arrancable, `setup.exe` in-place sin quemar nada, `DISM /Apply-Image` desde un USB de
WinPE, o VHD con arranque nativo. Cada una sirve para algo distinto y la 2 y la 4 son
las que te interesan para no arriesgar tu equipo actual:

→ **`docs/deploy-sin-iso.md`**

Ahí está también el coste real de "que funcione para todos": un índice único Pro rechaza
claves Home/EDU (`-KeepIndexes` lo evita a cambio de ~0.5 GB), `DISM /Set-Edition` solo
sube de edición y no baja, el bypass de TPM/CPU es lo que luego rompe actualizaciones, y
un ISO x64 no instala en ARM64.

## Requisitos

1. **Windows 10/11 x64**, sesión de administrador.
2. **Windows ADK** (gratis) — solo por `oscdimg.exe` y `efisys.bin`.
   Instala *Deployment Tools* únicamente (no hace falta el resto).
   Ruta habitual:
   `C:\Program Files (x86)\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\`
   - `oscdimg.exe` → genera el ISO
   - `efisys.bin` → imagen de arranque UEFI El Torito (no está en tu ISO, viene del ADK)
3. **Espacio libre**: ≥ 3 × el tamaño de tu ISO (staging + salida). Para 5.2 GB, ~16 GB.
4. Tu ISO **original, intacto**. Este paquete nunca escribe sobre él.

## Flujo

```powershell
# 0) Diagnóstico: ¿tienes .wim o .esd? ¿cuántos índices? ¿cuánto pesa cada cosa?
#    Esto decide si hay ganancia posible ANTES de intentar nada.
powershell -NoProfile -ExecutionPolicy Bypass -File .\00-inspect-iso.ps1 -IsoPath "D:\ISO\Win11_Pro.iso"
# -> genera iso-report.txt + iso-inventario.json

# 1) Construcción. Primero en seco para leer el plan:
powershell -NoProfile -ExecutionPolicy Bypass -File .\10-build-slim-iso.ps1 `
    -IsoPath "D:\ISO\Win11_Pro.iso" -OutDir "D:\ISO\out" -WhatIf

# ...luego real, solo Pro (maximo ahorro):
powershell -NoProfile -ExecutionPolicy Bypass -File .\10-build-slim-iso.ps1 `
    -IsoPath "D:\ISO\Win11_Pro.iso" -OutDir "D:\ISO\out"

# ...o conservando varias ediciones para que el medio sirva a otras licencias:
powershell -NoProfile -ExecutionPolicy Bypass -File .\10-build-slim-iso.ps1 `
    -IsoPath "D:\ISO\Win11_Pro.iso" -OutDir "D:\ISO\out" -KeepIndexes 1,4

# 2) Verificación: hashes, legibilidad de la imagen, y checklist de arranque en VM
powershell -NoProfile -ExecutionPolicy Bypass -File .\20-verify-iso.ps1 `
    -IsoPath "D:\ISO\out\Windows11-Pro-Slim.iso"
```

## Qué NO hace este paquete

- No instala ni modifica tu Windows en ejecución.
- No aplica el "prompt de optimización" dentro de la imagen. Los tweaks de registro y
  servicios van en un script **post-instalación**, versionado y reversible, no dentro
  del ISO: si algo se rompe, cambias el script y reinstalar es trivial; si algo se rompe
  dentro de la imagen, reconstruyes un ISO de 4 GB y rezas.
- No intenta reempaquetar `install.esd` protegidos (algunas descargas de Media Creation
  Tool producen ESD cifrados que DISM no puede exportar). El script lo detecta y te lo
  dice en vez de fallar a medias.
- No afirma que el ISO arranque: eso solo se comprueba booteándolo. Ver `20-verify` y
  `docs/vm-test-plan.md`.

## Orden de pruebas antes de fiarte del ISO

1. VM desechable (Hyper-V / VirtualBox / VMware) con red **aislada**.
2. Arranque UEFI **y** Legacy/BIOS (usan catálogos distintos).
3. Instalación completa hasta el escritorio.
4. Store abre e inicia sesión; Office se instala; `pnputl /enum-drivers` razonable.
5. Los drivers físicos de red/audio/WiFi/Bluetooth **no se pueden validar en una VM**
   (no hay hardware real). Eso exige una prueba en el equipo destino. Ver `docs/vm-test-plan.md`.
