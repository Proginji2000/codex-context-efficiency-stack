[CmdletBinding()]
param([switch]$SkipStagedProfile)

$ErrorActionPreference = 'Stop'
$RepoRoot = Split-Path $PSScriptRoot -Parent
$CodexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
$AgentHome = Join-Path $CodexHome 'agents'
$ProfileAgentHome = Join-Path $CodexHome 'profiles\context-efficiency\agents'
$Timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$BackupRoot = Join-Path $CodexHome "backups\stack-refresh-$Timestamp"
$ConfigPath = Join-Path $CodexHome 'config.toml'
$GlobalAgentsPath = Join-Path $CodexHome 'AGENTS.md'

New-Item -ItemType Directory -Force -Path $CodexHome,$AgentHome,$BackupRoot | Out-Null

function Backup-IfExists([string]$Path) {
    if (Test-Path $Path -PathType Leaf) {
        $relative = $Path.Substring($CodexHome.Length).TrimStart('\','/')
        $target = Join-Path $BackupRoot $relative
        New-Item -ItemType Directory -Force -Path (Split-Path $target -Parent) | Out-Null
        Copy-Item $Path $target -Force
    }
}

Write-Host '=== Codex global stack update (October 2026) ==='
Write-Host "Codex home: $CodexHome"
Write-Host "Backup: $BackupRoot"

Backup-IfExists $ConfigPath
Backup-IfExists $GlobalAgentsPath

$roleNames = @('luna-low','luna-medium','luna-high','terra-medium','terra-high','ui-implementer','sol-high','sol-xhigh','astra-high','sol6-legacy-high','sol61-legacy-high')
foreach ($role in $roleNames) { Backup-IfExists (Join-Path $AgentHome "$role.toml") }

Copy-Item (Join-Path $RepoRoot 'templates\AGENTS.md') $GlobalAgentsPath -Force
foreach ($role in $roleNames) { Copy-Item (Join-Path $RepoRoot "templates\agents\$role.toml") (Join-Path $AgentHome "$role.toml") -Force }

if (-not (Test-Path $ConfigPath -PathType Leaf)) {
    "tool_output_token_limit = 4000`r`n`r`n" | Set-Content $ConfigPath -Encoding utf8
    Get-Content (Join-Path $RepoRoot 'templates\config.routing.snippet.toml') -Raw | Add-Content $ConfigPath -Encoding utf8
    Write-Host '[OK] Created config.toml with the routing stack.'
} elseif (-not (Select-String -LiteralPath $ConfigPath -Pattern '^\[agents\]\s*$' -Quiet)) {
    Add-Content $ConfigPath -Value "`r`n$(Get-Content (Join-Path $RepoRoot 'templates\config.routing.snippet.toml') -Raw)" -Encoding utf8
    Write-Host '[OK] Added complete [agents] routing configuration.'
}

$configRaw = Get-Content $ConfigPath -Raw
$missingBlocks = [ordered]@{
    'terra-medium' = @'

[agents.terra-medium]
description = "GPT-6.1 Terra Medium for scoped code fixes, everyday agentic coding, visual/UI tasks and bounded computer use."
config_file = "agents/terra-medium.toml"
'@
    'terra-high' = @'

[agents.terra-high]
description = "GPT-6.1 Terra High for difficult but bounded implementation/debugging or computer-use work before Sol."
config_file = "agents/terra-high.toml"
'@
    'ui-implementer' = @'

[agents.ui-implementer]
description = "Use automatically for frontend, UI, dashboards, visual design and responsive layouts. Loads frontend-design skill when installed."
config_file = "agents/ui-implementer.toml"
'@
    'sol-xhigh' = @'

[agents.sol-xhigh]
description = "GPT-6.2 Sol XHigh for difficult, bounded work that remains unresolved after Sol High. Use before Astra."
config_file = "agents/sol-xhigh.toml"
'@
    'sol6-legacy-high' = @'

[agents.sol6-legacy-high]
description = "Legacy GPT-6 Sol High retained for controlled A/B quota/performance tests or temporary compatibility fallback."
config_file = "agents/sol6-legacy-high.toml"
'@
    'sol61-legacy-high' = @'

[agents.sol61-legacy-high]
description = "Legacy GPT-6.1 Sol High for explicit comparison or manually authorized compatibility fallback. Never select for normal work."
config_file = "agents/sol61-legacy-high.toml"
'@
}
foreach ($lane in $missingBlocks.Keys) {
    if ($configRaw -notmatch ('(?m)^\[agents\.' + [regex]::Escape($lane) + '\]\s*$')) {
        Add-Content $ConfigPath -Value $missingBlocks[$lane] -Encoding utf8
        Write-Host "[OK] Added role block: $lane"
    }
}

if (-not $SkipStagedProfile) {
    New-Item -ItemType Directory -Force -Path $ProfileAgentHome | Out-Null
    $profileConfig = Join-Path $CodexHome 'context-efficiency.config.toml'
    Copy-Item (Join-Path $RepoRoot 'templates\context-efficiency.config.toml') $profileConfig -Force
    foreach ($role in $roleNames) { Copy-Item (Join-Path $RepoRoot "templates\agents\$role.toml") (Join-Path $ProfileAgentHome "$role.toml") -Force }
    if (-not (Select-String -LiteralPath $profileConfig -Pattern '^\[agents\.sol61-legacy-high\]\s*$' -Quiet)) {
        $profileRoleBlock = $missingBlocks['sol61-legacy-high'].Replace('"agents/', '"profiles/context-efficiency/agents/')
        Add-Content $profileConfig -Value $profileRoleBlock -Encoding utf8
    }
    Write-Host '[OK] Refreshed opt-in staged profile.'
}

Write-Host '[OK] Global AGENTS and role files refreshed.'
Write-Host '[INFO] Existing project-local .codex/config.toml files are intentionally untouched.'
Write-Host '[INFO] Restart Codex to load new role definitions.'
Write-Host "[INFO] Verify from this repository with: powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\scripts\verify-stack.ps1"
