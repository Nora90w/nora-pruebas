<#  Constructor de Nora's OS 11.
    Toma una ISO oficial de Windows 11 x64 (no la modifica) y crea Noras_OS_11_x64.iso con su SHA256 y un informe.
    No cambia nada del Windows donde se ejecuta: trabaja sobre una copia en una carpeta propia y la borra al terminar.  #>
[CmdletBinding()]
param(
  [string]$Iso, [ValidateSet('Pro')][string]$Edicion = 'Pro', # unica edicion admitida: Windows 11 Pro x64
  [string]$Salida,                                 # donde queda la ISO; si no se dice, la carpeta 'salida' de aqui
  [string]$Trabajo = "$env:SystemDrive\NorasOS_trabajo",
  [switch]$MisControladores,                       # agrega los controladores de red y disco de este PC
  [switch]$ConClave,                               # pide una clave para poder instalar la ISO
  [switch]$Rapido, [switch]$Pausa)                 # Rapido: comprime menos, para pruebas. Pausa: espera Enter antes de cerrar la ventana
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'; $Host.UI.RawUI.WindowTitle = "Nora's OS 11 - Constructor"
$NOMBRE = "Nora's OS 11"; $MARCA = 'carpeta-de-trabajo-de-noras-os.txt'
if (-not $Salida) { $Salida = Join-Path $PSScriptRoot 'salida' }; $dat = Join-Path $PSScriptRoot 'datos'; $arc = Join-Path $PSScriptRoot 'archivos'
$Trabajo, $Salida = $Trabajo, $Salida | ForEach-Object { $x = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($_).TrimEnd('\'); if ($x -like '?:') { "$x\" } else { $x } }   # rutas completas y sin barra final
$informe = [Collections.Generic.List[string]]::new(); $montadas = [Collections.Generic.List[string]]::new(); $colmenas = [Collections.Generic.List[string]]::new(); $isoMontada = $null
$total = 12; $script:n = 0
function Paso($t) { $script:n++; Write-Host "`n[$script:n/$total] $t" -ForegroundColor White }
function Dice($t, $c = 'Gray') { Write-Host "      $t" -ForegroundColor $c; $informe.Add($t) }
function Aviso($t) { Dice "AVISO: $t" 'Yellow' }
Add-Type -TypeDefinition @'
using System; using System.Diagnostics; using System.Runtime.InteropServices; using Microsoft.Win32; using Microsoft.Win32.SafeHandles;
public static class Colmena {   // registro de la imagen: hay claves que Windows protege hasta del administrador; se abren con el permiso de restaurar copias, sin cambiarles el dueno
  [StructLayout(LayoutKind.Sequential, Pack = 4)] struct P { public int N; public long L; public int A; }
  [DllImport("advapi32.dll")] static extern bool OpenProcessToken(IntPtr p, int a, out IntPtr t);
  [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] static extern bool LookupPrivilegeValue(string s, string n, out long l);
  [DllImport("advapi32.dll")] static extern bool AdjustTokenPrivileges(IntPtr t, bool d, ref P n, int l, IntPtr a, IntPtr b);
  [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] static extern int RegCreateKeyEx(IntPtr k, string s, int r, string c, int o, int a, IntPtr q, out SafeRegistryHandle h, out int d);
  [DllImport("ntdll.dll")] static extern int NtDeleteKey(SafeRegistryHandle h);
  public static void Guardar(object o, string f) {   // copia a un archivo la imagen que entrega Windows
    var s = (System.Runtime.InteropServices.ComTypes.IStream)o; var b = new byte[4 << 20]; IntPtr n = Marshal.AllocHGlobal(8);
    try { using (var w = System.IO.File.Create(f)) for (int k; ; w.Write(b, 0, k)) { s.Read(b, b.Length, n); if ((k = Marshal.ReadInt32(n)) == 0) break; } } finally { Marshal.FreeHGlobal(n); }
  }
  static Colmena() { IntPtr t; OpenProcessToken(Process.GetCurrentProcess().Handle, 0x28, out t); foreach (string n in new[] { "SeBackupPrivilege", "SeRestorePrivilege" }) { P p = new P { N = 1, A = 2 }; LookupPrivilegeValue(null, n, out p.L); AdjustTokenPrivileges(t, false, ref p, 0, IntPtr.Zero, IntPtr.Zero); } }
  public static RegistryKey Abrir(string k) { SafeRegistryHandle h; int d, e = RegCreateKeyEx(new IntPtr(unchecked((int)0x80000002)), k, 0, null, 4, 0, IntPtr.Zero, out h, out d); if (e != 0) throw new Exception("Registro " + k + ": error " + e); return RegistryKey.FromHandle(h); }
  public static void Poner(string k, string n, object v, string t) { using (RegistryKey r = Abrir(k)) if (t == "-") r.DeleteValue(n, false); else r.SetValue(n, v, (RegistryValueKind)Enum.Parse(typeof(RegistryValueKind), t)); }
  public static void Borrar(string k) { using (RegistryKey r = Registry.LocalMachine.OpenSubKey(k)) if (r == null) return; using (RegistryKey r = Abrir(k)) { foreach (string s in r.GetSubKeyNames()) Borrar(k + "\\" + s); int e = NtDeleteKey(r.Handle); if (e != 0) throw new Exception("Registro " + k + ": no se pudo borrar"); } }
}
'@
function GB($b) { '{0:N2} GB' -f ($b / 1GB) }
function Nativo($prog, [string[]]$a, [int[]]$bien = @(0)) {   # programa de Windows: si falla, se detiene con su mensaje
  $ErrorActionPreference = 'Continue'; $s = & $prog @a 2>&1 | ForEach-Object { "$_" }; if ($LASTEXITCODE -notin $bien) { throw "$prog devolvio $LASTEXITCODE. $(($s | Where-Object { $_.Trim() } | Select-Object -Last 4) -join ' ')" }; $s
}
function Intenta($prog, [string[]]$a) { $ErrorActionPreference = 'Continue'; & $prog @a 2>&1 | Out-Null; $LASTEXITCODE -eq 0 }   # si falla, sigue
function EsAdmin { ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }
function AbrirIso($f) { Mount-DiskImage -ImagePath $f -Access ReadOnly | Out-Null; $script:isoMontada = $f; for ($k = 0; $k -lt 20; $k++) { $l = (Get-DiskImage -ImagePath $f | Get-Volume).DriveLetter; if ("$l".Trim([char]0, ' ')) { return "${l}:" }; Start-Sleep -Milliseconds 500 }; throw 'Windows no le dio una letra a la ISO.' }
function Leer($f) { [IO.File]::ReadAllLines((Join-Path $dat $f)) | Where-Object { $_ -and -not $_.StartsWith('#') } }
function Copiar($de, $a) { Get-ChildItem -LiteralPath $de -Force | Copy-Item -Destination $a -Recurse -Force }   # con -LiteralPath: una carpeta con [ ] en el nombre no es un patron
function Carpeta($p) { New-Item -ItemType Directory -Force -Path $p | Out-Null; $p }
function Vaciar($p) {                                          # borra una carpeta protegida DENTRO de la imagen
  if (-not (Test-Path -LiteralPath $p)) { return 0 }
  if (-not ([IO.Path]::GetFullPath($p)).StartsWith([IO.Path]::GetFullPath($Trabajo) + [IO.Path]::DirectorySeparatorChar)) { throw "Ruta fuera de la carpeta de trabajo: $p" }
  $t = (Get-ChildItem -LiteralPath $p -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
  $v = Carpeta (Join-Path $Trabajo 'vacio'); Nativo robocopy.exe @($v, $p, '/MIR', '/B', '/R:1', '/W:1', '/NFL', '/NDL', '/NJH', '/NJS', '/NP') (0..7) | Out-Null
  Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue; [long]$t
}
function Aligerar($dir) { Nativo dism.exe @('/English', "/Image:$dir", '/Cleanup-Image', '/StartComponentCleanup') | Out-Null }   # no usar /ResetBase: conservar la posibilidad de desinstalar actualizaciones integradas
function Montar($wim, $i, $dir) { Carpeta $dir | Out-Null; Mount-WindowsImage -ImagePath $wim -Index $i -Path $dir | Out-Null; $montadas.Add($dir) }
function Desmontar($dir) { Dismount-WindowsImage -Path $dir -Save -CheckIntegrity | Out-Null; [void]$montadas.Remove($dir) }
function Exportar($de, $i, $a, $comp, $nombre, [switch]$Arranque) { $x = @('/English', '/Export-Image', "/SourceImageFile:$de", "/SourceIndex:$i", "/DestinationImageFile:$a", "/Compress:$comp", '/CheckIntegrity'); if ($nombre) { $x += "/DestinationName:$nombre" }; if ($Arranque) { $x += '/Bootable' }; Nativo dism.exe $x | Out-Null }
function Colmenas($m) { foreach ($c in @(@('SW', "$m\Windows\System32\config\SOFTWARE"), @('SY', "$m\Windows\System32\config\SYSTEM"), @('US', "$m\Users\Default\NTUSER.DAT"))) { Nativo reg.exe @('load', "HKLM\NORA_$($c[0])", $c[1]) | Out-Null; $colmenas.Add("HKLM\NORA_$($c[0])") } }
function Soltar { [GC]::Collect(); [GC]::WaitForPendingFinalizers(); foreach ($c in @($colmenas)) { for ($k = 0; $k -lt 6; $k++) { if (Intenta reg.exe @('unload', $c)) { [void]$colmenas.Remove($c); break }; Start-Sleep 1 } } ; if ($colmenas.Count) { throw "No se pudo cerrar el registro de la imagen: $($colmenas -join ', ')" } }
function Limpiar {                                             # deja el PC como estaba, tambien si algo falla
  try { Soltar } catch { }
  foreach ($d in @($montadas)) { try { Dismount-WindowsImage -Path $d -Discard | Out-Null } catch { Write-Host "      No se pudo soltar $d. Ejecuta: dism /Unmount-Image /MountDir:$d /Discard" -ForegroundColor Yellow } }
  if ($isoMontada) { Dismount-DiskImage -ImagePath $isoMontada -ErrorAction SilentlyContinue | Out-Null }
  if (-not (Get-ChildItem -LiteralPath $Trabajo -Filter 'montar*' -Directory -ErrorAction SilentlyContinue | Where-Object { Get-ChildItem -LiteralPath $_.FullName -Force | Select-Object -First 1 }) -and (Test-Path -LiteralPath (Join-Path $Trabajo $MARCA))) { Remove-Item -LiteralPath $Trabajo -Recurse -Force -ErrorAction SilentlyContinue }
}
function CrearIso($de, $a) {                                   # arma la ISO con la funcion que ya trae Windows (IMAPI2): UDF 1.02 con arranque BIOS y UEFI. No baja nada
  $i = New-Object -ComObject IMAPI2FS.MsftFileSystemImage; $i.FreeMediaBlocks = 16000000; $i.FileSystemsToCreate = 4; $i.UDFRevision = 0x102; $i.VolumeName = 'NORAS_OS_11'; $i.StageFiles = $false
  $i.BootImageOptionsArray = [object[]]@(foreach ($x in @(0, 'boot\etfsboot.com'), @(0xEF, 'efi\microsoft\boot\efisys.bin')) {
    $s = New-Object -ComObject ADODB.Stream; $s.Type = 1; $s.Open(); $s.LoadFromFile("$de\$($x[1])"); $b = New-Object -ComObject IMAPI2FS.BootOptions; $b.PlatformId = $x[0]; $b.Emulation = 0; $b.AssignBootImage($s); $b.PSObject.BaseObject })
  $i.Root.AddTree($de, $false); $r = $i.CreateResultImage(); [Colmena]::Guardar($r.ImageStream, $a)
  if ((Get-Item -LiteralPath $a).Length -ne [long]$r.TotalBlocks * $r.BlockSize) { throw 'La ISO quedo cortada.' }
  $k = [byte[]]::new(2048); $f = [IO.File]::OpenRead($a); $f.Position = 17 * 2048; [void]$f.Read($k, 0, 2048); $f.Position = 2048L * [BitConverter]::ToInt32($k, 71); [void]$f.Read($k, 0, 2048); $f.Close()   # catalogo de arranque: entrada BIOS y entrada UEFI
  if ($k[0] -ne 1 -or $k[32] -ne 0x88 -or $k[65] -ne 0xEF -or $k[96] -ne 0x88) { throw 'La ISO quedo sin arranque BIOS o UEFI.' }
}
function Inf($p) { if (Test-Path -LiteralPath $p) { @(Get-ChildItem -LiteralPath $p -Recurse -Filter *.inf -File).Count } else { 0 } }

try {
  Paso 'Revisando el equipo y la ISO'
  if (-not (EsAdmin)) { throw 'Abre Construir.cmd y acepta el permiso de administrador.' }
  foreach ($f in 'nora-os.exe', 'nora-instalador.exe', 'plantilla.xml', 'LayoutModification.xml', 'nora.ico', 'oem.bmp', 'nora.theme', 'bloqueo.jpg', 'fondos', 'cuenta', 'accesos') { if (-not (Test-Path -LiteralPath (Join-Path $arc $f))) { throw "Falta archivos\$f. Descomprime de nuevo la carpeta completa." } }
  if (-not $Iso) { $c = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter *.iso -File | Where-Object Name -notlike 'Noras_OS*'); $Iso = if ($c.Count -eq 1) { $c[0].FullName } else { (Read-Host '      Arrastra aqui la ISO oficial de Windows 11 y pulsa Enter').Trim('"', ' ') } }
  $Iso = (Resolve-Path -LiteralPath $Iso).Path; if ([IO.Path]::GetExtension($Iso) -ne '.iso') { throw 'Eso no es un archivo .iso.' }
  if ((Test-Path -LiteralPath $Trabajo) -and -not (Test-Path -LiteralPath (Join-Path $Trabajo $MARCA)) -and (Get-ChildItem -LiteralPath $Trabajo -Force | Select-Object -First 1)) { throw "La carpeta $Trabajo ya existe y no es de Nora's OS. Usa -Trabajo con otra." }
  if ($Trabajo -match '[\s\[\]]' -or $Trabajo -like '?:\') { throw 'La carpeta de trabajo tiene que ser una carpeta sin espacios ni corchetes en el nombre.' }
  $u = Get-PSDrive -Name ([IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Trabajo)).Substring(0, 1)); if ($u.Free -lt 40GB) { throw "Hacen falta 40 GB libres en $($u.Name): y hay $(GB $u.Free). Libera espacio o usa -Trabajo D:\NorasOS_trabajo." }
  foreach ($c in 'SW', 'SY', 'US', 'PE') { [void](Intenta reg.exe @('unload', "HKLM\NORA_$c")) }   # si la ventana se cerro a la mitad, quedaron abiertas
  if (Test-Path -LiteralPath $Trabajo) { Get-WindowsImage -Mounted | Where-Object { $_.Path -like "$Trabajo*" } | ForEach-Object { Dismount-WindowsImage -Path $_.Path -Discard | Out-Null }; Remove-Item -LiteralPath $Trabajo -Recurse -Force }
  Carpeta $Trabajo | Out-Null; Set-Content -LiteralPath (Join-Path $Trabajo $MARCA) -Value 'Se puede borrar.'; Carpeta $Salida | Out-Null
  $r = AbrirIso $Iso
  $e = Carpeta "$Trabajo\ensayo"; foreach ($x in 'boot', 'efi') { Copy-Item -LiteralPath "$r\$x" -Destination $e -Recurse -Force }; CrearIso $e "$e.iso"; Dice 'Ensayo de una ISO de arranque en este PC: bien'   # si esto va a fallar, que sea ahora y no al final
  $orig = @("$r\sources\install.wim", "$r\sources\install.esd") | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1; if (-not $orig) { throw 'La ISO no tiene sources\install.wim ni install.esd: no es una ISO oficial de instalacion.' }
  $ed = @(Get-WindowsImage -ImagePath $orig | ForEach-Object { Get-WindowsImage -ImagePath $orig -Index $_.ImageIndex })
  $ed = @($ed | Where-Object { "$($_.Architecture)" -in '9', 'x64', 'amd64' }); if (-not $ed) { throw 'La ISO no es de 64 bits (x64).' }
  $build = ([version]$ed[0].Version).Build; if ($build -lt 22000) { throw "Esta ISO es de Windows 10. $NOMBRE usa Windows 11: baja la ISO oficial de microsoft.com/software-download/windows11." }
  if ($build -lt 26100) { throw "Windows 11 build $build ya no recibe actualizaciones. Baja la ISO actual de microsoft.com/software-download/windows11." }
  $quiero = @{ Pro = @('Professional') }[$Edicion] # NORA'S OS 11 solo admite Windows 11 Pro
  $e = $quiero | ForEach-Object { $x = $_; $ed | Where-Object EditionId -eq $x } | Select-Object -First 1
  if (-not $e) { throw "La ISO no trae Windows 11 $Edicion. Trae: $(@($ed | ForEach-Object ImageName) -join ', ')." }
  $idioma = @($e.Languages)[0]; Dice "Base: $($e.ImageName) - $($e.Version) - $idioma - ISO de $(GB (Get-Item -LiteralPath $Iso).Length)"
  if ($e.EditionId -like '*Eval') { Aviso 'Es una version de evaluacion: dura 90 dias y sirve solo para probar.' } else { Dice 'Edicion validada para el proyecto: Windows 11 Pro x64.' }
  if ($build -eq 26100) { Aviso 'Windows 11 24H2 Pro ya no recibe actualizaciones de seguridad desde el 13-10-2026; usa una versión compatible más reciente.' }

  Paso 'Copiando Windows a la carpeta de trabajo (varios minutos, sin mostrar avance)'
  $wim = Join-Path $Trabajo 'install.wim'; Exportar $orig $e.ImageIndex $wim 'fast'
  $m = Join-Path $Trabajo 'montar'; Montar $wim 1 $m

  Paso 'Quitando lo de Microsoft (se conservan Defender, Windows Update y las dependencias)'
  $q = Leer 'quitar.txt' | ForEach-Object { , ($_ -split '\|') }; $k = 0
  $lista = @(Get-AppxProvisionedPackage -Path $m); foreach ($a in $lista) { if (@($q | Where-Object { $_[0] -eq 'APP' -and $a.DisplayName -eq $_[1] }).Count) { Remove-AppxProvisionedPackage -Path $m -PackageName $a.PackageName | Out-Null; $k++ } }
  Dice "Aplicaciones quitadas: $k de $($lista.Count)"; $k = 0
  foreach ($c in @(Get-WindowsCapability -Path $m -LimitAccess | Where-Object State -eq 'Installed')) { if (@($q | Where-Object { $_[0] -eq 'CAP' -and $c.Name -like "$($_[1])~*" }).Count) { try { Remove-WindowsCapability -Path $m -Name $c.Name | Out-Null; $k++ } catch { Aviso "No se pudo quitar $($c.Name) Motivo: $($_.Exception.Message)" } } }
  Dice "Caracteristicas quitadas: $k"
  foreach ($x in $q | Where-Object { $_[0] -eq 'FUN' }) { $o = Get-WindowsOptionalFeature -Path $m -FeatureName $x[1] -ErrorAction SilentlyContinue; if ($o -and "$($o.State)" -like 'Enable*') { try { Disable-WindowsOptionalFeature -Path $m -FeatureName $x[1] | Out-Null } catch { Aviso "No se pudo apagar $($x[1]) Motivo: $($_.Exception.Message)" } } }
  $b = 0; foreach ($c in 'Edge', 'EdgeCore') { $b += Vaciar "$m\Program Files (x86)\Microsoft\$c" }; if ($b) { Dice "Navegador Microsoft Edge quitado: $(GB $b)" }; if (@(Get-ChildItem -LiteralPath "$m\Program Files (x86)\Microsoft\EdgeWebView\Application" -Filter msedgewebview2.exe -File -Recurse -ErrorAction SilentlyContinue).Count -gt 0) { Dice 'WebView2 Runtime conservado en la imagen' } else { Aviso 'WebView2 Runtime no encontrado en la ruta esperada; validar e integrar el instalador oficial antes de crear la ISO' }; if (Test-Path -LiteralPath "$m\Program Files (x86)\Microsoft\EdgeUpdate\MicrosoftEdgeUpdate.exe") { Dice 'Mecanismo de actualización de WebView2 conservado' } else { Aviso 'Edge Update no encontrado; validar el mecanismo oficial de mantenimiento de WebView2' }
  Get-ChildItem -Path "$m\ProgramData\Microsoft\Windows\Start Menu\Programs", "$m\Users\Public\Desktop", "$m\Users\Default\Desktop", "$m\Users\Default\AppData\Roaming\Microsoft\Windows\Start Menu\Programs", "$m\Users\Default\AppData\Roaming\Microsoft\Internet Explorer\Quick Launch" -Recurse -Include 'Microsoft Edge.lnk', 'OneDrive.lnk' -ErrorAction SilentlyContinue | Remove-Item -Force

  Paso 'Dejando listas las funciones que piden juegos y programas'
  $act = @(Get-ChildItem -LiteralPath (Join-Path $PSScriptRoot 'actualizaciones') -Recurse -File -ErrorAction SilentlyContinue | Where-Object Extension -in '.msu', '.cab' | Sort-Object Name)
  foreach ($a in $act) { Dice "Integrando $($a.Name)..."; Add-WindowsPackage -Path $m -PackagePath $a.FullName | Out-Null }
  if (-not $act) { Dice 'Sin actualizaciones en la carpeta "actualizaciones": Windows Update las baja al conectarse.' }
  try { Aligerar $m; Dice 'Restos de componentes limpiados' } catch { Aviso "Windows no dejo limpiar los restos de componentes; la ISO queda un poco mas grande. Motivo: $($_.Exception.Message)" }
  foreach ($x in @(@('NetFx3', '.NET 3.5'), @('DirectPlay', 'DirectPlay para juegos antiguos'))) { try { Enable-WindowsOptionalFeature -Path $m -FeatureName $x[0] -All -LimitAccess -Source "$r\sources\sxs" | Out-Null; Dice "$($x[1]) activado" } catch { Aviso "$($x[1]) no se pudo activar sin internet; Windows lo ofrece cuando un programa lo pida. Motivo: $($_.Exception.Message)" } }

  Paso 'Controladores'
  $ctl = Join-Path $PSScriptRoot 'controladores'; $dr = Carpeta (Join-Path $Trabajo 'controladores')
  if (Inf $ctl) { Copiar $ctl $dr }
  if ($MisControladores) { foreach ($d in @(Get-WindowsDriver -Online | Where-Object { $_.ClassName -in 'Net', 'SCSIAdapter', 'HDC', 'System' -and $_.ProviderName -notlike 'Microsoft*' })) { $o = Split-Path $d.OriginalFileName; if (Test-Path -LiteralPath $o) { Copy-Item -LiteralPath $o -Destination (Join-Path $dr "este-pc\$($d.Driver)") -Recurse -Force -Container -ErrorAction SilentlyContinue } } }
  $da = Carpeta (Join-Path $Trabajo 'controladores_arranque'); $j = 0
  foreach ($g in @(Get-ChildItem -LiteralPath $dr -Recurse -Filter *.inf -File | Group-Object DirectoryName)) {
    $cat = @(Get-ChildItem -LiteralPath $g.Name -Filter *.cat -File); $mal = @($cat | Where-Object { "$((Get-AuthenticodeSignature -LiteralPath $_.FullName).Status)" -ne 'Valid' })
    if (-not $cat -or $mal) { Aviso "Sin firma valida, no se incluye: $($g.Group[0].Name)"; $g.Group | Remove-Item -Force; continue }
    if ($g.Group | Where-Object { (Get-Content -LiteralPath $_.FullName -Raw) -match '(?im)^\s*Class\s*=\s*"?(SCSIAdapter|HDC)\b' }) { $j++; Copy-Item -LiteralPath $g.Name -Destination (Join-Path $da "d$j") -Recurse -Force }   # disco: tambien para el arranque
  }
  $nd = Inf $dr; if ($nd) { Dice "Controladores firmados incluidos: $nd" } else { Dice 'Sin controladores extra. Windows trae los suyos y baja los que falten al conectarse.' }

  Paso "Poniendo $NOMBRE dentro de Windows"
  $no = Carpeta "$m\NoraOS"; Copy-Item -LiteralPath (Join-Path $arc 'nora-os.exe'), (Join-Path $arc 'nora.ico') -Destination $no -Force; Copy-Item -LiteralPath (Join-Path $arc 'oem.bmp') -Destination "$no\logo.bmp" -Force
  Copiar "$arc\fondos" (Carpeta "$m\Windows\Web\Wallpaper\NoraOS"); Copiar "$arc\fondos" (Carpeta "$m\Users\Default\Pictures\Nora's OS"); Copy-Item -LiteralPath (Join-Path $arc 'bloqueo.jpg') -Destination "$m\Windows\Web\Screen\nora.jpg" -Force; Copy-Item -LiteralPath (Join-Path $arc 'nora.theme') -Destination (Carpeta "$m\Windows\Resources\Themes") -Force
  Copiar "$arc\cuenta" (Carpeta "$m\ProgramData\Microsoft\User Account Pictures")
  Copiar "$arc\accesos\inicio" (Carpeta "$m\ProgramData\Microsoft\Windows\Start Menu\Programs"); Copiar "$arc\accesos\escritorio" (Carpeta "$m\Users\Public\Desktop"); foreach ($x in "$m\ProgramData\Microsoft\Windows\Start Menu\Programs", "$m\Users\Public\Desktop") { $l = (New-Object -ComObject WScript.Shell).CreateShortcut("$x\Cambiar de pantalla.lnk"); $l.TargetPath = '%SystemRoot%\System32\DisplaySwitch.exe'; $l.Description = 'Duplicar, extender o usar solo una pantalla (Windows + P)'; $l.Save() }
  # un acceso directo por cada configuracion, en el escritorio y en Inicio
  $cfg = [ordered]@{ 'Modo de rendimiento' = 'modo'; 'Programas al inicio' = 'inicio'; 'Servicios' = 'servicios'; 'Ajustes' = 'ajustes'; 'Antes de jugar' = 'jugar'; 'Optimizar tu gráfica' = 'panel'; "Nora's Benchmark" = 'pruebas'; 'Subir los Hz del monitor' = 'hz'; 'Idioma y teclado' = 'idioma'; 'Restaurar todo' = 'deshacer' }
  foreach ($x in "$m\ProgramData\Microsoft\Windows\Start Menu\Programs", "$m\Users\Public\Desktop") { $cd = Carpeta "$x\Configuración de Nora's OS"; foreach ($cn in $cfg.Keys) { $l = (New-Object -ComObject WScript.Shell).CreateShortcut("$cd\$cn.lnk"); $l.TargetPath = 'C:\NoraOS\nora-os.exe'; $l.Arguments = $cfg[$cn]; $l.IconLocation = 'C:\NoraOS\nora.ico'; $l.Save() } }
  Copy-Item -LiteralPath (Join-Path $arc 'LayoutModification.xml') -Destination (Carpeta "$m\Users\Default\AppData\Local\Microsoft\Windows\Shell") -Force
  Copy-Item -LiteralPath (Join-Path $arc 'LayoutModification.xml') -Destination (Join-Path (Carpeta "$m\Windows\OEM") 'TaskbarLayoutModification.xml') -Force   # la via de Microsoft para la barra: sin ella Windows puede fijar un Edge que ya no esta, con icono en blanco
  Colmenas $m; $k = 0; $TIPO = @{ REG_DWORD = 'DWord'; REG_BINARY = 'Binary'; REG_SZ = 'String'; REG_EXPAND_SZ = 'ExpandString'; '-' = '-' }
  $wv = $null; foreach ($wp in @('NORA_SW\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}', 'NORA_SW\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}')) { $wv = Get-ItemProperty -LiteralPath "Registry::HKEY_LOCAL_MACHINE\$wp" -Name pv -ErrorAction SilentlyContinue; if ($wv) { break } }; if (-not $wv -or [string]::IsNullOrWhiteSpace([string]$wv.pv) -or [version]$wv.pv -le [version]'0.0.0.0') { throw 'La imagen no registra un WebView2 Runtime Evergreen válido. Integrar el instalador oficial y comprobar su instalación antes de crear la ISO.' }; Dice "WebView2 Runtime registrado: $($wv.pv)"
  if (-not (Test-Path -LiteralPath 'Registry::HKEY_LOCAL_MACHINE\NORA_SY\ControlSet001\Services\edgeupdate')) { throw 'Falta el servicio Edge Update requerido para mantener WebView2 Evergreen.' }
  foreach ($l in Leer 'registro.txt') { $c = $l -split '\|'; $v = $c[4]; if ($c[3] -eq 'REG_DWORD') { $v = [int]$v } elseif ($c[3] -eq 'REG_BINARY') { $v = [byte[]]($v -split '(..)' | Where-Object { $_ } | ForEach-Object { [Convert]::ToByte($_, 16) }) }; [Colmena]::Poner("NORA_$($c[0])\$($c[1])", $c[2], $v, $TIPO[$c[3]]); $k++ }
  # que nada crea que Edge sigue instalado
  $w = 'NORA_SW\WOW6432Node\Microsoft'; $kx = @("$w\Windows\CurrentVersion\Uninstall\Microsoft Edge")
  foreach ($c in 'DevHomeUpdate', 'OutlookUpdate') { $kx += "NORA_SW\Microsoft\WindowsUpdate\Orchestrator\UScheduler_Oobe\$c" }   # apps promocionales; conservar Edge Update para mantener WebView2
  foreach ($c in $kx) { [Colmena]::Borrar($c) }
  Soltar; Dice "Aspecto y ajustes de la imagen: $k valores"

  Paso 'Comprobando que lo importante sigue en su lugar'
  $s32 = "$m\Windows\System32"; $faltan = @()
  foreach ($x in @(@('Windows Update', "$s32\wuaueng.dll"), @('Defender', "$m\Program Files\Windows Defender\MsMpEng.exe"), @('Firewall', "$s32\mpssvc.dll"), @('Audio', "$s32\audiosrv.dll"), @('Wi-Fi', "$s32\wlansvc.dll"), @('Bluetooth', "$s32\bthserv.dll"), @('Impresoras', "$s32\spoolsv.exe"), @('DirectX 11', "$s32\d3d11.dll"), @('DirectX 12', "$s32\D3D12.dll"), @('Varios monitores', "$s32\DisplaySwitch.exe"), @('Instalador de apps', "$s32\AppXDeploymentServer.dll"), @('Licencias de la tienda', "$s32\ClipSVC.dll"), @('Recuperacion', "$s32\Recovery\Winre.wim"), @('PowerShell', "$s32\WindowsPowerShell\v1.0\powershell.exe"))) { if (-not (Test-Path -LiteralPath $x[1])) { $faltan += $x[0] } }
  if ($faltan) { throw "Falta en la imagen: $($faltan -join ', '). No se crea la ISO." }; Dice 'Update, Defender, Firewall, audio, Wi-Fi, Bluetooth, impresoras, DirectX, monitores y recuperacion: presentes'
  $fuentes = Carpeta (Join-Path $Trabajo 'fuentes'); foreach ($f in 'segoeui.ttf', 'segoeuib.ttf', 'seguisb.ttf') { if (Test-Path -LiteralPath "$m\Windows\Fonts\$f") { Copy-Item -LiteralPath "$m\Windows\Fonts\$f" -Destination $fuentes } }
  $re = Join-Path $Trabajo 'winre.wim'; $f = Get-Item -LiteralPath "$s32\Recovery\Winre.wim" -Force; $f.Attributes = 'Normal'; Copy-Item -LiteralPath $f.FullName -Destination $re -Force; Remove-Item -LiteralPath $f.FullName -Force   # va aparte: sirve de arranque y el instalador la deja en su particion
  Desmontar $m

  Paso 'Aligerando la recuperacion de Windows'
  $mr = Join-Path $Trabajo 'montar_recuperacion'; Montar $re 1 $mr; try { Aligerar $mr; Dice 'Restos de actualizaciones quitados; sus herramientas se conservan' } catch { Aviso "La recuperacion no se pudo aligerar; se incluye completa. Motivo: $($_.Exception.Message)" }
  if ($j) { try { Add-WindowsDriver -Path $mr -Driver $da -Recurse | Out-Null; Dice 'Controladores de disco agregados al arranque y a la recuperacion' } catch { Aviso "Algun controlador no sirve para el arranque; se usan los que trae Windows. Motivo: $($_.Exception.Message)" } }
  Desmontar $mr; $d = Carpeta (Join-Path $Trabajo 'iso'); $aw = Join-Path (Carpeta "$d\sources") 'boot.wim'; Exportar $re 1 $aw 'max' 'Recuperacion'   # boot.wim: 1 = recuperacion, 2 = la misma con el instalador; los archivos repetidos se guardan una vez

  Paso 'Poniendo el instalador propio en el arranque'
  $mb = Join-Path $Trabajo 'montar_arranque'; Montar $re 1 $mb; $nx = Carpeta "$mb\NoraOS"
  Copy-Item -LiteralPath (Join-Path $arc 'nora-instalador.exe') -Destination $nx
  $region = try { (Get-Culture).Name } catch { $idioma }; $t = [IO.File]::ReadAllText((Join-Path $arc 'plantilla.xml')).Replace('{IDIOMA}', $idioma).Replace('{REGION}', $region).Replace('{ZONA}', [Security.SecurityElement]::Escape([TimeZoneInfo]::Local.Id)); [void][xml]($t.Replace('{TECLADO}', '080A:0000080A')); [IO.File]::WriteAllText((Join-Path $nx 'plantilla.xml'), $t, [Text.UTF8Encoding]::new($false))
  Set-Content -LiteralPath "$nx\version.txt" -Value '11' -Encoding ASCII
  if ($idioma -like 'es-*') { Set-Content -LiteralPath "$nx\teclado.txt" -Value $(if ($idioma -eq 'es-ES' -and $region -eq 'es-ES') { '0C0A:0000040A' } else { '080A:0000080A' }) -Encoding ASCII }
  if ($ConClave) { $k1 = Read-Host '      Clave para instalar esta ISO' ; if ($k1.Length -lt 4) { throw 'La clave necesita al menos 4 caracteres.' }; $OutputEncoding = [Text.UTF8Encoding]::new($false); $sello = "$($k1 | & (Join-Path $arc 'nora-instalador.exe') sellar)".Trim(); if ($sello -notmatch '^\d+:[0-9a-f]{32}:[0-9a-f]{64}$') { throw 'No se pudo proteger la ISO con la clave.' }; Set-Content -LiteralPath "$nx\clave.txt" -Value $sello -Encoding ASCII; Dice 'La ISO pide clave para instalarse' }
  Set-Content -LiteralPath "$mb\Windows\System32\winpeshl.ini" -Encoding ASCII -Value '[LaunchApp]', 'AppPath=%SYSTEMDRIVE%\NoraOS\nora-instalador.exe'
  foreach ($f in Get-ChildItem -LiteralPath $fuentes -File) { if (-not (Test-Path -LiteralPath "$mb\Windows\Fonts\$($f.Name)")) { Copy-Item -LiteralPath $f.FullName -Destination "$mb\Windows\Fonts" } }
  foreach ($x in 'diskpart.exe', 'dism.exe', 'bcdboot.exe') { if (-not (Test-Path -LiteralPath "$mb\Windows\System32\$x")) { throw "El arranque de esta ISO no trae $x." } }
  Nativo reg.exe @('load', 'HKLM\NORA_PE', "$mb\Windows\System32\config\SYSTEM") | Out-Null; $colmenas.Add('HKLM\NORA_PE'); [Colmena]::Poner('NORA_PE\Setup', 'CmdLine', 'X:\NoraOS\nora-instalador.exe', 'String'); Soltar   # directo al instalador: winpeshl.exe abre una ventana negra
  Nativo reg.exe @('load', 'HKLM\NORA_PE', "$mb\Windows\System32\config\DEFAULT") | Out-Null; $colmenas.Add('HKLM\NORA_PE'); [Colmena]::Poner('NORA_PE\Control Panel\Desktop', 'WallPaper', ' ', 'String'); Soltar   # fondo negro mientras carga
  Desmontar $mb; Exportar $re 1 $aw 'max' 'Instalador' -Arranque

  Paso 'Comprimiendo (es lo que mas demora y no muestra avance; no cierres la ventana)'
  $cual = if ($Rapido) { 'install.wim', 'max' } else { 'install.esd', 'recovery' }; Exportar $wim 1 "$d\sources\$($cual[0])" $cual[1]
  foreach ($x in 'boot', 'efi') { Copy-Item -LiteralPath "$r\$x" -Destination $d -Recurse -Force }; foreach ($x in 'bootmgr', 'bootmgr.efi') { Copy-Item -LiteralPath "$r\$x" -Destination $d -Force }
  Get-ChildItem -LiteralPath $d -Recurse -File | ForEach-Object { $_.IsReadOnly = $false }
  Copy-Item -LiteralPath (Join-Path $arc 'nora-instalador.exe') -Destination "$d\Instalar sin pendrive.exe"   # el mismo programa: abierto en Windows, prepara la instalacion desde el disco
  $n2 = Carpeta "$d\NoraOS"; Set-Content -LiteralPath "$n2\version.txt" -Value '11' -Encoding ASCII; if ($nd) { Copy-Item -LiteralPath $dr -Destination "$n2\controladores" -Recurse -Force }
  $img = Get-ChildItem -LiteralPath "$d\sources" -Filter 'install.*'; Dice "Windows comprimido: $(GB $img.Length)"
  if ($img.Length -ge 4GB) { Aviso 'La imagen pasa de 4 GB: crea el USB con Rufus en NTFS.' }

  Paso 'Creando la ISO'
  $fin = Join-Path $Salida 'Noras_OS_11_x64.iso'; $tmp = Join-Path $Trabajo 'nueva.iso'
  CrearIso $d $tmp
  if (Test-Path -LiteralPath $fin) { Move-Item -LiteralPath $fin -Destination (Join-Path $Salida "Noras_OS_11_x64_anterior_$((Get-Item -LiteralPath $fin).LastWriteTime.ToString('yyyyMMdd_HHmmss')).iso") -Force }
  Move-Item -LiteralPath $tmp -Destination $fin

  Paso 'Verificando la ISO terminada'
  Dismount-DiskImage -ImagePath $isoMontada | Out-Null; $v = AbrirIso $fin
  foreach ($x in 'bootmgr', 'efi\boot\bootx64.efi', 'sources\boot.wim', "sources\$($img.Name)", 'NoraOS\version.txt') { if (-not (Test-Path -LiteralPath "$v\$x")) { throw "La ISO quedo incompleta: falta $x." } }
  if ((Get-FileHash -LiteralPath "$v\sources\$($img.Name)").Hash -ne (Get-FileHash -LiteralPath $img.FullName).Hash) { throw 'La imagen dentro de la ISO no coincide con la original.' }
  Dismount-DiskImage -ImagePath $fin | Out-Null; $isoMontada = $null
  Dice 'Archivos, imagen de Windows y arranque BIOS y UEFI: bien'
  $h = (Get-FileHash -LiteralPath $fin).Hash; Set-Content -LiteralPath "$fin.sha256" -Value "$h *Noras_OS_11_x64.iso" -Encoding ASCII
  $a = (Get-Item -LiteralPath $Iso).Length; $b = (Get-Item -LiteralPath $fin).Length; Dice "ISO original: $(GB $a)   $NOMBRE`: $(GB $b)   ($('{0:N0}' -f (100 - 100 * $b / $a)) % menos)"; Dice "SHA256: $h"
  Set-Content -LiteralPath (Join-Path $Salida 'informe.txt') -Value (@("$NOMBRE - $(Get-Date -Format 'dd-MM-yyyy HH:mm') - CORRECTO") + $informe) -Encoding UTF8
  Write-Host "`n  CORRECTO: la ISO esta creada y verificada.`n  $fin" -ForegroundColor Green; $codigo = 0
} catch { Write-Host "`n  ERROR en el paso $($script:n) de ${total}: $($_.Exception.Message)" -ForegroundColor Red; Write-Host "  (linea $($_.InvocationInfo.ScriptLineNumber)) La ISO no se creo. Tu Windows y tu ISO original no cambiaron." -ForegroundColor Gray; $codigo = 1
  try { Set-Content -LiteralPath (Join-Path $Salida 'informe.txt') -Value (@("$NOMBRE - $(Get-Date -Format 'dd-MM-yyyy HH:mm') - ERROR en el paso $($script:n) de ${total}: $($_.Exception.Message)") + $informe) -Encoding UTF8 } catch { } }
finally { Limpiar }
if ($Pausa) { Read-Host "`n  Pulsa Enter para cerrar" | Out-Null }
exit $codigo

[executed on device: WIN-8RHR58NU1UJ (4b2d7d27-7935-4034-bc2c-b5ae9d9a5390)]