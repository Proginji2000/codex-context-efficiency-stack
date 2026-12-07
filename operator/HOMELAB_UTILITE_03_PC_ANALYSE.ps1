#requires -Version 5.1
[CmdletBinding()]
param([string[]]$Reference = @('C:\Dev\market-intelligence-lab', 'C:\Dev\pokemon_stock_radar'))
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
try {
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if ($identity.IsSystem -or $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'STOP - Compte proprietaire non eleve requis.'
    }
} finally { $identity.Dispose() }

$ownerProfile = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
$local = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
if (-not $ownerProfile -or -not $local -or $ownerProfile -ine $env:USERPROFILE -or $local -ine $env:LOCALAPPDATA) {
    throw 'STOP - Profil du compte courant requis.'
}
$codex = Join-Path $ownerProfile '.codex'
$excluded = @((Join-Path $codex 'sessions'), (Join-Path $codex 'archived_sessions'))
$report = [Collections.Generic.List[string]]::new()
$git = Get-Command git.exe -CommandType Application -ErrorAction SilentlyContinue
$dataPattern = '\.(db|sqlite|csv|parquet|jsonl|log|zip|zst|env|key|pem)$'
$guidPattern = '^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$'

function Test-Excluded([string]$Path) {
    foreach ($directory in $excluded) {
        if ($Path -ieq $directory -or $Path.StartsWith($directory + '\', [StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }
    $false
}

function Test-Reparse($Item) { ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 }

function Get-SafeItem([string]$Path) {
    if ($Path -notmatch '^[A-Za-z]:[\\/]' -or $Path.Substring(2).Contains(':')) { throw 'Chemin local requis.' }
    $full = [IO.Path]::GetFullPath($Path).Replace('/', '\')
    if (Test-Excluded $full) { throw 'Chemin hors perimetre.' }
    $root = [IO.Path]::GetPathRoot($full)
    if ([IO.DriveInfo]::new($root).DriveType -ne [IO.DriveType]::Fixed) { throw 'Volume local fixe requis.' }
    $current = $root
    foreach ($segment in @('') + $full.Substring($root.Length).Split('\')) {
        if ($segment) {
            if ($current -ieq $codex -and ($segment -match '~[0-9]+|[. ]$')) {
                throw 'Alias de chemin hors perimetre.'
            }
            $current = Join-Path $current $segment
        }
        try { $item = Get-Item -LiteralPath $current -Force }
        catch [System.Management.Automation.ItemNotFoundException] { return }
        if (Test-Reparse $item) { throw 'Point de reanalyse.' }
    }
    $item
}

function Get-Entries([string]$Path, $Scan) {
    try {
        $directory = Get-SafeItem $Path
        if ($directory -isnot [IO.DirectoryInfo]) { throw 'Dossier indisponible.' }
        foreach ($item in (Get-ChildItem -LiteralPath $directory.FullName -Force)) {
            if ((Test-Reparse $item) -or (Test-Excluded $item.FullName)) { $Scan.Skipped++ }
            else { $item }
        }
    } catch { $Scan.Skipped++ }
}

function Get-Files([string]$Root, $Scan, [switch]$Orphan) {
    $pending = [Collections.Generic.Stack[object]]::new()
    $pending.Push(@{ Path = $Root; Kind = 'Autres' })
    while ($pending.Count) {
        $current = $pending.Pop()
        $entries = @(Get-Entries $current.Path $Scan)
        $kind = $current.Kind
        $name = [IO.Path]::GetFileName($current.Path)
        if ($Orphan -and $kind -eq 'Autres' -and $current.Path -ine $Root) {
            if ($name -ieq '.code-review-graph') { $kind = 'Graph' }
            elseif ($name -in @('node_modules', '.venv', '__pycache__') -or
                ($name -ieq 'target' -and ($entries | Where-Object {
                    -not $_.PSIsContainer -and $_.Name -in @('CACHEDIR.TAG', '.rustc_info.json')
                }))) { $kind = 'Build' }
        }
        foreach ($item in $entries) {
            if ($item.PSIsContainer) { $pending.Push(@{ Path = $item.FullName; Kind = $kind }); continue }
            $fileKind = if ($Orphan -and $item.Name -ieq '.code-review-graph') { 'Graph' } else { $kind }
            @{ File = $item; Kind = $fileKind }
        }
    }
}

function Invoke-ReadGit([string[]]$Arguments, [string[]]$Lines = @(), [switch]$AllowNoMatch) {
    if ($null -eq $git) { throw 'Git absent.' }
    $ErrorActionPreference = 'Continue'
    $OutputEncoding = [Text.UTF8Encoding]::new($false)
    $options = @('-C', $p21.FullName, '-c', 'core.hooksPath=NUL', '-c', 'core.fsmonitor=false', '-c', 'core.untrackedCache=false',
                 '-c', 'core.attributesFile=NUL', '-c', 'core.excludesFile=NUL', '-c', 'gc.auto=0')
    if ($Lines.Count) { $result = @($Lines | & $git.Source @options @Arguments 2>&1) }
    else { $result = @(& $git.Source @options @Arguments 2>&1) }
    if (($LASTEXITCODE -ne 0 -and -not ($AllowNoMatch -and $LASTEXITCODE -eq 1)) -or
        ($result | Where-Object { $_ -is [Management.Automation.ErrorRecord] })) { throw 'Git en echec.' }
    $result
}

function Read-Pointer($File, [string]$Prefix) {
    if ($File -isnot [IO.FileInfo]) { throw 'Fichier de pointeur Git attendu.' }
    $line = Get-Content -LiteralPath $File.FullName -Encoding UTF8 -TotalCount 1
    if (-not $line -or -not $line.StartsWith($Prefix, [StringComparison]::Ordinal)) { throw 'Pointeur Git invalide.' }
    $path = $line.Substring($Prefix.Length)
    if (-not $path) { throw 'Pointeur Git vide.' }
    if (-not [IO.Path]::IsPathRooted($path)) { $path = Join-Path $File.DirectoryName $path }
    Get-SafeItem $path
}

function Get-CommonDir($Admin) {
    if ($Admin -isnot [IO.DirectoryInfo]) { throw 'Dossier Git indisponible.' }
    $pointer = Get-SafeItem (Join-Path $Admin.FullName 'commondir')
    if ($pointer) { Read-Pointer $pointer '' } else { $Admin }
}

$checkedGitDirs = @{}
function Get-GitOptions($Admin, $Common, $Worktree) {
    if ($common -isnot [IO.DirectoryInfo]) { throw 'Dossier Git commun indisponible.' }
    foreach ($directory in @($Admin, $common)) {
        if ($checkedGitDirs.ContainsKey($directory.FullName)) { continue }
        $scan = @{Skipped = 0}
        Get-Files $directory.FullName $scan | Out-Null
        if ($scan.Skipped -or (Get-SafeItem (Join-Path $directory.FullName 'objects\info\alternates'))) {
            throw 'Metadonnees Git inaccessibles, liens ou objets alternatifs.'
        }
        $checkedGitDirs[$directory.FullName] = $true
    }
    "--git-dir=$($Admin.FullName)"
    "--work-tree=$($Worktree.FullName)"
    foreach ($path in @((Join-Path $common.FullName 'config'), (Join-Path $Admin.FullName 'config.worktree'))) {
        if (-not (Get-SafeItem $path)) { continue }
        $keys = Invoke-ReadGit @("--git-dir=$scratchGit", "--work-tree=$scratchGit", 'config', '--file',
            $path, '--no-includes', '--name-only', '--get-regexp',
            '^(include\.path|includeif\..*\.path|filter\..*\.(clean|process|required))$') -AllowNoMatch
        foreach ($key in $keys) {
            if ($key -notmatch '^filter\.[a-z0-9_.-]+\.(clean|process|required)$') {
                throw 'Configuration Git externe ou filtre non neutralisable.'
            }
            '-c'
            if ($key.EndsWith('.required')) { "$key=false" } else { "$key=" }
        }
    }
}

function Measure-Orphan($Directory) {
    $scan = @{Skipped = 0}
    $sizes = @{Total = [long]0; Build = [long]0; Graph = [long]0}
    $paths = [Collections.Generic.List[string]]::new()
    $root = $Directory.FullName
    Get-Files $root $scan -Orphan | ForEach-Object {
        $sizes.Total += $_.File.Length
        if ($_.Kind -ne 'Autres') { $sizes[$_.Kind] += $_.File.Length }
        elseif ($_.File.FullName -ine (Join-Path $root '.git')) { $paths.Add($_.File.FullName) }
    }
    $report.Add(("  Octets total={0}, build/dependances={1}, code-review-graph={2}. Entrees ignorees={3}." -f
        $sizes.Total, $sizes.Build, $sizes.Graph, $scan.Skipped))
    if (-not $paths.Count) { $report.Add('  Aucun fichier ordinaire a comparer.'); return }
    $options = @("--git-dir=$scratchGit", "--work-tree=$scratchGit", '-c', 'core.autocrlf=true', 'hash-object')
    $raw = @(Invoke-ReadGit ($options + @('--no-filters', '--stdin-paths')) -Lines $paths.ToArray())
    $lf = @(Invoke-ReadGit ($options + @('--stdin-paths')) -Lines $paths.ToArray())
    if ($raw.Count -ne $paths.Count -or $lf.Count -ne $paths.Count) { throw 'Controle des empreintes incomplet.' }
    $oids = @($raw + $lf | Sort-Object -Unique)
    $blobs = @{}
    $complete = $references.Count -gt 0 -and $references.Count -eq $Reference.Count
    foreach ($repo in $references) {
        try {
            $lines = @(Invoke-ReadGit ($repo.Options + @('cat-file', '--batch-check=%(objectname) %(objecttype)')) -Lines $oids)
            if ($lines.Count -ne $oids.Count) { throw 'Reponses Git incompletes.' }
            for ($i = 0; $i -lt $oids.Count; $i++) {
                if ($lines[$i] -notmatch ('^' + $oids[$i] + ' (blob|missing|commit|tree|tag)$')) { throw 'Reponse Git invalide.' }
                if ($Matches[1] -eq 'blob') { $blobs[$oids[$i]] = $true }
            }
        } catch { $complete = $false; $report.Add("  Reference $($repo.Path) : INCONNU.") }
    }
    $unmatched = 0
    for ($i = 0; $i -lt $paths.Count; $i++) {
        if ($blobs.ContainsKey($raw[$i]) -or $blobs.ContainsKey($lf[$i])) { continue }
        $unmatched++
        if ($unmatched -le 50) { $report.Add('    ' + $paths[$i].Substring($root.Length + 1)) }
    }
    if ($complete) { $report.Add("  INTROUVABLES a preserver : $unmatched / $($paths.Count).") }
    else { $report.Add("  INTROUVABLES : INCONNU. Fichiers sans correspondance confirmee a preserver : $unmatched / $($paths.Count).") }
    if ($unmatched -eq 0 -and $complete -and -not $scan.Skipped) { $report.Add('  Tous les contenus compares sont trouves.') }
}

function Measure-Worktree($Directory) {
    $pointer = 'INCONNU'
    try {
        $marker = Get-SafeItem (Join-Path $Directory.FullName '.git')
        $admin = $marker
        $pointer = if ($marker -is [IO.FileInfo]) { 'present' } else { 'absent' }
        if ($pointer -eq 'present') { $admin = Read-Pointer $marker 'gitdir: ' }
        $report.Add("$($Directory.FullName) - pointeur gitdir $pointer.")
        if ($null -eq $marker) { return }
        $common = if ($null -ne $admin) { Get-CommonDir $admin }
        if ($null -eq $common -or -not (Get-SafeItem (Join-Path $admin.FullName 'HEAD'))) {
            $report.Add('  ORPHELIN.')
            Measure-Orphan $Directory
            return
        }
        $scan = @{Skipped = 0}
        Get-Files $Directory.FullName $scan | Out-Null
        if ($scan.Skipped) { throw 'Arbre de travail incomplet ou point de reanalyse.' }
        $options = @(Get-GitOptions $admin $common $Directory)
        $status = (Invoke-ReadGit ($options + @('status', '--porcelain=v1', '-z', '--untracked-files=all',
                                              '--ignore-submodules=all'))) -join ''
        $state = if ($status.Length) { 'modifications ou fichiers non suivis' } else { 'propre' }
        $report.Add("  Git status : $state.")
        $commits = Invoke-ReadGit ($options + @('rev-list', '--count', 'HEAD', '--not', '--remotes'))
        $report.Add("  Commits de HEAD hors refs distantes locales : $commits.")
    } catch { $report.Add("  $($Directory.FullName) - INCONNU (pointeur $pointer). $($_.Exception.Message)") }
}

function Measure-Visualizations($Root) {
    $scan = @{Skipped = 0}
    $pending = [Collections.Generic.Stack[object]]::new()
    $pending.Push(@{Item = $Root; Group = 'INCONNU'})
    [long]$total = 0
    $dataCount = 0
    while ($pending.Count) {
        $node = $pending.Pop()
        $entries = @(Get-Entries $node.Item.FullName $scan)
        if ($node.Item.FullName -ine $Root.FullName -and ($node.Item.Name -ieq 'node_modules' -or
            ($entries | Where-Object { -not $_.PSIsContainer -and $_.Name -in @('.rustc_info.json', 'CACHEDIR.TAG') }))) {
            [long]$bytes = 0
            $data = 0
            Get-Files $node.Item.FullName $scan | ForEach-Object {
                $bytes += $_.File.Length
                if ($_.File.Name -match $dataPattern) { $data++ }
            }
            $total += $bytes
            $dataCount += $data
            $relative = $node.Item.FullName.Substring($Root.FullName.Length + 1)
            $report.Add("  $relative - session $($node.Group), octets=$bytes, fichiers de donnees=$data.")
        } else {
            $group = if ($node.Item.Name -match $guidPattern) { $node.Item.Name } else { $node.Group }
            foreach ($child in $entries) {
                if ($child.PSIsContainer) { $pending.Push(@{Item = $child; Group = $group}) }
            }
        }
    }
    $report.Add("  Total visualisations : octets=$total, fichiers de donnees=$dataCount, entrees ignorees=$($scan.Skipped).")
}

$p21Path = Join-Path $local 'P21'
$p21 = Get-SafeItem $p21Path
if ($p21 -isnot [IO.DirectoryInfo]) { throw 'STOP - Dossier de rapport %LOCALAPPDATA%\P21 requis.' }
$date = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssZ')
$reportPath = Join-Path $p21.FullName ("HOMELAB_UTILITE_03_PC_ANALYSE_${date}_$([guid]::NewGuid().ToString('N')).txt")
$scratchGit = "$reportPath.git"
if (Get-SafeItem $scratchGit) { throw 'STOP - Contexte de hachage indisponible.' }
$report.Add('Une correspondance de tous les contenus ne prouve pas que le travail a ete publie.')
$report.Add('Tailles logiques. Le pointeur .git est compte dans le total et exclu de la comparaison des contenus.')

$savedGit = @{}
try {
    foreach ($item in (Get-ChildItem Env:GIT_*)) {
        $savedGit[$item.Name] = $item.Value
        [Environment]::SetEnvironmentVariable($item.Name, $null)
    }
    $env:GIT_OPTIONAL_LOCKS = '0'
    $env:GIT_CONFIG_GLOBAL = 'NUL'
    $env:GIT_CONFIG_NOSYSTEM = '1'
    $env:GIT_ATTR_NOSYSTEM = '1'
    $env:GIT_NO_LAZY_FETCH = '1'
    $env:GIT_ALLOW_PROTOCOL = 'p21-disabled'
    $env:GIT_TERMINAL_PROMPT = '0'
    $env:GIT_NO_REPLACE_OBJECTS = '1'
    $references = @(foreach ($path in $Reference) {
        try {
            $root = Get-SafeItem $path
            if ($root -isnot [IO.DirectoryInfo]) { throw 'Depot absent.' }
            $admin = Get-SafeItem (Join-Path $root.FullName '.git')
            if ($admin -is [IO.FileInfo]) { $admin = Read-Pointer $admin 'gitdir: ' }
            if ($null -eq $admin -and (Get-SafeItem (Join-Path $root.FullName 'HEAD')) -is [IO.FileInfo]) {
                $admin = $root
            }
            $options = @(Get-GitOptions $admin (Get-CommonDir $admin) $root)
            if ((Invoke-ReadGit ($options + @('rev-parse', '--show-object-format'))) -cne 'sha1') {
                throw 'Format Git hors SHA-1.'
            }
            @{Path = $path; Options = $options}
        } catch { $report.Add("Reference $path - INCONNU. $($_.Exception.Message)") }
    })
    foreach ($path in @((Join-Path $codex 'worktrees'), 'C:\Dev\worktrees')) {
        $scan = @{Skipped = 0}
        foreach ($first in (Get-Entries $path $scan)) {
            if (-not $first.PSIsContainer) { continue }
            Measure-Worktree $first
            if ($path -ne 'C:\Dev\worktrees') {
                foreach ($second in (Get-Entries $first.FullName $scan)) {
                    if ($second.PSIsContainer) { Measure-Worktree $second }
                }
            }
        }
        $report.Add("Racine $path - entrees ignorees ou inaccessibles : $($scan.Skipped).")
    }
    try {
        $visualizations = Get-SafeItem (Join-Path $codex 'visualizations')
        if ($visualizations -isnot [IO.DirectoryInfo]) { throw 'Dossier absent.' }
        Measure-Visualizations $visualizations
    } catch { $report.Add("Visualisations - INCONNU. $($_.Exception.Message)") }
} finally {
    foreach ($item in (Get-ChildItem Env:GIT_*)) { [Environment]::SetEnvironmentVariable($item.Name, $null) }
    foreach ($name in $savedGit.Keys) { [Environment]::SetEnvironmentVariable($name, $savedGit[$name]) }
}

if ((Get-SafeItem $p21Path) -isnot [IO.DirectoryInfo]) { throw 'STOP - Dossier de rapport indisponible.' }
$stream = [IO.File]::Open($reportPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::Read)
try {
    $writer = [IO.StreamWriter]::new($stream, [Text.UTF8Encoding]::new($false))
    try { foreach ($line in $report) { $writer.WriteLine($line) } }
    finally { $writer.Dispose() }
} finally { $stream.Dispose() }
Write-Output "Rapport : $reportPath"
