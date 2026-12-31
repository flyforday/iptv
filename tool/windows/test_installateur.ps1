# Essai réel de l'installateur, comme chez quelqu'un qui double-clique dessus :
# une ancienne copie dézippée est ouverte, avec son icône sur le bureau et un
# profil fictif. Aucun paramètre n'est passé à l'installateur.
#   -Expect : dernière Release, vers laquelle l'app installée doit se mettre à jour
param(
  [Parameter(Mandatory)][string]$Setup,
  [Parameter(Mandatory)][string]$From,
  [Parameter(Mandatory)][int]$Expect,
  [string]$Out = 'resultat'
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\commun.ps1"
$app = Join-Path $env:LOCALAPPDATA 'Programs\LemaireTV'
$exe = Join-Path $app 'LemaireTV.exe'
$desktop = [Environment]::GetFolderPath('Desktop')
$pinned = Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'
$ws = New-Object -ComObject WScript.Shell
$script:ko = 0
function Check([string]$what, $ok) {
  Write-Host "$(if ($ok) { 'OK   ' } else { 'ECHEC' }) $what"
  if (-not $ok) { $script:ko++ }
}
function New-Link([string]$path, [string]$target) {
  $l = $ws.CreateShortcut($path); $l.TargetPath = $target; $l.Save()
}
function Target([string]$path) { $ws.CreateShortcut($path).TargetPath }
function Install {
  $p = Start-Process $Setup -PassThru
  Start-Sleep 2
  Shot 'installation'
  if (-not $p.WaitForExit(120000)) { Shot 'bloque'; $p.Kill(); throw "L'installateur attend une réponse" }
  Check "installateur terminé sans clic (code $($p.ExitCode))" ($p.ExitCode -eq 0)
}
function From-App { @(App-Procs | Where-Object Path -eq $exe) }

# Ancienne copie, dans un dossier avec espace et accent.
$old = Join-Path $env:USERPROFILE 'Downloads\Télé de papa'
Expand-Archive (Get-Pack $From) $old -Force
$oldExe = Join-Path $old 'LemaireTV\LemaireTV.exe'
New-FakeProfile $oldExe
New-Link "$desktop\LemaireTV - Raccourci.lnk" $oldExe
New-Link "$desktop\Bloc-notes.lnk" "$env:WINDIR\notepad.exe"
New-Item -ItemType Directory -Force $pinned | Out-Null
New-Link "$pinned\LemaireTV.lnk" $oldExe
$null = Start-Process $oldExe -PassThru
Start-Sleep 1

Install
Start-Sleep 3
Check 'app ouverte depuis le nouveau dossier' ((From-App).Count -eq 1)
Check 'ancienne copie fermée' ((App-Procs).Count -eq (From-App).Count)
Check 'icône du bureau' ((Target "$desktop\Lemaire TV.lnk") -eq $exe)
Check "ancienne icône remplacée" (-not (Test-Path "$desktop\LemaireTV - Raccourci.lnk"))
Check 'autre icône intacte' (Test-Path "$desktop\Bloc-notes.lnk")
Check 'barre des tâches redirigée' ((Target "$pinned\LemaireTV.lnk") -eq $exe)
Check 'ancien dossier intact' (Test-Path $oldExe)

# L'app installée se met à jour toute seule vers la dernière Release.
for ($i = 0; $i -lt 180 -and (Build-Of $exe) -ne $Expect; $i++) { Start-Sleep 1 }
Start-Sleep 20
Shot 'apres-maj'
Check "mise à jour automatique : version $(Build-Of $exe), attendu $Expect" ((Build-Of $exe) -eq $Expect)
Check 'app relancée' ((From-App).Count -eq 1)
Stop-App
Check 'profil gardé après installation et mise à jour' (Test-FakeProfile)

# Réparation : app abîmée, on relance l'installateur.
Remove-Item (Join-Path $app 'flutter_windows.dll')
Install
Start-Sleep 5
Check 'réparée et ouverte' ((From-App).Count -eq 1)

# Désinstallation, app ouverte.
$u = Start-Process (Join-Path $app 'unins000.exe') '/VERYSILENT' -PassThru
$null = $u.WaitForExit(60000)
Start-Sleep 5
if (Test-Path $app) { Get-ChildItem $app -Recurse | ForEach-Object FullName }
Check 'dossier supprimé' (-not (Test-Path $app))
Check 'icône supprimée' (-not (Test-Path "$desktop\Lemaire TV.lnk"))
Check 'profil gardé après désinstallation' (Test-FakeProfile)
if ($script:ko) { Write-Host "$($script:ko) échec(s)"; exit 1 }
