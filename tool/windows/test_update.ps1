# Essai réel de la mise à jour : installe une ancienne version dans un dossier
# avec espace et accent, crée un profil fictif, lance l'app et regarde ce que
# la mise à jour a vraiment laissé sur le disque.
#   -From v47        : version de départ (zip de la Release)
#   -FromZip x.zip   : ou un zip local (build à tester)
#   -Expect 53       : numéro attendu à la fin
param(
  [string]$From,
  [string]$FromZip,
  [Parameter(Mandatory)][int]$Expect,
  [switch]$ClickUpdate,
  [int]$TimeoutSec = 240,
  [string]$Out = 'resultat'
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path

$root = Join-Path $env:USERPROFILE 'Documents\Télé de papa'
$app = Join-Path $root 'LemaireTV'
$exe = Join-Path $app 'LemaireTV.exe'
$data = Join-Path $env:APPDATA 'Lemaire\Lemaire TV'
$db = Join-Path $data 'another-iptv-player.sqlite'
$log = Join-Path $env:TEMP 'LemaireTV-maj.log'

function Build-Of([string]$path) {
  $v = (Get-Item $path).VersionInfo.ProductVersion
  if ($v -match '\+(\d+)') { [int]$Matches[1] } else { 0 }
}
function Shot([string]$name) {
  try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap $b.Width, $b.Height
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen(0, 0, 0, 0, $bmp.Size)
    $bmp.Save((Join-Path $Out "$name.png"))
  } catch { Write-Host "Capture impossible : $_" }
}
function App-Procs { @(Get-Process LemaireTV -ErrorAction SilentlyContinue) }
function Stop-App { App-Procs | Stop-Process -Force; Start-Sleep 2 }

if (-not $FromZip) {
  $FromZip = Join-Path $env:RUNNER_TEMP "$From.zip"
  Invoke-WebRequest "https://github.com/flyforday/iptv/releases/download/$From/LemaireTV-Windows.zip" -OutFile $FromZip
}
Expand-Archive $FromZip $root -Force
$start = Build-Of $exe
Write-Host "Départ : version $start"

# Profil fictif (aucun vrai code), écrit dans la base créée par l'app.
$first = Start-Process $exe -PassThru
for ($i = 0; $i -lt 60 -and -not (Test-Path $db); $i++) { Start-Sleep -Milliseconds 500 }
Start-Sleep -Milliseconds 1500
Stop-App
python "$PSScriptRoot\profil_fictif.py" ajouter $db
if ($LASTEXITCODE) { throw 'Profil fictif non créé' }
# L'amorçage a pu commencer une mise à jour : on repart de la version de départ.
Remove-Item $app -Recurse -Force
Expand-Archive $FromZip $root -Force
Remove-Item $log -ErrorAction SilentlyContinue

$p = Start-Process $exe -PassThru
$firstPid = $p.Id
$clock = [Diagnostics.Stopwatch]::StartNew()
$exited = $null; $relaunched = $null
while ($clock.Elapsed.TotalSeconds -lt $TimeoutSec) {
  Start-Sleep 1
  $t = [int]$clock.Elapsed.TotalSeconds
  if ($t -in 5, 15, 40) { Shot "t$t" }
  if ($ClickUpdate -and $t -eq 12) {
    # v43 : la boîte de dialogue attend un clic sur « Mettre à jour ».
    $ws = New-Object -ComObject WScript.Shell
    $null = $ws.AppActivate($firstPid)
    foreach ($k in '{TAB}', '{TAB}', '{ENTER}') { Start-Sleep -Milliseconds 400; $ws.SendKeys($k) }
  }
  if (-not $exited -and $p.HasExited) { $exited = $t; Write-Host "L'app s'est fermée à $t s" }
  if ($exited -and -not $relaunched -and (App-Procs | Where-Object Id -ne $firstPid)) {
    $relaunched = $t; Write-Host "L'app s'est relancée à $t s"; Start-Sleep 20; break
  }
  if ($exited -and ($t - $exited) -gt 60) { break }
}
Shot 'fin'
$running = (App-Procs).Count
Stop-App
$end = Build-Of $exe
$profile = (python "$PSScriptRoot\profil_fictif.py" lire $db) -join ''
if (Test-Path $log) { Copy-Item $log $Out; Get-Content $log }
$left = @(Get-ChildItem $app -Recurse -File | Where-Object Name -Match '\.(old|nouveau)$')

$r = [ordered]@{
  depart = $start; attendu = $Expect; arrivee = $end
  fermee_s = $exited; relancee_s = $relaunched; encore_ouverte = $running
  profil_garde = ($profile -eq 'garde'); restes = $left.Count
}
$r | ConvertTo-Json | Tee-Object (Join-Path $Out 'resultat.json')
$line = "| $start | $end | $Expect | $relaunched | $($r.profil_garde) |"
"| Départ | Arrivée | Attendu | Relancée (s) | Profil gardé |`n|---|---|---|---|---|`n$line" | Out-File $env:GITHUB_STEP_SUMMARY -Append
if ($end -ne $Expect -or -not $relaunched -or -not $running -or -not $r.profil_garde) { exit 1 }
