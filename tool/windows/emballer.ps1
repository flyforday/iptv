# Dossier prêt à l'emploi : on dézippe et on lance LemaireTV.exe.
param([string]$Zip = 'LemaireTV-Windows.zip')
$ErrorActionPreference = 'Stop'
$runner = 'build/windows/x64/runner'
Remove-Item "$runner/LemaireTV" -Recurse -Force -ErrorAction SilentlyContinue
Copy-Item "$runner/Release" "$runner/LemaireTV" -Recurse

# Bibliothèques Visual C++ jointes : absentes d'un Windows tout neuf, elles
# empêcheraient l'app de démarrer.
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath
$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory | Select-Object -Last 1
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
  Copy-Item (Join-Path $crt.FullName $dll) "$runner/LemaireTV"
}
foreach ($f in 'LemaireTV.exe', 'flutter_windows.dll', 'libmpv-2.dll', 'sqlite3.dll', 'data/app.so', 'data/icudtl.dat') {
  if (-not (Test-Path "$runner/LemaireTV/$f")) { throw "Fichier manquant : $f" }
}
Compress-Archive -Path "$runner/LemaireTV" -DestinationPath $Zip -Force
