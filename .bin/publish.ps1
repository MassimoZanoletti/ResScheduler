# Pubblica la build di produzione (dist\ResScheduler\browser, creata da production.bat) sul sito remoto via FTP/FTPS.
# Credenziali e destinazione in .bin\publish.config (escluso da git, modello in publish.config.example).
# Carica e sovrascrive soltanto: non cancella mai nulla sul server.

$ErrorActionPreference = 'Stop'
$root      = Split-Path -Parent $PSScriptRoot
$distDir   = Join-Path $root 'dist\ResScheduler\browser'
$cfgFile   = Join-Path $PSScriptRoot 'publish.config'
$curl      = Join-Path $env:SystemRoot 'System32\curl.exe'

if (-not (Test-Path $cfgFile))
{
   Write-Host "Manca $cfgFile : copia publish.config.example in publish.config e inserisci le credenziali." -ForegroundColor Red
   exit 1
}
if (-not (Test-Path (Join-Path $distDir 'index.html')))
{
   Write-Host "Build non trovata in $distDir : esegui prima .bin\production.bat" -ForegroundColor Red
   exit 1
}
if (-not (Test-Path $curl))
{
   $curl = 'curl.exe'
}

# Lettura configurazione (righe CHIAVE=valore, # per i commenti)
$cfg = @{}
foreach ($line in Get-Content $cfgFile)
{
   $t = $line.Trim()
   if (($t -eq '') -or $t.StartsWith('#'))
   {
      continue
   }
   $i = $t.IndexOf('=')
   if ($i -gt 0)
   {
      $cfg[$t.Substring(0, $i).Trim()] = $t.Substring($i + 1).Trim()
   }
}
foreach ($k in 'HOST', 'USER', 'PASSWORD', 'REMOTE_DIR')
{
   if (-not $cfg[$k])
   {
      Write-Host "In publish.config manca il valore di $k" -ForegroundColor Red
      exit 1
   }
}
$useTls    = ($cfg['TLS'] -ne 'no')
$remoteDir = '/' + $cfg['REMOTE_DIR'].Trim('/')
$baseUrl   = "ftp://$($cfg['HOST'])$remoteDir"

# Ordine di caricamento: prima i file con hash nel nome, assets ecc., per ultimi index.html e i file del
# service worker, così chi apre l'app durante la pubblicazione non trova riferimenti a file non ancora caricati
$ultimi = @('index.html', 'ngsw.json', 'ngsw-worker.js', 'safety-worker.js', 'worker-basic.min.js')
$files  = Get-ChildItem -Path $distDir -Recurse -File |
          Sort-Object @{ Expression = { $ultimi.IndexOf($_.Name) } }, FullName

# Config temporanea di curl: credenziali e coppie file/URL (niente password sulla riga di comando,
# e una sola connessione riusata per tutti i file)
function CurlQuote ([string] $s)
{
   return '"' + $s.Replace('\', '\\').Replace('"', '\"') + '"'
}
$tmpCfg = Join-Path $env:TEMP ("yessched-publish-" + [guid]::NewGuid().ToString('N') + '.cfg')
$righe  = @()
$righe += 'user = ' + (CurlQuote ($cfg['USER'] + ':' + $cfg['PASSWORD']))
foreach ($f in $files)
{
   $rel  = $f.FullName.Substring($distDir.Length + 1).Replace('\', '/')
   $url  = $baseUrl + '/' + ((($rel -split '/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/')
   $righe += 'upload-file = ' + (CurlQuote $f.FullName)
   $righe += 'url = ' + (CurlQuote $url)
}
Set-Content -Path $tmpCfg -Value $righe -Encoding ASCII

# niente barra di avanzamento (una per file, centinaia di righe): una riga per file caricato, col percorso remoto
$curlArgs = @('--config', $tmpCfg, '--ftp-create-dirs', '--fail', '--silent', '--show-error',
              '--write-out', "  %{url.path}\n")
if ($useTls)
{
   $curlArgs += '--ssl-reqd'
}

Write-Host "Pubblicazione di $($files.Count) file da $distDir"
Write-Host "verso $($cfg['HOST'])$remoteDir $(if ($useTls) { '(FTPS)' } else { '(FTP non cifrato)' })"
try
{
   & $curl @curlArgs
   $rc = $LASTEXITCODE
}
finally
{
   Remove-Item $tmpCfg -Force -ErrorAction SilentlyContinue
}

if ($rc -ne 0)
{
   Write-Host "ERRORE: pubblicazione non riuscita (codice curl $rc)" -ForegroundColor Red
   if (($rc -eq 7) -or ($rc -eq 28))
   {
      Write-Host "Server FTP non raggiungibile: se c'e' una VPN attiva (es. NordVPN) spegnila e riprova." -ForegroundColor Yellow
   }
   exit $rc
}
Write-Host "Pubblicazione completata." -ForegroundColor Green
