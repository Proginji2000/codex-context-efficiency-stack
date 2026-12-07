#requires -Version 5.1
[CmdletBinding()]
param(
    [ValidatePattern('^(?:[A-Za-z0-9_][A-Za-z0-9._-]*@)?[A-Za-z0-9][A-Za-z0-9.-]*$')]
    [string]$Hote = 'root@homelab',
    [string]$Destination = ('E:\Sauvegarde\P21\homelab-{0}' -f (Get-Date -Format yyyyMMddTHHmmss))
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
try {
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if ($identity.IsSystem -or $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'STOP - Compte non eleve requis.'
    }
} finally { $identity.Dispose() }

$archive = 'f02-archive-20261207T213501Z-8NsulA'
$backup = 'vzdump-qemu-202-2026_10_13-16_20_06.vma.zst'
$remoteBackup = "/mnt/backup-ssd/dump/$backup"
$evidenceSha = 'b2e55259465bd8eab4ae2db5c4ada971029b08c5417c01d33bafaa03c5b487f9'
$backupSha = '79735ff1a6465bbe0d73c84b568b7c8c5690a8cd3bf94bbc739dc9e8bd4c0ac4'
$ssh = (Get-Command ssh.exe -CommandType Application).Source
$scp = (Get-Command scp.exe -CommandType Application).Source

function Assert-Plain($Item) {
    if ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw "STOP - Point de reanalyse : $($Item.FullName)"
    }
}

