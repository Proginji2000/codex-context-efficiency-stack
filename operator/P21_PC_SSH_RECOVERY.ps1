# Windows PowerShell 5.1. Recovery ONLY on an already hardened Windows P21 host.
# Default: read-only. -Apply: configure SCM recovery and start the existing service.
# Does not install OpenSSH, change sshd_config, keys, firewall, users or ACLs.
# Recheck firewall, per-user restrictions and access policy separately before -Apply.
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [System.Net.IPAddress]$TailIp,
    [switch]$Apply
)

$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'STOP: administrator console required.'
}
$ip = $TailIp.ToString()
if ($TailIp.AddressFamily -ne [System.Net.Sockets.AddressFamily]::InterNetwork) {
    throw 'STOP: IPv4 required.'
}
$bytes = $TailIp.GetAddressBytes()
if ($bytes[0] -ne 100 -or $bytes[1] -lt 64 -or $bytes[1] -gt 127) {
    throw 'STOP: expected Tailscale IPv4.'
}
if ((Get-Service Tailscale).Status -ne 'Running') {
    throw 'STOP: Tailscale is not running.'
}
$ts = @(tailscale ip -4)
if ($LASTEXITCODE -ne 0 -or $ts -notcontains $ip) {
    throw 'STOP: Tailscale IPv4 does not match.'
}
$svc = Get-CimInstance Win32_Service -Filter "Name='sshd'"
$exe = Join-Path $env:WINDIR 'System32\OpenSSH\sshd.exe'
if (-not $svc -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) {
    throw 'STOP: existing OpenSSH Server required.'
}
if ($svc.PathName.Trim('"') -ine $exe) {
    throw 'STOP: unexpected sshd command line; review service configuration.'
}
if ($svc.StartMode -ne 'Auto') {
    throw 'STOP: unexpected sshd startup mode; review before changing it.'
}
& $exe -t
if ($LASTEXITCODE -ne 0) { throw 'STOP: sshd -t failed.' }
$cfg = @(& $exe -T)
if ($LASTEXITCODE -ne 0) { throw 'STOP: sshd -T failed.' }
$listen = @($cfg | Where-Object { $_ -match '^listenaddress\s' })
if ($listen.Count -ne 1 -or $listen[0] -ne "listenaddress $($ip):22") {
    throw 'STOP: unexpected SSH listening address.'
}
foreach ($line in @('port 22','addressfamily inet','pubkeyauthentication yes','passwordauthentication no')) {
    if ($cfg -notcontains $line) { throw "STOP: expected effective setting absent: $line" }
}
'PASS: observed global SSH settings (per-user restrictions and firewall not verified).'
sc.exe qfailure sshd
if ($LASTEXITCODE -ne 0) { throw 'STOP: query recovery failed.' }
sc.exe qfailureflag sshd
if ($LASTEXITCODE -ne 0) { throw 'STOP: query failure flag failed.' }

if ($Apply) {
    sc.exe failure sshd reset= 86400 actions= restart/5000/restart/15000/restart/60000
    if ($LASTEXITCODE -ne 0) { throw 'STOP: recovery configuration failed.' }
    sc.exe failureflag sshd 1
    if ($LASTEXITCODE -ne 0) { throw 'STOP: failure flag configuration failed.' }
    if ((Get-Service sshd).Status -ne 'Running') { Start-Service sshd }
    Start-Sleep -Seconds 5
    sc.exe qfailure sshd
    if ($LASTEXITCODE -ne 0) { throw 'STOP: recovery verification failed.' }
    sc.exe qfailureflag sshd
    if ($LASTEXITCODE -ne 0) { throw 'STOP: failure flag verification failed.' }
}
$service = Get-Service sshd
$service | Select-Object Name,Status,StartType
$processes = @(Get-Process sshd -ErrorAction SilentlyContinue)
$listeners = @(Get-NetTCPConnection -State Listen -LocalPort 22 -ErrorAction SilentlyContinue |
    Where-Object { $_.OwningProcess -in $processes.Id })
$listeners | Select-Object LocalAddress,LocalPort,OwningProcess
if ($Apply) {
    if ($service.Status -ne 'Running' -or $listeners.Count -ne 1 -or $listeners[0].LocalAddress -ne $ip) {
        throw 'STOP: unexpected SSH runtime state; investigate locally.'
    }
    'PASS: SSH listening on intended Tailscale address; test actual connection from VM9501.'
} else {
    'CHECK ONLY: no changes made.'
}
