# Essais de la revue : la vraie app, un vrai Windows, un faux GitHub local.
# Profil fictif seulement. Rien n'est publié.
param([string]$Pr1, [string]$Pr60, [string]$V53, [string]$Groupe)
$ErrorActionPreference = 'Stop'
$Out = 'resultat'
. "$PSScriptRoot\..\windows\commun.ps1"
$work = 'C:\revue'; New-Item -ItemType Directory -Force $work | Out-Null
$root = Join-Path $env:USERPROFILE 'Documents\Télé de papa'
$app = Join-Path $root 'LemaireTV'; $exe = Join-Path $app 'LemaireTV.exe'
$log = Join-Path $env:TEMP 'LemaireTV-maj.log'
$data = Join-Path $env:APPDATA 'Lemaire'

function Unpack([string]$zip, [string]$to) { Remove-Item $to -Recurse -Force -ErrorAction SilentlyContinue; Expand-Archive $zip $to -Force }
function Hashes([string]$dir) {
  $h = @{}
  Get-ChildItem $dir -Recurse -File | ForEach-Object { $h[$_.FullName.Substring($dir.Length + 1)] = (Get-FileHash $_.FullName).Hash }
  $h
}
Unpack $Pr1 "$work\pr1"; Unpack $Pr60 "$work\pr60"; Unpack $V53 "$work\v53"
# Cible des essais bloqués : la v53 avec une police d'icônes différente,
# comme une version qui ajoute une icône.
Copy-Item "$work\v53" "$work\cible" -Recurse
$otf = "$work\cible\LemaireTV\data\flutter_assets\fonts\MaterialIcons-Regular.otf"
[IO.File]::WriteAllBytes($otf, [IO.File]::ReadAllBytes($otf) + [byte]0)
Compress-Archive "$work\cible\LemaireTV" "$work\cible.zip" -Force
$H = @{ pr1 = Hashes "$work\pr1\LemaireTV"; pr60 = Hashes "$work\pr60\LemaireTV"; v53 = Hashes "$work\v53\LemaireTV"; cible = Hashes "$work\cible\LemaireTV" }
$Z = @{ pr1 = $Pr1; pr60 = $Pr60; v53 = $V53; cible = "$work\cible.zip" }

# Certificat local : l'app croit parler à api.github.com.
$ssl = 'C:\Program Files\Git\usr\bin\openssl.exe'
& $ssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj '/CN=api.github.com' -addext 'subjectAltName=DNS:api.github.com' -keyout "$work\k.pem" -out "$work\c.pem" 2>$null
Import-Certificate "$work\c.pem" -CertStoreLocation Cert:\LocalMachine\Root | Out-Null
Add-Content C:\Windows\System32\drivers\etc\hosts "`n127.0.0.1 api.github.com"
ipconfig /flushdns | Out-Null

# Profil fictif créé une fois (serveur éteint), puis remis avant chaque essai.
Unpack $Pr1 $root
New-FakeProfile $exe
Copy-Item $data "$work\profil" -Recurse

