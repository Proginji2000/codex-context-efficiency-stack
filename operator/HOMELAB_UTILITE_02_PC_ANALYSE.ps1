#requires -Version 5.1
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
try {
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if ($identity.IsSystem -or $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'STOP - Executer avec le compte proprietaire et sans elevation.'
    }
} finally {
    $identity.Dispose()
}

$report = [Collections.Generic.List[string]]::new()
$nowUtc = [DateTime]::UtcNow
$sessionPattern = '[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}'
$fileSessionId = [regex]::new($sessionPattern, 'IgnoreCase')
$dirSessionId = [regex]::new("(?<![0-9a-f])${sessionPattern}(?![0-9a-f])", 'IgnoreCase')

function Add-Report([string]$Line) {
    $report.Add($Line)
}

function Test-Reparse($Item) {
    return ($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0
}

function Get-LocalPath([string]$Path) {
    if ($Path -notmatch '^[A-Za-z]:[\\/]' -or $Path.Substring(2).Contains(':')) {
        throw 'Chemin local non pris en charge.'
    }
    $full = [IO.Path]::GetFullPath($Path)
    if ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($full)).DriveType -ne [IO.DriveType]::Fixed) {
        throw 'Volume local fixe requis.'
    }
    return $full
}

function Get-LocalItem([string]$Path) {
    $full = Get-LocalPath $Path
    $root = [IO.Path]::GetPathRoot($full)
    $item = Get-Item -LiteralPath $root -Force
    if (Test-Reparse $item) { throw 'Point de reanalyse rencontre.' }
    $current = $root
    foreach ($segment in $full.Substring($root.Length).Split('\')) {
        if ($segment.Length -eq 0) { continue }
        $current = [IO.Path]::Combine($current, $segment)
        try {
            $item = Get-Item -LiteralPath $current -Force
        } catch [System.Management.Automation.ItemNotFoundException] {
            return $null
        }
        if (Test-Reparse $item) { throw 'Point de reanalyse rencontre.' }
    }
    return $item
}

function Get-Children($Directory, $Scan) {
    try {
        $current = Get-LocalItem $Directory.FullName
        if ($null -eq $current -or -not $current.PSIsContainer) { throw 'Dossier indisponible.' }
        Get-ChildItem -LiteralPath $current.FullName -Force
    } catch {
        $Scan.Skipped++
    }
}

function Get-TreeFiles($Root, $Scan, [switch]$Worktree) {
    $pending = [Collections.Generic.Stack[IO.DirectoryInfo]]::new()
    $pending.Push($Root)
    while ($pending.Count -gt 0) {
        $directory = $pending.Pop()
        foreach ($item in (Get-Children $directory $Scan)) {
            if (Test-Reparse $item) {
                $Scan.Skipped++
            } elseif ($Worktree -and $item.Name -ieq '.git') {
                if ($directory.FullName -ine $Root.FullName) { $Scan.Skipped++ }
            } elseif ($item.PSIsContainer) {
                $pending.Push($item)
            } else {
                $item
            }
        }
    }
}

function New-FileStats {
    return @{
        Count = [long]0
        Bytes = [long]0
        First = [DateTime]::MaxValue
        Last = [DateTime]::MinValue
        Extensions = @{}
    }
}

function Add-FileStats($Stats, $File, [switch]$Extensions) {
    $Stats.Count++
    $Stats.Bytes += $File.Length
    $date = $File.LastWriteTimeUtc
    if ($date -lt $Stats.First) { $Stats.First = $date }
    if ($date -gt $Stats.Last) { $Stats.Last = $date }
    if ($Extensions) {
        $extension = $File.Extension
        if ($extension -notmatch '^\.[a-zA-Z0-9]{1,12}$' -or $extension.Length -eq $File.Name.Length) {
            $extension = '(autres ou sans extension)'
        }
        if (-not $Stats.Extensions.ContainsKey($extension)) { $Stats.Extensions[$extension] = 0 }
        $Stats.Extensions[$extension]++
    }
}

function Write-FileStats([string]$Label, $Stats) {
    Add-Report ('{0} - {1} fichiers, {2} octets' -f $Label, $Stats.Count, $Stats.Bytes)
}

function Measure-DxCache([string]$LocalAppData) {
    Add-Report '1. %LOCALAPPDATA%\NVIDIA\DXCache'
    $root = Get-LocalItem (Join-Path $LocalAppData 'NVIDIA\DXCache')
    if ($null -eq $root) {
        Add-Report 'Dossier absent.'
        return
    }
    $scan = @{ Skipped = 0 }
    $labels = @('<30 j', '30-90 j', '>90 j')
    $total = New-FileStats
    $buckets = foreach ($label in $labels) { New-FileStats }
    Get-TreeFiles $root $scan | ForEach-Object {
        $age = ($nowUtc - $_.LastWriteTimeUtc).TotalDays
        $bucket = if ($age -lt 30) { 0 } elseif ($age -le 90) { 1 } else { 2 }
        Add-FileStats $total $_
        Add-FileStats $buckets[$bucket] $_
    }
    Write-FileStats 'Total mesure' $total
    for ($i = 0; $i -lt $labels.Count; $i++) { Write-FileStats $labels[$i] $buckets[$i] }
    Add-Report ('Entrees ignorees ou inaccessibles - {0}' -f $scan.Skipped)
}

function Write-Visualization([string]$Id, $Stats, [int]$Skipped, $ReferenceIndex, $Totals) {
    $reference = 'INCONNU'
    if ($Id) {
        if ($ReferenceIndex.Names.Contains($Id)) {
            $reference = 'REFERENCE'
        } elseif ($ReferenceIndex.Complete) {
            $reference = 'NON REFERENCE'
        }
    }
    $Totals[$reference]++
    if (-not $Id) { $Id = '(groupe sans identifiant certain)' }
    Write-FileStats ("$Id - $reference") $Stats
    if ($Stats.Count -gt 0) {
        $extensions = @($Stats.Extensions.GetEnumerator() |
            Sort-Object -Property @{ Expression = { $_.Value }; Descending = $true }, Name |
            Select-Object -First 5 | ForEach-Object { '{0} ({1})' -f $_.Key, $_.Value })
        Add-Report ('  Dernieres ecritures UTC - {0:u} a {1:u}. Extensions - {2}' -f
            $Stats.First, $Stats.Last, ($extensions -join ', '))
    }
    if ($Skipped -gt 0) { Add-Report ("  Mesure partielle - $Skipped entrees ignorees ou inaccessibles.") }
}

function Measure-Visualizations([string]$ProfilePath) {
    Add-Report '2. %USERPROFILE%\.codex\visualizations'
    Add-Report 'NON REFERENCE signifie aucune occurrence dans les noms examines. Cela ne prouve aucune inutilite.'
    $codex = Join-Path $ProfilePath '.codex'
    $root = Get-LocalItem (Join-Path $codex 'visualizations')
    if ($null -eq $root) {
        Add-Report 'Dossier absent.'
        Add-Report 'Total des groupes - references 0, non references 0, inconnus 0'
        return
    }
    $index = @{ Names = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                Complete = $true }
    $referenceScan = @{ Skipped = 0 }
    $rootsFound = 0
    foreach ($name in @('sessions', 'archived_sessions')) {
        try {
            $directory = Get-LocalItem (Join-Path $codex $name)
            if ($null -eq $directory) {
                Add-Report ("Dossier de references absent - $name")
                continue
            }
            $rootsFound++
            Get-TreeFiles $directory $referenceScan | ForEach-Object {
                foreach ($match in $fileSessionId.Matches($_.Name)) {
                    [void]$index.Names.Add($match.Value)
                }
            }
        } catch {
            $referenceScan.Skipped++
            Add-Report ("Dossier de references incomplet - $name")
        }
    }
    $index.Complete = $rootsFound -gt 0 -and $referenceScan.Skipped -eq 0
    if (-not $index.Complete) { Add-Report 'Inventaire des noms de session incomplet.' }

    $totals = @{ 'REFERENCE' = 0; 'NON REFERENCE' = 0; 'INCONNU' = 0 }
    $pending = [Collections.Generic.Stack[IO.DirectoryInfo]]::new()
    $pending.Push($root)
    while ($pending.Count -gt 0) {
        $directory = $pending.Pop()
        $scan = @{ Skipped = 0 }
        $stats = New-FileStats
        $ids = $dirSessionId.Matches($directory.Name)
        if ($directory.FullName -ine $root.FullName -and $ids.Count -eq 1) {
            Get-TreeFiles $directory $scan | ForEach-Object { Add-FileStats $stats $_ -Extensions }
            Write-Visualization $ids[0].Value $stats $scan.Skipped $index $totals
            continue
        }
        $subdirs = 0
        foreach ($item in (Get-Children $directory $scan)) {
            if (Test-Reparse $item) {
                $scan.Skipped++
            } elseif ($item.PSIsContainer) {
                $subdirs++
                $pending.Push($item)
            } else {
                Add-FileStats $stats $item -Extensions
            }
        }
        if ($stats.Count -gt 0 -or $scan.Skipped -gt 0 -or
            ($subdirs -eq 0 -and $directory.FullName -ine $root.FullName)) {
            Write-Visualization '' $stats $scan.Skipped $index $totals
        }
    }
    Add-Report ('Total des groupes - references {0}, non references {1}, inconnus {2}' -f
        $totals['REFERENCE'], $totals['NON REFERENCE'], $totals['INCONNU'])
}

function Quote-GitArg([string]$Value) {
    $Value = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $Value = [regex]::Replace($Value, '(\\+)$', '$1$1')
    return '"' + $Value + '"'
}

function Invoke-ReadOnlyGit([string[]]$Arguments, [string[]]$Context = @(), [string]$CommonDir = '') {
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $gitPath
    $start.WorkingDirectory = [IO.Path]::GetPathRoot($gitPath)
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = [Text.UTF8Encoding]::new($false, $true)
    foreach ($key in @($start.EnvironmentVariables.Keys)) {
        if ($key -like 'GIT_*') { $start.EnvironmentVariables.Remove($key) }
    }
    $start.EnvironmentVariables['GIT_OPTIONAL_LOCKS'] = '0'
    $start.EnvironmentVariables['GIT_CONFIG_NOSYSTEM'] = '1'
    $start.EnvironmentVariables['GIT_CONFIG_GLOBAL'] = 'NUL'
    $start.EnvironmentVariables['GIT_ATTR_NOSYSTEM'] = '1'
    $start.EnvironmentVariables['GIT_NO_REPLACE_OBJECTS'] = '1'
    $start.EnvironmentVariables['GIT_NO_LAZY_FETCH'] = '1'
    $start.EnvironmentVariables['GIT_TERMINAL_PROMPT'] = '0'
    $start.EnvironmentVariables['LC_ALL'] = 'C'
    if ($CommonDir) { $start.EnvironmentVariables['GIT_COMMON_DIR'] = $CommonDir }
    $flags = @('--no-optional-locks', '-c', 'core.fsmonitor=false', '-c', 'core.hooksPath=NUL',
               '-c', 'core.untrackedCache=false', '-c', 'core.attributesFile=NUL',
               '-c', 'diff.ignoreSubmodules=all', '-c', 'protocol.allow=never')
    $noDiskIgnore = @('-c', 'core.excludesFile=NUL')
    if ($Context.Count -eq 0) { $Context = @('--git-dir=NUL') }
    $start.Arguments = (($flags + $noDiskIgnore + $Context + $Arguments |
        ForEach-Object { Quote-GitArg $_ }) -join ' ')
    $process = [Diagnostics.Process]::new()
    try {
        $process.StartInfo = $start
        [void]$process.Start()
        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $output = $stdout.GetAwaiter().GetResult()
        $diagnostic = $stderr.GetAwaiter().GetResult()
        if ($process.ExitCode -ne 0 -or $diagnostic.Trim().Length -ne 0) {
            throw 'Commande Git en echec ou diagnostic Git.'
        }
        return $output
    } finally {
        $process.Dispose()
    }
}

function Read-GitPointer($File) {
    if ($null -eq $File -or $File.PSIsContainer -or $File.Length -gt 8192) {
        throw 'Pointeur Git illisible.'
    }
    $content = [IO.File]::ReadAllText($File.FullName, [Text.UTF8Encoding]::new($false, $true))
    $content = $content.TrimEnd([char[]]"`r`n")
    if (-not $content -or $content -match '[\x00-\x1f]') { throw 'Pointeur Git invalide.' }
    return $content
}

function Get-GitDirectory([string]$Base, [string]$Pointer) {
    if ($Pointer -match '^[\\/]' -or ($Pointer.Contains(':') -and $Pointer -notmatch '^[A-Za-z]:[\\/]')) {
        throw 'Pointeur Git hors du perimetre local.'
    }
    # Controler aussi les segments intermediaires que GetFullPath normaliserait.
    $path = $Base
    $segments = $Pointer -split '[\\/]'
    if ($Pointer -match '^[A-Za-z]:[\\/]') {
        $path = $segments[0] + '\'
        $segments = @($segments | Select-Object -Skip 1)
    }
    foreach ($segment in $segments) {
        if ($segment -eq '') { continue }
        if ($segment -notin @('.', '..') -and $segment -match '[. ]$') {
            throw 'Pointeur Git ambigu.'
        }
        $entry = Get-LocalItem (Join-Path $path $segment)
        if ($null -eq $entry -or -not $entry.PSIsContainer) { throw 'Repertoire Git indisponible.' }
        $path = $entry.FullName
    }
    return Get-LocalItem $path
}

function Assert-GitConfig($File, $Filters) {
    if ($null -eq $File) { return }
    if ($File.PSIsContainer) { throw 'Configuration Git invalide.' }
    $keys = Invoke-ReadOnlyGit -Arguments @('config', '--file', $File.FullName, '--no-includes', '--null', '--name-only', '--list')
    foreach ($key in $keys.Split([char]0)) {
        if ($key -match '^(include\.path|includeif\..*\.path|core\.excludesfile|extensions\.partialclone|remote\..*\.promisor)$') {
            throw 'Configuration Git hors du perimetre de lecture.'
        }
        if ($key -match '^filter\.(.+)\.(?:clean|smudge|process|required)$') {
            [void]$Filters.Add($Matches[1])
        }
    }
}

function Get-ActiveGitCount {
    return @(Get-Process | Where-Object { $_.ProcessName -match '^git(?:$|[-.])' }).Count
}

function Get-GitMarkers([string]$GitDir, [string]$CommonDir) {
    foreach ($marker in @('index.lock', 'HEAD.lock', 'rebase-apply', 'rebase-merge', 'REBASE_HEAD',
                          'MERGE_HEAD', 'CHERRY_PICK_HEAD', 'REVERT_HEAD', 'sequencer', 'BISECT_START')) {
        if ($null -ne (Get-LocalItem (Join-Path $GitDir $marker))) { $marker }
    }
    foreach ($marker in @('packed-refs.lock', 'config.lock', 'shallow.lock')) {
        if ($null -ne (Get-LocalItem (Join-Path $CommonDir $marker))) { $marker }
    }
}

function Get-IndexEntries([string]$Index) {
    # Git 2.x emet le chemin termine par NUL, puis les cinq lignes stat de --debug.
    $debug = [regex]::new('\G  ctime: [0-9]+:[0-9]+\r?\n  mtime: ([0-9]+):([0-9]+)\r?\n  dev: [0-9]+\tino: [0-9]+\r?\n  uid: [0-9]+\tgid: [0-9]+\r?\n  size: ([0-9]+)\tflags: ([0-9a-f]+)\r?\n')
    $offset = 0
    while ($offset -lt $Index.Length) {
        $end = $Index.IndexOf([char]0, $offset)
        if ($end -lt 0) { throw 'Format index Git inattendu.' }
        $header = $Index.Substring($offset, $end - $offset)
        if ($header -notmatch '(?s)^([0-7]{6}) (?:[0-9a-f]{40}|[0-9a-f]{64}) ([0-3])\t(.+)$') {
            throw 'Entree index Git invalide.'
        }
        $mode = $Matches[1]
        $stage = $Matches[2]
        $name = $Matches[3]
        $stat = $debug.Match($Index, $end + 1)
        if (-not $stat.Success) { throw 'Stat Git absent ou inattendu.' }
        [pscustomobject]@{
            Name = $name
            Mode = $mode
            Stage = $stage
            Seconds = [long]$stat.Groups[1].Value
            Nanos = [long]$stat.Groups[2].Value
            Length = [long]$stat.Groups[3].Value
            Flags = [Convert]::ToUInt32($stat.Groups[4].Value, 16)
        }
        $offset = $stat.Index + $stat.Length
    }
}

function Measure-GitWorktree($Root, $GitMarker, [string]$Label) {
    Add-Report $Label
    $step = 'resolution des repertoires Git'
    try {
        $activeBefore = Get-ActiveGitCount
        $embedded = $GitMarker.PSIsContainer
        $gitDir = $GitMarker
        if (-not $embedded) {
            $pointer = Read-GitPointer $GitMarker
            if ($pointer -notmatch '^gitdir: .+') { throw 'Fichier .git invalide.' }
            $gitDir = Get-GitDirectory $Root.FullName $pointer.Substring(8)
        }
        $headFile = Get-LocalItem (Join-Path $gitDir.FullName 'HEAD')
        $headText = Read-GitPointer $headFile
        $commonDir = $gitDir
        $commonFile = Get-LocalItem (Join-Path $gitDir.FullName 'commondir')
        if ($null -ne $commonFile) {
            $commonDir = Get-GitDirectory $gitDir.FullName (Read-GitPointer $commonFile)
        }

        $step = 'controle des metadonnees Git'
        $objectDir = Get-LocalItem (Join-Path $commonDir.FullName 'objects')
        if ($null -eq $objectDir -or -not $objectDir.PSIsContainer) { throw 'Objets Git indisponibles.' }
        $markersBefore = @(Get-GitMarkers $gitDir.FullName $commonDir.FullName)
        Add-Report ("  Processus Git presents avant la mesure - $activeBefore. Attribution au worktree inconnue.")
        if ($markersBefore.Count -gt 0) {
            Add-Report ('  Marqueurs presents - {0}' -f ($markersBefore -join ', '))
        }
        $metaScan = @{ Skipped = 0 }
        $metadataBytes = [long]0
        $gitPrefix = $gitDir.FullName.TrimEnd('\') + '\'
        Get-TreeFiles $commonDir $metaScan | ForEach-Object {
            if ($embedded -and $_.FullName.StartsWith($gitPrefix, [StringComparison]::OrdinalIgnoreCase)) {
                $metadataBytes += $_.Length
            }
            if ($_.Name -in @('alternates', 'http-alternates') -and
                $_.DirectoryName -ieq (Join-Path $objectDir.FullName 'info')) {
                throw 'Stockage Git externe.'
            }
            if ($_.Extension -ieq '.promisor' -and $_.DirectoryName -ieq (Join-Path $objectDir.FullName 'pack')) {
                throw 'Stockage Git incomplet.'
            }
        }
        if ($gitDir.FullName -ine $commonDir.FullName -and
            -not $gitDir.FullName.StartsWith($commonDir.FullName.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
            Get-TreeFiles $gitDir $metaScan | ForEach-Object {
                if ($embedded) { $metadataBytes += $_.Length }
            }
        }
        if ($metaScan.Skipped -gt 0) { throw 'Metadonnees Git incompletes.' }
        if (-not $embedded) { $metadataBytes = $GitMarker.Length }

        $step = 'inventaire des metadonnees du worktree'
        $scan = @{ Skipped = 0 }
        $files = [Collections.Generic.Dictionary[string,IO.FileInfo]]::new([StringComparer]::OrdinalIgnoreCase)
        $rootLength = $Root.FullName.TrimEnd('\').Length + 1
        $treeBytes = $metadataBytes
        Get-TreeFiles $Root $scan -Worktree | ForEach-Object {
            $relative = $_.FullName.Substring($rootLength).Replace('\', '/')
            $files.Add($relative, $_)
            $treeBytes += $_.Length
        }
        Add-Report ('  Taille observee - {0} octets. Entrees ignorees ou inaccessibles - {1}' -f
            $treeBytes, $scan.Skipped)
        if ($scan.Skipped -gt 0) { throw 'Inventaire du worktree incomplet.' }

        $step = 'configuration Git isolee'
        $filters = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        foreach ($config in $userGitConfigPaths) { Assert-GitConfig (Get-LocalItem $config) $filters }
        Assert-GitConfig (Get-LocalItem (Join-Path $commonDir.FullName 'config')) $filters
        Assert-GitConfig (Get-LocalItem (Join-Path $gitDir.FullName 'config.worktree')) $filters
        $context = @("--git-dir=$($gitDir.FullName)", "--work-tree=$($Root.FullName)")
        if ($null -ne $userGitIgnore) { $context += @('-c', "core.excludesFile=$($userGitIgnore.FullName)") }
        foreach ($filter in $filters) {
            $context += @('-c', "filter.$filter.clean=", '-c', "filter.$filter.smudge=",
                          '-c', "filter.$filter.process=", '-c', "filter.$filter.required=false")
        }
        $git = @{ Context = $context; CommonDir = $commonDir.FullName }

        $step = 'lecture de HEAD et des references'
        $head = (Invoke-ReadOnlyGit @git -Arguments @('rev-parse', '--verify', 'HEAD^{commit}')).Trim()
        if ($head -notmatch '^(?:[0-9a-f]{40}|[0-9a-f]{64})$') { throw 'HEAD Git invalide.' }
        if ($headText.StartsWith('ref: refs/heads/', [StringComparison]::Ordinal)) {
            Add-Report ('  HEAD {0} - branche {1}' -f $head, $headText.Substring(16))
        } elseif ($headText -ceq $head) {
            Add-Report ("  HEAD $head - detachee")
        } else {
            throw 'Reference HEAD inattendue.'
        }
        $remoteRefs = (Invoke-ReadOnlyGit @git -Arguments @('for-each-ref', '--format=%(objectname)', 'refs/remotes')).Trim()
        $refCount = if ($remoteRefs) { ($remoteRefs -split '\r?\n').Count } else { 0 }
        $aheadText = (Invoke-ReadOnlyGit @git -Arguments @('rev-list', '--count', 'HEAD', '--not', '--remotes')).Trim()
        if ($aheadText -notmatch '^[0-9]+$') { throw 'Nombre de commits invalide.' }
        $ahead = [long]$aheadText
        Add-Report ('  Commits de HEAD absents des {0} refs remote-tracking locales - {1}' -f $refCount, $ahead)
        $stashRef = (Invoke-ReadOnlyGit @git -Arguments @('for-each-ref', '--format=%(refname)', 'refs/stash')).Trim()
        $stashCount = 0
        if (($stashRef -split '\r?\n') -ccontains 'refs/stash') {
            $stashLog = (Invoke-ReadOnlyGit @git -Arguments @('reflog', 'show', '--format=%H', 'refs/stash')).Trim()
            $stashCount = if ($stashLog) { ($stashLog -split '\r?\n').Count } else { 1 }
        }
        Add-Report ("  Stash - $stashCount")

        $step = 'lecture de l index et controle des sous-modules'
        $indexPath = Join-Path $gitDir.FullName 'index'
        $indexFile = Get-LocalItem $indexPath
        $indexLength = if ($null -ne $indexFile) { $indexFile.Length }
        $indexTime = if ($null -ne $indexFile) { $indexFile.LastWriteTimeUtc }
        $headTree = Invoke-ReadOnlyGit @git -Arguments @('ls-tree', '-r', '-z', $head)
        $rawIndex = Invoke-ReadOnlyGit @git -Arguments @('ls-files', '--stage', '--debug', '-z')
        $entries = @(Get-IndexEntries $rawIndex)
        $gitLinks = @($entries | Where-Object { $_.Mode -eq '160000' })
        if ($files.ContainsKey('.gitmodules') -or $headTree -match '(?:^|\x00)160000 ' -or
            $gitLinks.Count -gt 0) {
            Add-Report '  Sous-module ou declaration de sous-modules detecte.'
            throw 'Sous-module.'
        }

        $step = 'mesure des changements a partir de l index'
        $changed = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $indexed = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $staged = Invoke-ReadOnlyGit @git -Arguments @('diff-index', '--cached', '--name-only', '-z',
            '--no-renames', '--no-ext-diff', '--no-textconv', '--ignore-submodules=all', $head, '--')
        foreach ($path in $staged.Split([char]0)) {
            if ($path) { [void]$changed.Add($path) }
        }
        $uncertain = 0
        foreach ($entry in $entries) {
            if (-not $indexed.Add($entry.Name) -or $entry.Stage -ne '0' -or
                $entry.Mode -notin @('100644', '100755') -or $entry.Flags -ne 0) {
                $uncertain++
                continue
            }
            if (-not $files.ContainsKey($entry.Name)) {
                [void]$changed.Add($entry.Name)
                continue
            }
            $file = $files[$entry.Name]
            if ($null -eq $indexFile -or $file.Length -gt [uint32]::MaxValue -or
                $file.LastWriteTimeUtc -ge $indexTime -or $entry.Seconds -eq 0 -or
                $file.FullName.Substring($rootLength).Replace('\', '/') -cne $entry.Name) {
                $uncertain++
                continue
            }
            if ($file.Length -ne $entry.Length) {
                if ($entry.Length -eq 0) { $uncertain++ } else { [void]$changed.Add($entry.Name) }
                continue
            }
            $ticks = $file.LastWriteTimeUtc.Ticks - 621355968000000000L
            $fraction = $ticks % [TimeSpan]::TicksPerSecond
            $seconds = [long](($ticks - $fraction) / [TimeSpan]::TicksPerSecond)
            if ($seconds -ne $entry.Seconds -or ($fraction * 100) -ne $entry.Nanos) { $uncertain++ }
        }
        Add-Report ('  Fichiers modifies observes - {0}. Entrees a verifier - {1}' -f $changed.Count, $uncertain)

        $step = 'mesure des fichiers non suivis et ignores'
        $classified = [Collections.Generic.HashSet[string]]::new($indexed, [StringComparer]::OrdinalIgnoreCase)
        $untrackedCount = 0
        foreach ($kind in @('Non suivis', 'Ignores')) {
            $options = @('ls-files', '--others', '--exclude-standard', '-z')
            if ($kind -eq 'Ignores') { $options += '--ignored' }
            $names = Invoke-ReadOnlyGit @git -Arguments $options
            $count = 0
            $bytes = [long]0
            foreach ($path in $names.Split([char]0)) {
                if (-not $path) { continue }
                if (-not $files.ContainsKey($path) -or -not $classified.Add($path)) {
                    throw 'Classement de fichier incoherent.'
                }
                $count++
                $bytes += $files[$path].Length
            }
            if ($kind -eq 'Non suivis') { $untrackedCount = $count }
            Add-Report ('  {0} - {1} fichiers, {2} octets' -f $kind, $count, $bytes)
        }
        foreach ($path in $files.Keys) {
            if (-not $classified.Contains($path)) { throw 'Classement incomplet.' }
        }

        $step = 'controle final des operations et de l index'
        $headAfter = (Invoke-ReadOnlyGit @git -Arguments @('rev-parse', '--verify', 'HEAD^{commit}')).Trim()
        $headTextAfter = Read-GitPointer (Get-LocalItem (Join-Path $gitDir.FullName 'HEAD'))
        $indexAfter = Get-LocalItem $indexPath
        $markersAfter = @(Get-GitMarkers $gitDir.FullName $commonDir.FullName)
        $markers = @($markersBefore + $markersAfter | Sort-Object -Unique)
        Add-Report ('  Marqueurs observes - {0}' -f $(if ($markers.Count) { $markers -join ', ' } else { 'aucun' }))
        $active = [Math]::Max($activeBefore, (Get-ActiveGitCount))
        Add-Report ("  Maximum de processus Git observes sur le PC - $active")
        $indexChanged = ($null -eq $indexFile) -ne ($null -eq $indexAfter)
        if ($null -ne $indexFile -and $null -ne $indexAfter) {
            $indexChanged = ($indexLength -ne $indexAfter.Length -or $indexTime -ne $indexAfter.LastWriteTimeUtc)
        }
        $verdict = if ($uncertain -gt 0 -or $active -gt 0 -or $headAfter -cne $head -or
                       $headTextAfter -cne $headText -or $indexChanged) {
            'INCONNU'
        } elseif ($changed.Count -gt 0 -or $ahead -gt 0 -or $untrackedCount -gt 0 -or
                  $stashCount -gt 0 -or $markers.Count -gt 0) {
            'CONSERVER'
        } else {
            'CANDIDAT'
        }
        Add-Report ("  Verdict - $verdict")
    } catch {
        Add-Report ("  Mesure incomplete - $step")
        Add-Report '  Verdict - INCONNU'
    }
}

function Measure-Worktrees([string]$ProfilePath) {
    Add-Report '3. Worktrees Git'
    Add-Report 'Taille logique. Les donnees Git partagees externes sont exclues.'
    Add-Report 'Etat du worktree compare aux metadonnees de l index. Les contenus ne sont pas haches.'
    Add-Report 'Les refs remote-tracking ne sont pas rafraichies. Les fichiers ignores restent a inventorier avant retrait.'
    Add-Report 'Regles Git locales et fichier ignore utilisateur standard. Les exclusions personnalisees rendent la mesure inconnue.'

    $gitCommand = Get-Command git.exe -CommandType Application | Select-Object -First 1
    $gitPath = (Get-LocalItem $gitCommand.Source).FullName
    $xdg = if ($env:XDG_CONFIG_HOME) { Get-LocalPath $env:XDG_CONFIG_HOME } else { Join-Path $ProfilePath '.config' }
    $userGitConfigPaths = @((Join-Path $ProfilePath '.gitconfig'), (Join-Path $xdg 'git\config'))
    $userGitIgnore = Get-LocalItem (Join-Path $xdg 'git\ignore')
    if ($null -ne $userGitIgnore -and $userGitIgnore.PSIsContainer) { throw 'Fichier ignore indisponible.' }

    $expected = @('integrated-paper-campaign-20261025', 'p0-paper-storage-pr91',
                  'phase18-20-stabilization-20261016', 'pr90-native-preflight-3fadfff')
    $roots = @(
        @{ Path = (Join-Path $ProfilePath '.codex\worktrees'); Label = '%USERPROFILE%\.codex\worktrees' },
        @{ Path = 'C:\Dev\worktrees'; Label = 'C:\Dev\worktrees' }
    )
    foreach ($source in $roots) {
        Add-Report $source.Label
        $discovered = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $scan = @{ Skipped = 0 }
        try {
            $root = Get-LocalItem $source.Path
            if ($null -eq $root) { Add-Report 'Racine absente.'; continue }
            $firstLevel = @(Get-Children $root $scan)
            foreach ($first in $firstLevel) {
                if (Test-Reparse $first) { $scan.Skipped++; continue }
                if (-not $first.PSIsContainer -or $first.Name -ieq '.git') { continue }
                $candidates = @($first) + @(Get-Children $first $scan | Where-Object { $_.Name -ine '.git' })
                foreach ($candidate in $candidates) {
                    if (Test-Reparse $candidate) { $scan.Skipped++; continue }
                    if (-not $candidate.PSIsContainer) { continue }
                    $label = $candidate.FullName.Substring($root.FullName.TrimEnd('\').Length + 1)
                    try {
                        $gitMarker = Get-LocalItem (Join-Path $candidate.FullName '.git')
                        if ($null -eq $gitMarker) { continue }
                        [void]$discovered.Add($label)
                        Measure-GitWorktree $candidate $gitMarker $label
                    } catch {
                        [void]$discovered.Add($label)
                        Add-Report ("$label - INCONNU. Marqueur Git inaccessible ou ignore.")
                    }
                }
            }
        } catch {
            $scan.Skipped++
        }
        Add-Report ('Worktrees examines - {0}. Entrees ignorees ou inaccessibles - {1}' -f
            $discovered.Count, $scan.Skipped)
        if ($source.Label -eq 'C:\Dev\worktrees') {
            foreach ($name in $expected) {
                if (-not $discovered.Contains($name)) { Add-Report ("$name - INCONNU. Worktree non detecte.") }
            }
        }
    }
}

try {
    $profileDir = Get-LocalItem $env:USERPROFILE
    $localDir = Get-LocalItem $env:LOCALAPPDATA
    $ownProfile = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
    $ownLocal = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    if ($null -eq $profileDir -or $null -eq $localDir -or
        $profileDir.FullName -ine (Get-LocalPath $ownProfile) -or
        $localDir.FullName -ine (Get-LocalPath $ownLocal)) {
        throw 'Dossiers du compte courant indisponibles.'
    }
    $p21 = Get-LocalItem (Join-Path $localDir.FullName 'P21')
    if ($null -eq $p21 -or -not $p21.PSIsContainer) { throw 'Dossier de rapport indisponible.' }
} catch {
    throw 'STOP - Profil local ou dossier %LOCALAPPDATA%\P21 indisponible, redirige ou inaccessible.'
}

Add-Report ('HOMELAB UTILITE 02 - {0:u}' -f $nowUtc)
try { Measure-DxCache $localDir.FullName } catch { Add-Report 'Cache DX - mesure INCONNUE.' }
Add-Report ''
try { Measure-Visualizations $profileDir.FullName } catch { Add-Report 'Visualisations - mesure INCONNUE.' }
Add-Report ''
try { Measure-Worktrees $profileDir.FullName } catch { Add-Report 'Worktrees - mesure INCONNUE.' }
Add-Report ''
Add-Report '4. Preserver les VM Hyper-V Rustified R32/R33 et leurs dossiers. Perimetre non analyse.'
Add-Report 'FIN'

$name = 'HOMELAB_UTILITE_02_PC_ANALYSE_{0}_{1}.txt' -f $nowUtc.ToString('yyyyMMddTHHmmssZ'), [Guid]::NewGuid().ToString('N')
try {
    $p21 = Get-LocalItem $p21.FullName
    if ($null -eq $p21 -or -not $p21.PSIsContainer) { throw 'Dossier de rapport indisponible.' }
    $stream = [IO.File]::Open((Join-Path $p21.FullName $name), [IO.FileMode]::CreateNew,
                             [IO.FileAccess]::Write, [IO.FileShare]::Read)
    try {
        $writer = [IO.StreamWriter]::new($stream, [Text.UTF8Encoding]::new($false))
        try {
            foreach ($line in $report) { $writer.WriteLine($line) }
        } finally {
            $writer.Dispose()
        }
    } finally {
        $stream.Dispose()
    }
} catch {
    throw 'STOP - Ecriture du rapport impossible sous %LOCALAPPDATA%\P21.'
}

Write-Output ("Rapport - %LOCALAPPDATA%\P21\$name")
