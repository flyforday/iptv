# Essai réel de la réinstallation à la main : une ancienne version avec un
# profil fictif, son dossier supprimé, puis la nouvelle extraite ailleurs.
param([Parameter(Mandatory)][string]$From, [Parameter(Mandatory)][string]$ToZip, [string]$Out = 'resultat')
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\commun.ps1"
$old = Join-Path $env:USERPROFILE 'Downloads\LemaireTV-Windows'
$new = Join-Path $env:USERPROFILE 'Documents\LemaireTV-Windows'
Expand-Archive (Get-Pack $From) $old -Force
New-FakeProfile (Join-Path $old 'LemaireTV\LemaireTV.exe')
Remove-Item $old -Recurse -Force
Expand-Archive $ToZip $new -Force
$exe = Join-Path $new 'LemaireTV\LemaireTV.exe'
$null = Start-Process $exe -PassThru
Start-Sleep 20
Shot 'reinstallation'
# Une version plus ancienne que la Release a pu se mettre à jour et se relancer.
$alive = (App-Procs).Count -gt 0
Stop-App
$kept = Test-FakeProfile
Write-Host "De $From à $(Build-Of $exe) : ouverte=$alive, profil gardé=$kept"
if (-not $alive -or -not $kept) { exit 1 }
