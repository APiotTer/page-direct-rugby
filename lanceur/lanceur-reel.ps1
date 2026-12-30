param([switch]$Installer)
# Lanceur Reel TRACE : surveille les fichiers reel_*.json et lance Claude Code dans ce dossier.
$Projet = $PSScriptRoot
$Log = Join-Path $Projet 'lanceur-reel.log'
function Log($m){ Add-Content -LiteralPath $Log -Value ("{0:dd/MM HH:mm:ss}  {1}" -f (Get-Date),$m) -Encoding UTF8 }

if($Installer){
  $lnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'Lanceur Reel TRACE.lnk'
  $ws = New-Object -ComObject WScript.Shell
  $s = $ws.CreateShortcut($lnk)
  $s.TargetPath = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
  $s.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`""
  $s.WorkingDirectory = $Projet
  $s.Save()
  Start-Process $s.TargetPath -ArgumentList $s.Arguments -WindowStyle Hidden
  Add-Type -AssemblyName PresentationFramework
  $msg = "Lanceur installé. Il démarre maintenant et à chaque ouverture de Windows.`n`nDossier du projet :`n$Projet"
  if(-not (Get-Command claude -ErrorAction SilentlyContinue)){
    $msg += "`n`nATTENTION : la commande 'claude' est introuvable sur ce PC. Installe Claude Code en ligne de commande (voir LISEZMOI), puis relance INSTALLER.bat."
  }
  [System.Windows.MessageBox]::Show($msg,'Lanceur Reel TRACE') | Out-Null
  exit
}

# Une seule copie du lanceur à la fois
$mtx = New-Object System.Threading.Mutex($false,'Global\LanceurReelTRACE')
if(-not $mtx.WaitOne(0)){ exit }

$Inbox = Join-Path $Projet 'matchs'
New-Item -ItemType Directory -Force -Path $Inbox | Out-Null
$dl = (New-Object -ComObject Shell.Application).NameSpace('shell:Downloads').Self.Path
function Get-Watch {
  $w = @($dl)
  if($env:OneDrive){ $od = Join-Path $env:OneDrive 'Reels TRACE'; if(Test-Path -LiteralPath $od){ $w += $od } }
  foreach($d in [System.IO.DriveInfo]::GetDrives()){
    if(-not $d.IsReady){ continue }
    foreach($n in 'Mon Drive','My Drive'){
      $p = Join-Path $d.RootDirectory.FullName ($n + '\Reels TRACE')
      if(Test-Path -LiteralPath $p){ $w += $p }
    }
  }
  return $w
}
Log ("Démarrage. Surveillance : " + ((Get-Watch) -join ' | '))

while($true){
  foreach($w in (Get-Watch)){
    Get-ChildItem -LiteralPath $w -Filter 'reel_*.json' -File -ErrorAction SilentlyContinue |
      Where-Object { $_.LastWriteTime -lt (Get-Date).AddSeconds(-2) } | ForEach-Object {
        try{
          $dest = Join-Path $Inbox $_.Name
          if(Test-Path -LiteralPath $dest){ $dest = Join-Path $Inbox ("{0}_{1:HHmmss}.json" -f $_.BaseName,(Get-Date)) }
          Move-Item -LiteralPath $_.FullName -Destination $dest -ErrorAction Stop
          $rel = 'matchs\' + (Split-Path $dest -Leaf)
          $tpl = Join-Path $Projet 'prompt-reel.txt'
          if(Test-Path -LiteralPath $tpl){ $prompt = Get-Content -Raw -Encoding UTF8 -LiteralPath $tpl }
          else { $prompt = "Nouveau match à monter : le fichier {FICHIER} (dans ce dossier). Étape 1 : écris le script voix off avec le skill script-au-fil-du-match et enregistre-le dans matchs\{NOM}_script.txt. Étape 2 : lance la génération du réel et la story en suivant bien le skill associé, avec ce script pour la voix." }
          $prompt = $prompt.Replace('{FICHIER}',$rel).Replace('{NOM}',[IO.Path]::GetFileNameWithoutExtension($dest))
          $pf = Join-Path $env:TEMP ("reel_prompt_{0:yyyyMMdd_HHmmss}.txt" -f (Get-Date))
          Set-Content -LiteralPath $pf -Value $prompt -Encoding UTF8
          $cl = (Get-Command claude -ErrorAction SilentlyContinue).Source
          if(-not $cl){ $c2 = Join-Path $env:USERPROFILE '.local\bin\claude.exe'; if(Test-Path -LiteralPath $c2){ $cl = $c2 } }
          if(-not $cl){ Log "Erreur : Claude Code (commande claude) introuvable sur ce PC"; return }
          $p = $Projet -replace "'","''"; $clq = $cl -replace "'","''"
          $cmd = "chcp 65001 > `$null; [Console]::OutputEncoding=[Text.Encoding]::UTF8; `$Host.UI.RawUI.WindowTitle='Reel TRACE'; Set-Location -LiteralPath '$p'; & '$clq' (Get-Content -Raw -Encoding UTF8 -LiteralPath '$pf')"
          $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($cmd))
          Start-Process powershell -ArgumentList "-NoExit -NoProfile -ExecutionPolicy Bypass -EncodedCommand $enc"
          Log "Reel lancé : $rel"
        } catch { Log ("Erreur : " + $_.Exception.Message) }
      }
  }
  Start-Sleep -Seconds 3
}