$script:srv = $null
function Serve([string]$zip, [string]$mode, [double]$sec) {
  if ($script:srv) { Stop-Process -Id $script:srv.Id -Force -ErrorAction SilentlyContinue; Start-Sleep 1 }
  $s = $sec.ToString([Globalization.CultureInfo]::InvariantCulture)
  $script:srv = Start-Process python -ArgumentList "$PSScriptRoot\serveur.py", "$work\c.pem", "$work\k.pem", $zip, 'v60', $mode, $s -PassThru -NoNewWindow -RedirectStandardOutput "$work\srv.txt" -RedirectStandardError "$work\srv.err"
  Start-Sleep 3
}
function State([string]$from, [string]$to) {
  $now = Hashes $app
  $a = $H[$from]; $b = $H[$to]
  $rest = @($now.Keys | Where-Object { $_ -match '\.(old\d*|nouveau)$' })
  $names = @($a.Keys) + @($b.Keys) | Sort-Object -Unique
  $dA = @($names | Where-Object { $now[$_] -ne $a[$_] }); $dB = @($names | Where-Object { $now[$_] -ne $b[$_] })
  $miss = @($a.Keys | Where-Object { -not $now.ContainsKey($_) })
  $s = if (-not $dB) { 'NOUVELLE VERSION COMPLETE' } elseif (-not $dA) { 'ANCIENNE VERSION INTACTE' } else { "MELANGE (manquants: $($miss -join ', ') ; differents de l'ancienne: $($dA -join ', '))" }
  "$s ; restes=$($rest.Count)"
}
function Essai([string]$name, [string]$from, [string]$to, [string]$mode = 'ok', [double]$sec = 0, [string]$lock, [int]$launches = 1, [double[]]$also = @(), [int]$wait = 35, [switch]$Heal) {
  Write-Host "`n===== $name"
  Stop-App
  Remove-Item $data -Recurse -Force -ErrorAction SilentlyContinue; Copy-Item "$work\profil" $data -Recurse
  Remove-Item $log, "$env:TEMP\LemaireTV-maj.zip", "$env:TEMP\LemaireTV-maj" -Recurse -Force -ErrorAction SilentlyContinue
  Unpack $Z[$from] $root
  Serve $Z[$to] $mode $sec
  $held = $null
  if ($lock) { $held = [IO.File]::Open((Join-Path $app $lock), 'Open', 'Read', 'Read'); Write-Host "bloque : $lock" }
  for ($i = 1; $i -le $launches; $i++) {
    if ($i -gt 1) { Stop-App }
    Write-Host "lancement $i a $(Get-Date -Format HH:mm:ss.fff)"
    $null = Start-Process $exe -PassThru
    foreach ($d in $also) { Start-Sleep -Milliseconds ($d * 1000); $null = Start-Process $exe -PassThru; Write-Host "2e fenetre a $(Get-Date -Format HH:mm:ss.fff)" }
    Start-Sleep $wait
  }
  $open = (App-Procs).Count
  Stop-App
  $r = "[$name] version=$(if (Test-Path $exe) { Build-Of $exe } else { 'EXE ABSENT' }) ; fenetres=$open ; profil=$(Test-FakeProfile) ; $(State $from $to)"
  if (Test-Path $log) { Get-Content $log -Encoding utf8 | ForEach-Object { "   $_".Substring(0, [Math]::Min(230, "   $_".Length)) } | Write-Host }
  Get-Content "$work\srv.txt" -ErrorAction SilentlyContinue | ForEach-Object { "   serveur $_" } | Write-Host
  if ($held) { $held.Close() }
  if ($Heal) {
    $null = Start-Process $exe -PassThru; Start-Sleep $wait
    $r += " || fichier libere puis relance : fenetres=$((App-Procs).Count) ; "; Stop-App; $r += State $from $to
  }
  Write-Host "BILAN $r"
  $script:all += $r
}
$script:all = @()
$diff = @($H.cible.Keys | Where-Object { $H.pr1[$_] -and $H.pr1[$_] -ne $H.cible[$_] } | Sort-Object)
Write-Host "Fichiers changes : $($diff -join ', ')"
$last = @($diff | Where-Object { $_ -like '*.dll' })[-1]

switch ($Groupe) {
  'normal' {
    Essai '1 v53 vers PR, ancien programme de maj' v53 pr60
    Essai '2 PR vers PR, puis nettoyage' pr1 pr60
    Essai '3 zip abime' pr1 pr60 -mode abime
    Essai '4 telechargement coupe' pr1 pr60 -mode coupe
  }
  'bloque' { Essai '5 fichier bloque, trois lancements' pr1 cible -lock $last -launches 3 -wait 16 }
  'dix-secondes' {
    foreach ($s in 2.5, 3.25, 4, 4.75, 5.5) { Essai "6 fichier bloque vers 10 s (telechargement $s s)" pr1 cible -sec $s -lock $last -wait 22 -Heal }
  }
  'deux-fenetres' {
    Essai '7 deux fenetres ensemble' pr1 cible -also 0
    Essai '8 deux fenetres a 1 s' pr1 cible -also 1
    Essai '9 deux fenetres a 1 s, telechargement 6 s' pr1 cible -sec 6 -also 1 -wait 45
  }
}
Stop-Process -Id $script:srv.Id -Force
Write-Host "`n######## RESUME"
$script:all | ForEach-Object { Write-Host $_ }
