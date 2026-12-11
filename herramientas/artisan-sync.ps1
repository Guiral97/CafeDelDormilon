<#
  Sincronizador Artisan -> app de Café del Dormilón (tabla "tostiones" en Supabase)

  Lee los archivos de tueste (.alog) que Artisan guarda y sube cada tanda nueva a Supabase.
  Solo inserta tandas que todavía no existen: nunca pisa lo que se anota en la app
  (peso tostado, café verde, pedidos, notas).

  Uso (en PowerShell, desde la carpeta del proyecto):
    .\herramientas\artisan-sync.ps1 -Prueba        Muestra lo que subiría, sin conectarse a nada
    .\herramientas\artisan-sync.ps1 -Configurar    Guarda el correo y la contraseña del usuario del sincronizador
    .\herramientas\artisan-sync.ps1 -Todo          Sube todas las tandas (historial completo)
    .\herramientas\artisan-sync.ps1                Sube las tandas nuevas o cambiadas desde la última vez
    .\herramientas\artisan-sync.ps1 -Vigilar       Se queda revisando cada minuto (lo usa la tarea automática)
    .\herramientas\artisan-sync.ps1 -Instalar      Crea la tarea que lo arranca al iniciar sesión en Windows
    .\herramientas\artisan-sync.ps1 -Desinstalar   Quita esa tarea
    .\herramientas\artisan-sync.ps1 -Activar       Reanuda el vigilante (habilita la tarea y la arranca)
    .\herramientas\artisan-sync.ps1 -Desactivar    Pausa el vigilante (lo detiene y no arranca al iniciar sesión)
    .\herramientas\artisan-sync.ps1 -Estado        Dice si el vigilante está activo o desactivado

  La configuración queda en %APPDATA%\CafeDelDormilon\ (fuera del proyecto). La contraseña se guarda
  cifrada con la cuenta de Windows: solo este usuario en este computador puede leerla.
#>
param(
  [switch]$Prueba, [switch]$Configurar, [switch]$Todo, [switch]$Vigilar,
  [switch]$Instalar, [switch]$Desinstalar, [switch]$Activar, [switch]$Desactivar, [switch]$Estado
)
$ErrorActionPreference = 'Stop'

$Dir      = Join-Path $env:APPDATA 'CafeDelDormilon'
$CfgPath  = Join-Path $Dir 'artisan-sync.json'
$StatePath = Join-Path $Dir 'artisan-sync-estado.json'
$LogPath  = Join-Path $Dir 'artisan-sync.log'
$TaskName = 'Cafe del Dormilon - Artisan'
New-Item -ItemType Directory -Force $Dir | Out-Null

# Datos públicos del proyecto (los mismos que usa la app en index.html)
$DefaultUrl = 'https://ujpkqkcejchggctibewk.supabase.co'
$DefaultKey = 'sb_publishable_CATyhK3BlNjLvEDoQXWXbw_oxcPn8GU'

function Write-Log([string]$msg) {
  $line = '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg
  Write-Host $line
  try { Add-Content -Path $LogPath -Value $line -Encoding UTF8 } catch { }
}

function Read-Config {
  $cfg = [ordered]@{ supabaseUrl = $DefaultUrl; anonKey = $DefaultKey; email = ''; passwordCifrada = ''; carpetas = @() }
  if (Test-Path $CfgPath) {
    $j = Get-Content $CfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($p in $j.PSObject.Properties) { $cfg[$p.Name] = $p.Value }
  }
  return $cfg
}
function Save-Config($cfg) {
  ($cfg | ConvertTo-Json -Depth 4) | Set-Content -Path $CfgPath -Encoding UTF8
}

