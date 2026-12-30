$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$constructor = Join-Path (Join-Path $root 'constructor') 'construir.ps1'
$registry = Join-Path (Join-Path (Join-Path $root 'constructor') 'datos') 'registro.txt'
$remove = Join-Path (Join-Path (Join-Path $root 'constructor') 'datos') 'quitar.txt'

function Assert-True([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw "FALLO: $Message" }
    Write-Host "OK: $Message"
}

foreach ($path in @($constructor, $registry, $remove)) {
    Assert-True (Test-Path -LiteralPath $path) "Existe $path"
}

$tokens = $null
$parseErrors = $null
[System.Management.Automation.Language.Parser]::ParseFile($constructor, [ref]$tokens, [ref]$parseErrors) | Out-Null
Assert-True ($parseErrors.Count -eq 0) "construir.ps1 parsea sin errores PowerShell"

$scriptText = Get-Content -LiteralPath $constructor -Raw
Assert-True ($scriptText -match "ValidateSet\('Pro'\)") "El constructor solo admite Windows 11 Pro"
Assert-True ($scriptText -match "Professional") "La imagen base debe ser Windows 11 Pro"
Assert-True ($scriptText -notmatch 'EnterpriseLTSC|IoT LTSC|ValidateSet\([^)]*Home') "No hay rutas de edicion Home/Enterprise/LTSC"

$removeLines = @(Get-Content -LiteralPath $remove | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') })
$badRemove = @($removeLines | Where-Object { $_ -notmatch '^(APP|CAP|FUN)\|[^|]+$' })
Assert-True ($badRemove.Count -eq 0) "Todas las reglas de eliminacion tienen formato valido"
$duplicateRemove = @($removeLines | Group-Object { ($_ -split '\|')[0] + '|' + ($_ -split '\|')[1] } | Where-Object Count -gt 1)
Assert-True ($duplicateRemove.Count -eq 0) "No hay reglas de eliminacion duplicadas"

$protected = @(
 'Microsoft.WindowsCamera','Microsoft.Windows.Photos','Microsoft.WindowsSoundRecorder',
 'Microsoft.MicrosoftStickyNotes','Microsoft.Office.OneNote','Microsoft.OutlookForWindows',
 'microsoft.windowscommunicationsapps','MicrosoftCorporationII.QuickAssist',
 'OneCoreUAP.OneSync','Language.Handwriting','Language.Speech',
 'Printing-XPSServices-Features','Microsoft.MSPaint','Microsoft.Paint'
)
foreach ($item in $protected) {
    $match = @($removeLines | Where-Object { $_ -match [regex]::Escape($item) })
    Assert-True ($match.Count -eq 0) "Se conserva $item"
}
Assert-True (@($removeLines | Where-Object { $_ -eq 'APP|Microsoft.WindowsStore' }).Count -eq 1) "Store queda opcional, no provisionada por defecto"

$registryLines = @(Get-Content -LiteralPath $registry | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') })
$badRegistry = @($registryLines | Where-Object { $_ -notmatch '^(SW|SY|US)\|[^|]+\|[^|]+\|(REG_DWORD|REG_BINARY|REG_SZ|REG_EXPAND_SZ|-)\|.*$' })
Assert-True ($badRegistry.Count -eq 0) "Todas las entradas de registro tienen cinco campos válidos"
$duplicateRegistry = @($registryLines | Group-Object { ($_.Split('|')[0..2] -join '|') } | Where-Object Count -gt 1)
Assert-True ($duplicateRegistry.Count -eq 0) "No hay destinos de registro duplicados"

$forbidden = @(
 'PreventDeviceEncryption','DoNotUpdateToEdgeWithChromium',
 'DisableWindowsUpdateAccess','NoAutoUpdate','DisableAntiSpyware',
 'DisableFirewall'
)
foreach ($pattern in $forbidden) {
    Assert-True ($scriptText -notmatch [regex]::Escape($pattern) -and (Get-Content -LiteralPath $registry -Raw) -notmatch [regex]::Escape($pattern)) "No se fuerza la configuracion peligrosa $pattern"
}

Assert-True (-not $scriptText.Contains("'/ResetBase'") -and -not $scriptText.Contains('"/ResetBase"')) "No se ejecuta DISM /ResetBase"

foreach ($required in @('wuaueng.dll','MsMpEng.exe','mpssvc.dll','audiosrv.dll','wlansvc.dll','bthserv.dll','spoolsv.exe','D3D12.dll','ClipSVC.dll','Winre.wim')) {
    Assert-True ($scriptText.Contains($required)) "El constructor comprueba la presencia de $required"
}

Write-Host ''
Write-Host "QA estatica completada. Esto NO prueba la instalacion real, la interfaz, drivers, red, audio, GPU ni recuperacion en VM."
