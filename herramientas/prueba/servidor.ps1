# Servidor local sencillo (sin instalar nada). Sirve la raíz del repo en http://localhost:8080
# Uso:  powershell -ExecutionPolicy Bypass -File herramientas\prueba\servidor.ps1
# Con  ?mock  en la dirección (ej. /tostar/?mock) cambia supabase-js por el Supabase falso.
param([int]$Puerto = 8080)
$raiz = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$tipos = @{ '.html'='text/html; charset=utf-8'; '.js'='text/javascript; charset=utf-8'; '.css'='text/css; charset=utf-8';
  '.json'='application/json'; '.png'='image/png'; '.jpg'='image/jpeg'; '.svg'='image/svg+xml'; '.md'='text/plain; charset=utf-8'; '.webmanifest'='application/manifest+json' }
$h = New-Object System.Net.HttpListener
$h.Prefixes.Add("http://localhost:$Puerto/")
$h.Start()
Write-Host "Sirviendo $raiz en http://localhost:$Puerto/  (Ctrl+C para parar)"
while ($h.IsListening) {
  $c = $h.GetContext()
  try {
    $ruta = [Uri]::UnescapeDataString($c.Request.Url.AbsolutePath).TrimStart('/')
    $f = Join-Path $raiz $ruta
    if (Test-Path $f -PathType Container) { $f = Join-Path $f 'index.html' }
    $full = [System.IO.Path]::GetFullPath($f)
    if (-not $full.StartsWith($raiz) -or -not (Test-Path $full -PathType Leaf)) { $c.Response.StatusCode = 404; $c.Response.Close(); continue }
    $ext = [System.IO.Path]::GetExtension($full).ToLower()
    $c.Response.ContentType = $(if ($tipos[$ext]) { $tipos[$ext] } else { 'application/octet-stream' })
    $bytes = [System.IO.File]::ReadAllBytes($full)
    if ($ext -eq '.html' -and $c.Request.Url.Query -match 'mock') {
      $t = [Text.Encoding]::UTF8.GetString($bytes) -replace 'https://cdn\.jsdelivr\.net/npm/@supabase/supabase-js@2/dist/umd/supabase\.js', '/herramientas/prueba/mock-supabase.js'
      $bytes = [Text.Encoding]::UTF8.GetBytes($t)
    }
    $c.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $c.Response.Close()
  } catch { try { $c.Response.Abort() } catch {} }
}
