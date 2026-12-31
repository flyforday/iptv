# Fabrique LemaireTV-Installer.exe à partir du dossier préparé par emballer.ps1.
param([string]$Sortie = '.')
$ErrorActionPreference = 'Stop'
$source = (Resolve-Path 'build/windows/x64/runner/LemaireTV').Path
$Sortie = (Resolve-Path $Sortie).Path
if ((Get-Item "$source\LemaireTV.exe").VersionInfo.ProductVersion -notmatch '\+(\d+)') { throw 'Numéro de version illisible' }
$build = $Matches[1]
$iscc = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
if (-not (Test-Path $iscc)) { choco install innosetup -y --no-progress }
& $iscc /Qp "/DBuild=$build" "/DSource=$source" "/DSortie=$Sortie" "$PSScriptRoot\installateur.iss"
if ($LASTEXITCODE) { throw 'Installateur non fabriqué' }