function Get-DestinationParent([string]$Path, [switch]$Create) {
    $root = [IO.Path]::GetPathRoot($Path)
    $parent = Split-Path -LiteralPath $Path
    $current = $root
    Assert-Plain (Get-Item -LiteralPath $root -Force)
    foreach ($segment in $parent.Substring($root.Length).Split('\')) {
        if (-not $segment) { continue }
        $current = Join-Path $current $segment
        $item = Get-Item -LiteralPath $current -Force -ErrorAction SilentlyContinue
        if ($null -eq $item) {
            if (-not $Create) { return }
            $item = [IO.Directory]::CreateDirectory($current)
        }
        Assert-Plain $item
        if ($item -isnot [IO.DirectoryInfo]) {
            throw "STOP - Dossier attendu : $current"
        }
    }
}

function Read-Remote([string]$Command) {
    $encoding = [Console]::OutputEncoding
    try {
        [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
        $lines = @(& $ssh $Hote $Command)
        if ($LASTEXITCODE -ne 0) { throw 'STOP - Controle SSH en echec.' }
        $lines
    } finally { [Console]::OutputEncoding = $encoding }
}

if ($Destination -notmatch '^[A-Za-z]:[\\/]' -or $Destination.Substring(2).Contains(':')) {
    throw 'STOP - Destination locale absolue requise.'
}
$full = [IO.Path]::GetFullPath($Destination).TrimEnd('\')
if ($full.Length -le 3) { throw 'STOP - Indiquer un nouveau dossier sur le volume.' }
$drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($full))
if ($drive.DriveType -notin @([IO.DriveType]::Fixed, [IO.DriveType]::Removable) -or
    $drive.AvailableFreeSpace -le 40GB) {
    throw 'STOP - Volume local avec plus de 40 Gio libres requis.'
}
Get-DestinationParent $full
if (Get-Item -LiteralPath $full -Force -ErrorAction SilentlyContinue) { throw 'STOP - Destination existante.' }

# Controler le type des fichiers avant scp -r, qui suit les liens.
$body = 'test ! -L /root/{0}; test -f {1}; test ! -L {1}; cd /root/{0}; ' -f $archive, $remoteBackup
$body += 'bad=$(find -P . ! -type d ! -type f -printf x -quit); case $bad in x) exit 1;; esac; '
$body += 'find -P . -type f -print0 | xargs -0 -r sha256sum --'
$expected = @{}
$tarCount = 0
foreach ($line in (Read-Remote "bash -o pipefail -ec '$body'")) {
    if ($line -cnotmatch '^([0-9a-f]{64})  \./(.+)$') { throw 'STOP - Ligne SHA-256 distante invalide.' }
    $sha = $Matches[1]
    $relative = $Matches[2]
    foreach ($segment in $relative.Split('/')) {
        if ($segment -match '[<>:"\\|?*\x00-\x1f]|[. ]$|^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)' -or
            -not $segment) { throw "STOP - Nom incompatible avec Windows : $relative" }
    }
    $key = $relative.Replace('/', '\')
    if ($expected.ContainsKey($key)) { throw "STOP - Collision de noms : $relative" }
    $expected[$key] = $sha
    if ([IO.Path]::GetFileName($key) -ceq 'evidence-r32.tar') {
        if ($sha -cne $evidenceSha) { throw "STOP - Empreinte de reference en echec : $relative" }
        $tarCount++
    }
}
if ($tarCount -ne 2) { throw 'STOP - Deux archives evidence-r32.tar attendues.' }
if ($backupSha -cnotmatch '^[0-9a-f]{64}$') {
    $lines = @(Read-Remote "sha256sum -- $remoteBackup")
    $pattern = '^([0-9a-f]{64})  ' + [regex]::Escape($remoteBackup) + '$'
    if ($lines.Count -ne 1 -or $lines[0] -cnotmatch $pattern) { throw 'STOP - SHA-256 distant invalide.' }
    $backupSha = $Matches[1]
    Write-Output 'Sauvegarde : comparaison avec le SHA-256 recalcule par SSH (reference fournie invalide).'
}

Get-DestinationParent $full -Create
if ($drive.AvailableFreeSpace -le 40GB) { throw 'STOP - Espace libre insuffisant.' }
$directory = New-Item -Path $full -ItemType Directory
Assert-Plain $directory
Push-Location -LiteralPath $directory.FullName
try {
    & $scp -r "${Hote}:/root/$archive" .
    if ($LASTEXITCODE -ne 0) { throw 'STOP - Copie des preuves en echec.' }
    & $scp "${Hote}:$remoteBackup" .
    if ($LASTEXITCODE -ne 0) { throw 'STOP - Copie de la sauvegarde en echec.' }
} finally { Pop-Location }

$copiedBackup = Get-Item -LiteralPath (Join-Path $full $backup) -Force
Assert-Plain $copiedBackup
if ($copiedBackup.PSIsContainer -or (Get-FileHash -LiteralPath $copiedBackup.FullName -Algorithm SHA256).Hash -ine $backupSha) {
    throw 'STOP - SHA-256 de la sauvegarde en echec.'
}
$copiedArchive = Get-Item -LiteralPath (Join-Path $full $archive) -Force
Assert-Plain $copiedArchive
if (-not $copiedArchive.PSIsContainer) { throw 'STOP - Dossier des preuves absent.' }
$pending = [Collections.Generic.Stack[IO.DirectoryInfo]]::new()
$pending.Push($copiedArchive)
$found = 0
while ($pending.Count) {
    $current = $pending.Pop()
    foreach ($item in (Get-ChildItem -LiteralPath $current.FullName -Force)) {
        Assert-Plain $item
        if ($item.PSIsContainer) { $pending.Push($item); continue }
        $relative = $item.FullName.Substring($copiedArchive.FullName.Length + 1)
        if (-not $expected.ContainsKey($relative) -or
            (Get-FileHash -LiteralPath $item.FullName -Algorithm SHA256).Hash -ine $expected[$relative]) {
            throw "STOP - SHA-256 ou inventaire des preuves en echec : $relative"
        }
        $found++
    }
}
if ($found -ne $expected.Count) { throw 'STOP - Fichiers de preuves manquants.' }
Write-Output "PASS - $found fichiers de preuves et sauvegarde verifies dans $full"
