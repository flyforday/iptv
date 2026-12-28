# Outils partagés par les essais Windows (à charger avec « . commun.ps1 »).
New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path
$db = Join-Path $env:APPDATA 'Lemaire\Lemaire TV\another-iptv-player.sqlite'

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

function Get-Pack([string]$tag) {
  $f = Join-Path $env:RUNNER_TEMP "$tag.zip"
  Invoke-WebRequest "https://github.com/flyforday/iptv/releases/download/$tag/LemaireTV-Windows.zip" -OutFile $f
  $f
}
# Profil fictif (aucun vrai code), écrit dans la base créée par l'app.
function New-FakeProfile([string]$exe) {
  $null = Start-Process $exe -PassThru
  for ($i = 0; $i -lt 60 -and -not (Test-Path $db); $i++) { Start-Sleep -Milliseconds 500 }
  Start-Sleep -Milliseconds 1500
  Stop-App
  python "$PSScriptRoot\profil_fictif.py" ajouter $db
  if ($LASTEXITCODE) { throw 'Profil fictif non créé' }
}
function Test-FakeProfile { ((python "$PSScriptRoot\profil_fictif.py" lire $db) -join '') -eq 'garde' }
