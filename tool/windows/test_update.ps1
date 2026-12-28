# Essai réel de la mise à jour : installe une ancienne version dans un dossier
# avec espace et accent, crée un profil fictif, lance l'app et regarde ce que
# la mise à jour a vraiment laissé sur le disque.
#   -From v47        : version de départ (zip de la Release)
#   -FromZip x.zip   : ou un zip local (build à tester)
#   -Expect 53       : numéro attendu à la fin
#   -Lock            : bloque un fichier ; la version de départ doit rester intacte
param(
  [string]$From,
  [string]$FromZip,
  [Parameter(Mandatory)][int]$Expect,
  [switch]$ClickUpdate,
  [switch]$Lock,
  [int]$TimeoutSec = 240,
  [string]$Out = 'resultat'
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\commun.ps1"

$root = Join-Path $env:USERPROFILE 'Documents\Télé de papa'
$app = Join-Path $root 'LemaireTV'
$exe = Join-Path $app 'LemaireTV.exe'
$log = Join-Path $env:TEMP 'LemaireTV-maj.log'

if (-not $FromZip) { $FromZip = Get-Pack $From }
Expand-Archive $FromZip $root -Force
$start = Build-Of $exe
Write-Host "Départ : version $start"

New-FakeProfile $exe
# L'amorçage a pu commencer une mise à jour : on repart de la version de départ.
Remove-Item $app -Recurse -Force
Expand-Archive $FromZip $root -Force
Remove-Item $log -ErrorAction SilentlyContinue

if ($Lock) {
  $held = [IO.File]::Open((Join-Path $app 'connectivity_plus_plugin.dll'), 'Open', 'Read', 'Read')
  $before = Get-ChildItem $app -Recurse -File | Get-FileHash
  $TimeoutSec = 45
}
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
if (-not $Lock) {
  # Une prochaine version pourra changer n'importe quel fichier : tous doivent
  # pouvoir être renommés pendant que l'app tourne.
  $stuck = @(Get-ChildItem $app -Recurse -File | ForEach-Object {
    try { Rename-Item $_.FullName "$($_.Name).essai"; Rename-Item "$($_.FullName).essai" $_.Name } catch { $_.TargetObject; Write-Host "Non renommable : $_" }
  })
}
Stop-App
$end = Build-Of $exe
$kept = Test-FakeProfile
if (Test-Path $log) { Copy-Item $log $Out; Get-Content $log }
$left = @(Get-ChildItem $app -Recurse -File | Where-Object Name -Match '\.(old|nouveau)$')

$r = [ordered]@{
  depart = $start; attendu = $Expect; arrivee = $end
  fermee_s = $exited; relancee_s = $relaunched; encore_ouverte = $running
  profil_garde = $kept; restes = $left.Count
}
$r | ConvertTo-Json | Tee-Object (Join-Path $Out 'resultat.json')
$line = "| $start | $end | $Expect | $relaunched | $($r.profil_garde) |"
"| Départ | Arrivée | Attendu | Relancée (s) | Profil gardé |`n|---|---|---|---|---|`n$line" | Out-File $env:GITHUB_STEP_SUMMARY -Append
if ($Lock) {
  $held.Close()
  $after = Get-ChildItem $app -Recurse -File | Get-FileHash
  $diff = Compare-Object $before $after -Property Path, Hash
  $diff | Format-Table | Out-String | Write-Host
  if ($diff -or $end -ne $start -or -not $running -or -not $kept) { exit 1 }
  exit 0
}
if ($end -ne $Expect -or -not $relaunched -or -not $running -or -not $r.profil_garde) { exit 1 }
