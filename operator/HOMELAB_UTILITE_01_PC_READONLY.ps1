# P21-STORAGE-01 - releve LECTURE SEULE sur le PC principal (compte Quentin).
# PowerShell en administrateur pour la partie Hyper-V (sinon elle est notee NON MESUREE).
# Aucune suppression, aucun compactage, aucun montage de disque virtuel, aucun demarrage.
# Ni Git, ni Docker, ni WSL ne sont lances (Git execute des filtres de depot ; les autres peuvent se reveiller).
# Seule ecriture : un nouveau rapport texte sous %LOCALAPPDATA%\P21.
$ErrorActionPreference = 'SilentlyContinue'
$dir = Join-Path $env:LOCALAPPDATA 'P21'
New-Item -ItemType Directory -Path $dir -Force | Out-Null
$out = Join-Path $dir ("p21-storage-01-{0:yyyyMMdd-HHmmss}-{1}.txt" -f (Get-Date), [guid]::NewGuid().ToString('N').Substring(0, 8))
function G($b) { [math]::Round($b / 1GB, 2) }
function DirSize($p) {
  $sum = 0L; $err = 0
  $stack = New-Object System.Collections.Stack
  $stack.Push($p)
  while ($stack.Count -gt 0) {
    $d = $stack.Pop()
    try {
      foreach ($e in (New-Object System.IO.DirectoryInfo($d)).EnumerateFileSystemInfos()) {
        if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
        if ($e.Attributes -band [IO.FileAttributes]::Directory) { $stack.Push($e.FullName) } else { $sum += $e.Length }
      }
    } catch { $err++ }
  }
  "{0} | GiB={1} | refus={2}" -f $p, (G $sum), $err
}
function Measure-IfPresent($p) { if (Test-Path -LiteralPath $p) { DirSize $p } else { "$p | absent" } }
function Children($p) {
  if (Test-Path -LiteralPath $p) {
    "-- enfants de $p"
    Get-ChildItem -LiteralPath $p -Force -Directory | Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } | ForEach-Object { "{0} | modifie={1:yyyy-MM-dd}" -f (DirSize $_.FullName), $_.LastWriteTime }
  }
}
& {
  "== volumes (a comparer au 06/12 : C: utilise 1564 GiB, libre 297,51 GiB)"
  [IO.DriveInfo]::GetDrives() | Where-Object IsReady | ForEach-Object { "{0} total={1} libre={2}" -f $_.Name, (G $_.TotalSize), (G $_.AvailableFreeSpace) }

  "== emplacements WinRust / Rustified"
  $found = foreach ($root in 'C:\', 'C:\Dev', 'C:\home', $env:USERPROFILE, 'D:\', 'E:\') {
    Get-ChildItem -LiteralPath $root -Directory -Force -Depth 2 | Where-Object { $_.Name -match 'winrust|rustified' } | Select-Object -ExpandProperty FullName
  }
  $found | Sort-Object -Unique | ForEach-Object { DirSize $_; Children $_ }

  "== Codex et Claude (tailles seules, aucun contenu lu)"
  foreach ($p in "$env:USERPROFILE\.codex", "$env:USERPROFILE\.claude", "$env:LOCALAPPDATA\Codex", "$env:LOCALAPPDATA\OpenAI") { Measure-IfPresent $p; Children $p }

  "== Dev"
  Children 'C:\Dev'; Children 'C:\Dev\worktrees'

  "== caches"
  foreach ($p in "$env:LOCALAPPDATA\NVIDIA\DXCache", "$env:LOCALAPPDATA\NVIDIA\GLCache", "$env:LOCALAPPDATA\NVIDIA Corporation", 'C:\ProgramData\NVIDIA Corporation\Downloader', 'C:\ProgramData\NVIDIA Corporation', "$env:LOCALAPPDATA\npm-cache", "$env:LOCALAPPDATA\pip\Cache", "$env:LOCALAPPDATA\uv\cache", "$env:USERPROFILE\.cargo\registry", "$env:USERPROFILE\.rustup", "$env:USERPROFILE\.gradle", "$env:USERPROFILE\.nuget\packages", "$env:LOCALAPPDATA\Temp") { Measure-IfPresent $p }

  "== disques virtuels (taille des fichiers uniquement)"
  foreach ($root in "$env:LOCALAPPDATA", "$env:USERPROFILE\wsl", 'C:\ProgramData\Microsoft\Windows', 'C:\Dev', 'C:\home', 'D:\', 'E:\') {
    Get-ChildItem -LiteralPath $root -Recurse -Force -File | Where-Object { $_.Length -gt 500MB -and @('.vhdx', '.avhdx', '.vhd', '.vmrs') -contains $_.Extension.ToLowerInvariant() } | ForEach-Object { "{0} | GiB={1} | modifie={2:yyyy-MM-dd}" -f $_.FullName, (G $_.Length), $_.LastWriteTime }
  }

  "== Hyper-V (service deja demarre uniquement)"
  $vmms = Get-Service vmms
  if ($vmms -and $vmms.Status -eq 'Running' -and (Get-Command Get-VM)) {
    $vms = @(Get-VM)
    if ($vms.Count -eq 0) { 'aucune VM visible (droits insuffisants ou aucune VM) : NON MESURE' }
    foreach ($v in $vms) {
      "VM {0} | etat={1} | memoire_assignee_GiB={2} | memoire_demarrage_GiB={3} | demarrage_auto={4} | chemin={5}" -f $v.Name, $v.State, (G $v.MemoryAssigned), (G $v.MemoryStartup), $v.AutomaticStartAction, $v.Path
      Get-VMHardDiskDrive -VMName $v.Name | ForEach-Object { $f = Get-Item -LiteralPath $_.Path; "    disque {0} | GiB={1}" -f $_.Path, $(if ($f) { G $f.Length } else { 'NON MESURE' }) }
      Get-VMSnapshot -VMName $v.Name | ForEach-Object { "    checkpoint cree={0:yyyy-MM-dd}" -f $_.CreationTime }
    }
  } else { 'service Hyper-V arrete ou module absent : NON MESURE' }

  "== alias SSH du compte (Host, HostName, ProxyJump uniquement)"
  Get-Content "$env:USERPROFILE\.ssh\config" | ForEach-Object {
    if ($_ -match '^\s*(Host|HostName|ProxyJump|LocalForward|DynamicForward)(\s+|\s*=\s*)([^#]*)') {
      $key = $Matches[1]
      $rest = $Matches[3]
      # Plafond applique aux positions d'origine, AVANT le filtre de caracteres.
      $max = @{ hostname = 1; proxyjump = 1; localforward = 2; dynamicforward = 1; host = 20 }[$key.ToLowerInvariant()]
      $values = @($rest.Trim() -split '\s+' | Select-Object -First $max | Where-Object { $_ -match '^[A-Za-z0-9._:*?@\[\],-]{1,80}$' })
      "{0} {1}" -f $key, ($values -join ' ')
    }
  }
  "== Tailscale"
  $ts = Get-Service Tailscale
  if ($ts -and $ts.Status -eq 'Running' -and (Get-Command tailscale)) { tailscale status } else { 'service arrete ou commande absente : NON MESURE' }
  "== FIN"
} *>&1 | Out-String -Width 220 -OutVariable text | Out-Null
# Creation exclusive : echoue si le fichier existe deja.
try {
  $stream = [IO.File]::Open($out, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
  $writer = New-Object IO.StreamWriter($stream, (New-Object Text.UTF8Encoding($true)))
  $writer.Write(($text -join ''))
  $writer.Dispose()
} catch { Write-Host "STOP : ecriture du rapport impossible ($out)"; return }
if ((Test-Path -LiteralPath $out) -and (Select-String -LiteralPath $out -SimpleMatch '== FIN' -Quiet)) {
  Write-Host "Rapport : $out"
  Write-Host "Relire, masquer toute ligne sensible, puis transmettre le contenu."
} else {
  Write-Host "STOP : rapport absent ou incomplet ($out)"
}
