# Troisieme copie des sauvegardes, hors Hetzner : ce PC tire la derniere sauvegarde.
# La base est chiffree pour le compte Windows (DPAPI) et n'est jamais ecrite en clair.
#   Copie (tache planifiee "DZMarket copie sauvegarde") : .\copie-pc.ps1
#   Relire une copie : .\copie-pc.ps1 -Restore <fichier.dpapi> -Out <fichier.dump>
param(
  [string]$Restore,
  [string]$Out,
  [string]$Dest = 'C:\dzm-backups',
  [string]$Key = 'C:\dzm-deploy\dzmarket_hetzner',
  [string]$Server = 'root@91.107.239.5',
  [int]$Keep = 14
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Security
$scope = [Security.Cryptography.DataProtectionScope]::CurrentUser

function Get-Sha256([byte[]]$Bytes) {
  $sha = [Security.Cryptography.SHA256]::Create()
  ([BitConverter]::ToString($sha.ComputeHash($Bytes)) -replace '-').ToLower()
}
function Unprotect-Copy([string]$Path) {
  , [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($Path), $null, $scope)
}

if ($Restore) {
  if (-not $Out) { throw 'Preciser -Out' }
  [IO.File]::WriteAllBytes($Out, (Unprotect-Copy $Restore))
  Write-Output "Ecrit : $Out (contient des donnees personnelles, a supprimer apres usage)"
  exit 0
}

# -n: under the Windows scheduler, ssh waits forever on an open standard input.
$ssh = @('-n', '-o', 'BatchMode=yes', '-o', 'IdentitiesOnly=yes', '-o', 'ConnectTimeout=20',
  '-o', 'ServerAliveInterval=10', '-o', 'ServerAliveCountMax=3', '-i', $Key, $Server)
$log = Join-Path $Dest 'copie.log'
New-Item -ItemType Directory -Force $Dest | Out-Null

try {
  $line = & ssh @ssh 'f=$(ls -1t /opt/supabase/backups/daily/postgres-*.dump | head -1); sha256sum $f'
  if ($LASTEXITCODE -ne 0 -or $line -notmatch '^([0-9a-f]{64})\s+(/opt/supabase/backups/daily/(postgres-[0-9-]+\.dump))$') {
    throw 'sauvegarde introuvable sur le serveur'
  }
  $hash, $remote, $name = $Matches[1], $Matches[2], $Matches[3]
  $target = Join-Path $Dest "$name.dpapi"
  if (-not (Test-Path $target)) {
    $bytes = [Convert]::FromBase64String((& ssh @ssh "base64 -w0 $remote"))
    if ((Get-Sha256 $bytes) -ne $hash) { throw "copie incomplete de $name" }
    [IO.File]::WriteAllBytes("$target.part", [Security.Cryptography.ProtectedData]::Protect($bytes, $null, $scope))
    if ((Get-Sha256 (Unprotect-Copy "$target.part")) -ne $hash) { throw "copie illisible de $name" }
    Move-Item "$target.part" $target
  }
  Get-ChildItem $Dest -Filter 'postgres-*.dump.dpapi' | Sort-Object Name -Descending |
    Select-Object -Skip $Keep | Remove-Item

  # Listing and profile photos (public files), once a week. Shipping labels stay on the servers.
  $photos = Join-Path $Dest 'photos.tar'
  if (-not (Test-Path $photos) -or (Get-Item $photos).LastWriteTime -lt (Get-Date).AddDays(-7)) {
    $count = [int](& ssh @ssh 'cd /opt/supabase/backups/files && find . -type f -not -path ''*/labels/*'' | wc -l')
    # cmd: PowerShell 5.1 would rewrite a binary stream.
    $quoted = ($ssh | ForEach-Object { "`"$_`"" }) -join ' '
    cmd /c "ssh $quoted `"tar -C /opt/supabase/backups/files --exclude=labels -cf - .`" > `"$photos.part`""
    $copied = @(& tar -tf "$photos.part" | Where-Object { $_ -notmatch '/$' }).Count
    if ($count -lt 1 -or $copied -ne $count) { throw "photos incompletes : $copied sur $count" }
    Move-Item -Force "$photos.part" $photos
    (Get-Item $photos).LastWriteTime = Get-Date
  }
  Add-Content $log "$(Get-Date -Format s) ok $name photos=$((Get-Item $photos).LastWriteTime.ToString('yyyy-MM-dd'))"
}
catch {
  Add-Content $log "$(Get-Date -Format s) ECHEC $($_.Exception.Message)"
  $last = Get-ChildItem $Dest -Filter 'postgres-*.dump.dpapi' | Sort-Object LastWriteTime | Select-Object -Last 1
  if (-not $last -or $last.LastWriteTime -lt (Get-Date).AddDays(-7)) {
    (New-Object -ComObject WScript.Shell).Popup(
      "La copie des sauvegardes DZMarket sur ce PC echoue depuis plus de 7 jours. Voir $log", 120, 'DZMarket', 48) | Out-Null
  }
  exit 1
}