# Carpetas donde Artisan guarda: las de la configuración + las de los últimos archivos abiertos en Artisan
function Get-Folders($cfg) {
  $list = New-Object System.Collections.Generic.List[string]
  foreach ($c in @($cfg.carpetas)) { if ($c) { $list.Add([string]$c) } }
  try {
    $reg = Get-ItemProperty 'HKCU:\Software\Artisan-Scope\Artisan' -ErrorAction Stop
    foreach ($v in @($reg.lastLoadedProfile) + @($reg.recentFileList)) {
      foreach ($p in ("$v" -split '\s(?=[A-Za-z]:[\\/])')) {
        if ($p -match '\.alog$') { $list.Add((Split-Path ($p -replace '/', '\') -Parent)) }
      }
    }
  } catch { }
  return $list | ForEach-Object { $_.TrimEnd('\') } | Where-Object { $_ -and (Test-Path $_) } | Sort-Object -Unique
}

# ---------- lectura de un .alog (es un diccionario de Python escrito como texto) ----------
function Get-AlogValue([string]$t, [string]$key) {
  $m = [regex]::Match($t, "'$key':\s*('(?:[^'\\]|\\.)*'|\[[^\]]*\]|[-\d.eE]+|True|False|None)")
  if (-not $m.Success) { return $null }
  return $m.Groups[1].Value
}
function ConvertFrom-PyString([string]$s) {
  if ($null -eq $s) { return '' }
  $s = $s.Trim()
  if ($s.StartsWith("'") -and $s.EndsWith("'")) { $s = $s.Substring(1, $s.Length - 2) }
  $s = [regex]::Replace($s, '\\x([0-9a-fA-F]{2})', { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) })
  $s = [regex]::Replace($s, '\\u([0-9a-fA-F]{4})', { param($m) [string][char][Convert]::ToInt32($m.Groups[1].Value, 16) })
  return ($s -replace '\\n', "`n" -replace "\\'", "'" -replace '\\\\', '\').Trim()
}
function Get-Number($v) {
  if ($null -eq $v -or $v -eq 'None') { return $null }
  $d = 0.0
  if ([double]::TryParse(($v -replace "'", ''), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$d)) { return $d }
  return $null
}
function Get-NumList([string]$t, [string]$key) {
  $v = Get-AlogValue $t $key
  if (-not $v -or -not $v.StartsWith('[')) { return @() }
  return @($v.Trim('[', ']') -split ',' | Where-Object { $_.Trim() } | ForEach-Object { Get-Number $_.Trim() })
}
# Curva del tueste de CHARGE a DROP, con una muestra cada ~5 s para que pese poco en la app.
# En Artisan temp1 es ET (aire), temp2 es BT (grano); timeindex = [CHARGE, DRY, FCs, FCe, SCs, SCe, DROP, COOL].
function Get-Curve([string]$t) {
  $tx = Get-NumList $t 'timex'; $et = Get-NumList $t 'temp1'; $bt = Get-NumList $t 'temp2'; $ti = Get-NumList $t 'timeindex'
  if ($tx.Count -lt 10 -or $bt.Count -ne $tx.Count -or $et.Count -ne $tx.Count -or $ti.Count -lt 7) { return $null }
  $ci = [math]::Max(0, [int]$ti[0])
  $di = [int]$ti[6]; if ($di -le $ci -or $di -ge $tx.Count) { $di = $tx.Count - 1 }
  $t0 = $tx[$ci]
  $step = [math]::Max(1, [int][math]::Round(5 / (($tx[$di] - $t0) / ($di - $ci))))
  $idx = for ($i = $ci; $i -lt $di; $i += $step) { $i }
  $idx = @($idx) + $di
  $temp = { param($v) if ($null -eq $v -or $v -lt 0) { $null } else { [math]::Round($v, 1) } }
  $ev = [ordered]@{}
  $tp = Get-Number (Get-AlogValue $t 'TP_time'); if ($tp -gt 0) { $ev.tp = [math]::Round($tp) }
  foreach ($e in @(@('dry', 1), @('fcs', 2), @('fce', 3), @('scs', 4))) {
    $i = [int]$ti[$e[1]]; if ($i -gt $ci -and $i -lt $tx.Count) { $ev[$e[0]] = [math]::Round($tx[$i] - $t0) }
  }
  $ev.drop = [math]::Round($tx[$di] - $t0)
  $mode = ConvertFrom-PyString (Get-AlogValue $t 'mode')
  return [ordered]@{
    u  = $(if ($mode -eq 'F') { 'F' } else { 'C' })
    t  = @($idx | ForEach-Object { [math]::Round($tx[$_] - $t0) })
    bt = @($idx | ForEach-Object { & $temp $bt[$_] })
    et = @($idx | ForEach-Object { & $temp $et[$_] })
    ev = $ev
  }
}
# Humedad (%) de "Propiedades del tueste"; 0 = no se anotó
function Get-Moisture([string]$t, [string]$key) {
  $n = Get-Number (Get-AlogValue $t $key)
  if ($n -gt 0) { return [math]::Round($n, 1) } else { return $null }
}
# Densidad = [peso, 'unidad', volumen, 'unidad'] → g/L; 0 = no se anotó
function Get-Density([string]$t, [string]$key) {
  $m = [regex]::Match("$(Get-AlogValue $t $key)", '^\[\s*([-\d.eE]+)\s*,\s*''([^'']*)''\s*,\s*([-\d.eE]+)\s*,\s*''([^'']*)''')
  if (-not $m.Success) { return $null }
  $wf = @{ kg = 1000; g = 1; lb = 453.59237; oz = 28.349523 }[$m.Groups[2].Value.ToLower()]; if (-not $wf) { $wf = 1 }
  $vf = @{ l = 1; ml = 0.001; 'cm^3' = 0.001; gal = 3.78541; qt = 0.946353; pt = 0.473176; cup = 0.236588 }[$m.Groups[4].Value.ToLower()]; if (-not $vf) { $vf = 1 }
  $w = (Get-Number $m.Groups[1].Value) * $wf; $v = (Get-Number $m.Groups[3].Value) * $vf
  if ($w -gt 0 -and $v -gt 0) { return [math]::Round($w / $v) } else { return $null }
}
function Read-Alog([IO.FileInfo]$file) {
  $t = Get-Content $file.FullName -Raw -Encoding UTF8
  $uuid  = ConvertFrom-PyString (Get-AlogValue $t 'roastUUID')
  $lote  = Get-Number (Get-AlogValue $t 'roastbatchnr')
  $drop  = Get-Number (Get-AlogValue $t 'DROP_time')
  if (-not $uuid) { return [pscustomobject]@{ omitida = 'sin identificador de Artisan' } }
  if (-not $lote -or $lote -le 0) { return [pscustomobject]@{ omitida = 'sin número de tanda (prueba o tueste cancelado)' } }
  if (-not $drop -or $drop -le 0) { return [pscustomobject]@{ omitida = 'sin descarga (DROP)' } }

  # weight = [entrada, salida, 'unidad']
  $w = Get-AlogValue $t 'weight'
  $verde = 0; $tostado = $null
  $wm = [regex]::Match("$w", '^\[\s*([-\d.eE]+)\s*,\s*([-\d.eE]+)\s*,\s*''([^'']*)''')
  if ($wm.Success) {
    $unit = $wm.Groups[3].Value.ToLower()
    $f = @{ kg = 1000; g = 1; lb = 453.59237; oz = 28.349523 }[$unit]
    if (-not $f) { $f = 1000 }
    $verde = [math]::Round((Get-Number $wm.Groups[1].Value) * $f)
    $out = (Get-Number $wm.Groups[2].Value) * $f
    if ($out -gt 0) { $tostado = [math]::Round($out) }
  }
  $epoch = Get-Number (Get-AlogValue $t 'roastepoch')
  $iso = if ($epoch) { [DateTimeOffset]::FromUnixTimeSeconds([long]$epoch).ToString('yyyy-MM-ddTHH:mm:ssZ') } else { $null }
  $fecha = ConvertFrom-PyString (Get-AlogValue $t 'roastisodate')

  return [pscustomobject]@{
    omitida    = $null
    id         = $uuid
    archivo    = $file.Name
    tostado_en = $iso
    fecha      = $(if ($fecha) { $fecha } else { $null })
    lote       = [int]$lote
    titulo     = ConvertFrom-PyString (Get-AlogValue $t 'title')
    verde_g    = $verde
    tostado_g  = $tostado
    duracion_s = [math]::Round($drop)
    origen     = ConvertFrom-PyString (Get-AlogValue $t 'beans')
    notas      = ConvertFrom-PyString (Get-AlogValue $t 'roastingnotes')
    curva      = Get-Curve $t
    humedad_verde    = Get-Moisture $t 'moisture_greens'
    densidad_verde   = Get-Density  $t 'density'
    humedad_tostado  = Get-Moisture $t 'moisture_roasted'
    densidad_tostado = Get-Density  $t 'density_roasted'
  }
}
$Calidad = 'humedad_verde', 'densidad_verde', 'humedad_tostado', 'densidad_tostado'
$script:SinCalidad = $false   # true si Supabase aún no tiene esas columnas (falta correr tostiones.sql)

# ---------- Supabase ----------
function Get-Token($cfg) {
  if (-not $cfg.email -or -not $cfg.passwordCifrada) {
    throw 'Falta el usuario del sincronizador. Corre primero:  .\herramientas\artisan-sync.ps1 -Configurar'
  }
  $sec = ConvertTo-SecureString $cfg.passwordCifrada
  $pw = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
  $body = [Text.Encoding]::UTF8.GetBytes((@{ email = $cfg.email; password = $pw } | ConvertTo-Json))
  $r = Invoke-RestMethod -Method Post -Uri "$($cfg.supabaseUrl)/auth/v1/token?grant_type=password" `
        -Headers @{ apikey = $cfg.anonKey } -ContentType 'application/json' -Body $body
  return $r.access_token
}
# ¿Supabase ya tiene las columnas de humedad y densidad? Si no (falta correr tostiones.sql), se sube sin ellas
function Test-Calidad($cfg, $token) {
  try {
    Invoke-RestMethod -Uri "$($cfg.supabaseUrl)/rest/v1/tostiones?select=$($Calidad -join ',')&limit=1" `
      -Headers @{ apikey = $cfg.anonKey; Authorization = "Bearer $token" } | Out-Null
    $script:SinCalidad = $false
  } catch {
    if ("$($_.ErrorDetails.Message)$($_.Exception.Message)" -notmatch '42703|PGRST|does not exist|400') { throw }
    if (-not $script:SinCalidad) { Write-Log 'Supabase aún no tiene humedad y densidad: corre supabase/tostiones.sql. Subo las tandas sin esos datos.' }
    $script:SinCalidad = $true
  }
}
function Send-Rows($cfg, $token, $rows) {
  Test-Calidad $cfg $token
  $base = 'id', 'archivo', 'tostado_en', 'fecha', 'lote', 'titulo', 'verde_g', 'tostado_g', 'duracion_s', 'origen', 'notas', 'curva'
  for ($i = 0; $i -lt $rows.Count; $i += 50) {
    $part = $rows[$i..([math]::Min($i + 49, $rows.Count - 1))]
    $send = {
      param($cols)
      $chunk = @($part | Select-Object ($cols + @{ n = 'ultimo_cambio_por'; e = { 'artisan-sync' } }))
      $json = ConvertTo-Json -InputObject $chunk -Depth 6 -Compress
      Invoke-RestMethod -Method Post -Uri "$($cfg.supabaseUrl)/rest/v1/tostiones?on_conflict=id" `
        -Headers @{ apikey = $cfg.anonKey; Authorization = "Bearer $token"; Prefer = 'resolution=ignore-duplicates,return=minimal' } `
        -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($json)) | Out-Null
    }
    if ($script:SinCalidad) { & $send $base } else { & $send ($base + $Calidad) }
  }
  # Humedad y densidad que trae Artisan, en tandas que ya estaban: solo se llena lo que está vacío (campo=is.null)
  if (-not $script:SinCalidad) {
    foreach ($r in $rows) {
      foreach ($k in $Calidad) {
        if ($null -eq $r.$k) { continue }
        $json = ConvertTo-Json -InputObject @{ $k = $r.$k } -Compress
        Invoke-RestMethod -Method Patch -Uri "$($cfg.supabaseUrl)/rest/v1/tostiones?id=eq.$($r.id)&$k=is.null" `
          -Headers @{ apikey = $cfg.anonKey; Authorization = "Bearer $token"; Prefer = 'return=minimal' } `
          -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($json)) | Out-Null
      }
    }
  }
  # Tandas que ya estaban en la app sin curva: solo se les llena la curva, nada más (curva=is.null)
  foreach ($r in $rows) {
    if (-not $r.curva) { continue }
    $json = ConvertTo-Json -InputObject @{ curva = $r.curva } -Depth 6 -Compress
    Invoke-RestMethod -Method Patch -Uri "$($cfg.supabaseUrl)/rest/v1/tostiones?id=eq.$($r.id)&curva=is.null" `
      -Headers @{ apikey = $cfg.anonKey; Authorization = "Bearer $token"; Prefer = 'return=minimal' } `
      -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($json)) | Out-Null
  }
}

# ---------- una pasada ----------
function Invoke-Sync([switch]$All, [switch]$DryRun) {
  $cfg = Read-Config
  $folders = @(Get-Folders $cfg)
  if (-not $folders.Count) { Write-Log ('No encontré la carpeta donde Artisan guarda los tuestes. Agrégala en "carpetas" dentro de ' + $CfgPath); return }

  $state = @{}
  if ((Test-Path $StatePath) -and -not $All) {
    (Get-Content $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $state[$_.Name] = [long]$_.Value }
  }
  $limit = (Get-Date).AddSeconds(-10)   # archivos que Artisan acaba de escribir: se esperan a la siguiente vuelta
  $files = foreach ($f in $folders) { Get-ChildItem -LiteralPath $f -Filter *.alog -File -ErrorAction SilentlyContinue }
  $pending = @($files | Where-Object { $_.LastWriteTime -lt $limit -and $state[$_.FullName] -ne $_.LastWriteTime.Ticks } | Sort-Object LastWriteTime)
  if (-not $pending.Count) { if ($DryRun -or $All) { Write-Log 'No hay tandas nuevas.' }; return }

  $rows = @(); $skipped = 0
  foreach ($f in $pending) {
    try {
      $r = Read-Alog $f
      if ($r.omitida) { $skipped++; if ($DryRun) { Write-Host ("  omitida  {0}  ({1})" -f $f.Name, $r.omitida) } }
      else { $rows += $r }
    } catch { Write-Log "No pude leer $($f.Name): $($_.Exception.Message)" }
  }

  if ($DryRun) {
    $rows | Format-Table @{n='Tanda';e={'#' + $_.lote}}, fecha, titulo, @{n='Verde (g)';e={$_.verde_g}}, @{n='Tostado (g)';e={ if ($_.tostado_g) { $_.tostado_g } else { '-' } }}, @{n='Min';e={ '{0}:{1:00}' -f [math]::Floor($_.duracion_s/60), ($_.duracion_s % 60) }}, @{n='Curva';e={ if ($_.curva) { "$($_.curva.t.Count) puntos" } else { '-' } }}, @{n='Verde %/g·L';e={ "$(if ($_.humedad_verde) { $_.humedad_verde } else { '-' }) / $(if ($_.densidad_verde) { $_.densidad_verde } else { '-' })" }}, @{n='Tostado %/g·L';e={ "$(if ($_.humedad_tostado) { $_.humedad_tostado } else { '-' }) / $(if ($_.densidad_tostado) { $_.densidad_tostado } else { '-' })" }}, origen, archivo -AutoSize | Out-String -Width 220 | Write-Host
    Write-Log ("Prueba: {0} tandas para subir, {1} omitidas (pruebas o sin descarga). No se envió nada." -f $rows.Count, $skipped)
    return
  }

  if ($rows.Count) {
    $token = Get-Token $cfg
    Send-Rows $cfg $token $rows
    Write-Log ("Subí {0} tandas a la app ({1} omitidas)." -f $rows.Count, $skipped)
  }
  foreach ($f in $pending) { $state[$f.FullName] = $f.LastWriteTime.Ticks }
  ($state | ConvertTo-Json) | Set-Content -Path $StatePath -Encoding UTF8
}

# ---------- comandos ----------
if ($Configurar) {
  $cfg = Read-Config
  Write-Host 'Usuario de Supabase para el sincronizador (créalo en Supabase > Authentication > Users).'
  $email = Read-Host ("Correo [{0}]" -f $cfg.email)
  if ($email) { $cfg.email = $email.Trim() }
  $pw = Read-Host 'Contraseña' -AsSecureString
  if ($pw.Length) { $cfg.passwordCifrada = ConvertFrom-SecureString $pw }
  $extra = Read-Host 'Carpeta de Artisan adicional (Enter para usar la que Artisan tiene configurada)'
  if ($extra) { $cfg.carpetas = @(@($cfg.carpetas) + $extra.Trim() | Where-Object { $_ } | Sort-Object -Unique) }
  Save-Config $cfg
  try { Get-Token (Read-Config) | Out-Null; Write-Log 'Configuración guardada y probada: el usuario entra bien a Supabase.' }
  catch { Write-Log "Guardé la configuración, pero no pude entrar a Supabase: $($_.Exception.Message)" }
  Write-Host ('Carpetas que voy a revisar: ' + ((Get-Folders (Read-Config)) -join ' | '))
  return
}
if ($Instalar) {
  $ps = (Get-Command powershell.exe).Source
  $arg = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Vigilar"
  $action = New-ScheduledTaskAction -Execute $ps -Argument $arg
  $trigger = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
  $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
  Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings -Description 'Sube a la app de Café del Dormilón las tandas que guarda Artisan.' -Force | Out-Null
  Start-ScheduledTask -TaskName $TaskName
  Write-Log "Tarea '$TaskName' instalada y en marcha. Se arranca sola al iniciar sesión en Windows."
  return
}
if ($Desinstalar) {
  Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
  Write-Log "Tarea '$TaskName' eliminada."
  return
}
if ($Activar -or $Desactivar -or $Estado) {
  $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
  if (-not $task) { Write-Log "La tarea '$TaskName' no está instalada. Corre primero:  .\herramientas\artisan-sync.ps1 -Instalar"; return }
  if ($Activar) {
    Enable-ScheduledTask -TaskName $TaskName | Out-Null
    if ((Get-ScheduledTask -TaskName $TaskName).State -ne 'Running') { Start-ScheduledTask -TaskName $TaskName }
    Write-Log 'Vigilante ACTIVADO: revisa Artisan cada minuto.'
  } elseif ($Desactivar) {
    Disable-ScheduledTask -TaskName $TaskName | Out-Null
    Stop-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue
    Write-Log 'Vigilante DESACTIVADO: no sube tandas hasta que corras -Activar.'
  } else {
    $st = (Get-ScheduledTask -TaskName $TaskName).State
    Write-Host $(if ($st -eq 'Disabled') { 'Vigilante DESACTIVADO.' } elseif ($st -eq 'Running') { 'Vigilante ACTIVO (corriendo).' } else { "Vigilante habilitado pero detenido (estado: $st). Usa -Activar." })
  }
  return
}
if ($Vigilar) {
  Write-Log 'Vigilando las tandas de Artisan (cada minuto).'
  while ($true) {
    try { Invoke-Sync } catch { Write-Log "Error: $($_.Exception.Message)" }
    Start-Sleep -Seconds 60
  }
}
Invoke-Sync -All:$Todo -DryRun:$Prueba
