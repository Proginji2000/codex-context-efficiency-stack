#requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateSet('DXCache', 'DevTargets')][string]$Lot,
    [ValidateRange(30, 2147483647)][int]$MinAgeDays = 30,
    [switch]$Apply
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
try {
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if ($identity.IsSystem -or $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'STOP - Compte proprietaire non eleve requis.'
    }
} finally { $identity.Dispose() }

$ownLocal = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
$ownProfile = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
if (-not $ownLocal -or -not $ownProfile -or $env:LOCALAPPDATA -ine $ownLocal -or $env:USERPROFILE -ine $ownProfile) {
    throw 'STOP - Profil du compte courant requis.'
}
$isDev = $Lot -ieq 'DevTargets'
$Lot = if ($isDev) { 'DevTargets' } else { 'DXCache' }
$paths = if ($isDev) {
    'C:\Dev\worktrees\integrated-paper-campaign-20261025\target'
    'C:\Dev\worktrees\p0-paper-storage-pr91\target'
    'C:\Dev\worktrees\phase18-20-stabilization-20261016\target'
} else { Join-Path $ownLocal 'NVIDIA\DXCache' }
$now = [DateTime]::UtcNow
$dataPattern = '\.(db|sqlite|csv|parquet|jsonl|log|zip|zst|env|key|pem)$'

function Test-Reparse($Item) { ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 }

function Get-SafeItem([string]$Path) {
    $root = [IO.Path]::GetPathRoot($Path)
    if ($root -notmatch '^[A-Za-z]:\\$' -or [IO.DriveInfo]::new($root).DriveType -ne [IO.DriveType]::Fixed) {
        throw 'STOP - Volume local fixe requis.'
    }
    $current = $root
    foreach ($segment in @('') + $Path.Substring($root.Length).Split('\')) {
        if ($segment) { $current = Join-Path $current $segment }
        try { $item = Get-Item -LiteralPath $current -Force }
        catch [System.Management.Automation.ItemNotFoundException] { return }
        if (Test-Reparse $item) { throw "STOP - Point de reanalyse : $current" }
    }
    $item
}

function Assert-NoRust {
    if (Get-Process -Name cargo,rustc -ErrorAction SilentlyContinue) { throw 'STOP - cargo ou rustc actif.' }
}

function Get-Plan([switch]$After) {
    $plan = @{
        Files = [Collections.Generic.List[IO.FileInfo]]::new()
        Directories = [Collections.Generic.List[IO.DirectoryInfo]]::new()
        Bytes = [long]0
        Links = 0
    }
    if ($isDev -and -not $After) { Assert-NoRust }
    $pending = [Collections.Generic.Stack[IO.DirectoryInfo]]::new()
    foreach ($path in $paths) {
        $root = Get-SafeItem $path
        if ($null -eq $root) { continue }
        if ($root -isnot [IO.DirectoryInfo]) { throw "STOP - Dossier attendu : $path" }
        if ($isDev -and -not $After) {
            $parent = Split-Path -LiteralPath $path
            foreach ($marker in @((Join-Path $path '.rustc_info.json'), (Join-Path $parent 'Cargo.toml'),
                                  (Join-Path $parent 'Cargo.lock'))) {
                if ((Get-SafeItem $marker) -isnot [IO.FileInfo]) { throw "STOP - Marqueur manquant : $marker" }
            }
        }
        $pending.Push($root)
    }
    while ($pending.Count) {
        $directory = Get-SafeItem ($pending.Pop().FullName)
        if ($null -eq $directory) { continue }
        if ($directory -isnot [IO.DirectoryInfo]) { throw 'STOP - Dossier modifie pendant la mesure.' }
        if ($isDev) { $plan.Directories.Add($directory) }
        foreach ($item in (Get-ChildItem -LiteralPath $directory.FullName -Force)) {
            if (Test-Reparse $item) {
                if ($isDev -and -not $After) { throw "STOP - Point de reanalyse : $($item.FullName)" }
                $plan.Links++
            } elseif ($item.PSIsContainer) {
                $pending.Push($item)
            } else {
                if ($isDev -and -not $After -and $item.Name -match $dataPattern) {
                    throw "STOP - Fichier de donnees : $($item.FullName)"
                }
                if ($isDev -or ($now - $item.LastWriteTimeUtc).TotalDays -gt $MinAgeDays) {
                    $plan.Files.Add($item)
                    $plan.Bytes += $item.Length
                }
            }
        }
    }
    $plan
}

function Write-Plan([string]$Label, $Plan) {
    Write-Output ("$Label - {0} fichiers, {1} octets, {2} dossiers candidats, {3} liens ignores." -f
        $Plan.Files.Count, $Plan.Bytes, $Plan.Directories.Count, $Plan.Links)
}

$before = Get-Plan
Write-Plan "AVANT ($Lot)" $before
if (-not $Apply) {
    Write-Plan 'APRES (simulation)' $before
    Write-Output 'Simulation. Echecs de suppression : 0. Verrouilles : non mesures.'
    return
}
if ([Console]::IsInputRedirected -or (Read-Host "Tapez SUPPRIMER $Lot") -cne "SUPPRIMER $Lot") {
    throw 'STOP - Confirmation interactive incorrecte ou absente.'
}

$before = Get-Plan
Write-Plan "AVANT APPLICATION ($Lot)" $before
$locked = 0
$failed = 0
try {
    if ($isDev) { Assert-NoRust }
    foreach ($file in $before.Files) {
        $item = Get-SafeItem $file.FullName
        if ($null -eq $item) { continue }
        if ($item -isnot [IO.FileInfo]) { throw "STOP - Type modifie : $($file.FullName)" }
        if (-not $isDev -and ($now - $item.LastWriteTimeUtc).TotalDays -le $MinAgeDays) { continue }
        try {
            if (-not $isDev) {
                $probe = [IO.File]::Open($item.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
                $probe.Dispose()
            }
            [IO.File]::Delete($item.FullName)
        } catch {
            $cause = $_.Exception.GetBaseException()
            if (-not $isDev -and ($cause.HResult -band 65535) -in @(32, 33)) { $locked++ }
            else { $failed++ }
        }
    }
    for ($i = $before.Directories.Count - 1; $i -ge 0; $i--) {
        $directory = Get-SafeItem $before.Directories[$i].FullName
        if ($null -eq $directory) { continue }
        try { [IO.Directory]::Delete($directory.FullName, $false) } catch { $failed++ }
    }
} finally {
    Write-Output "Echecs : $failed. Fichiers verrouilles ignores : $locked."
    try { Write-Plan 'APRES' (Get-Plan -After) }
    catch { Write-Output 'APRES - INCONNU. Inventaire incomplet.'; throw }
}
if ($failed) { throw 'PARTIAL - Suppression incomplete.' }
