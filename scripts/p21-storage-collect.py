#!/usr/bin/env python3
"""Collecte en lecture seule du stockage du PC pour p21-storage-check."""

import argparse
import base64
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import subprocess
import tempfile


POWERSHELL = r"""
$ErrorActionPreference = 'Stop'
$values = @{}
try {
    $values['pc_c'] = ([IO.DriveInfo]::new('C:\')).AvailableFreeSpace
} catch {}
try {
    $distro = @(Get-ChildItem -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss' |
        Get-ItemProperty | Where-Object { $_.DistributionName -ceq 'p21-ubuntu' })
    if ($distro.Count -eq 1) {
        $vhdx = [IO.Path]::Combine($distro[0].BasePath, 'ext4.vhdx')
        $values['wsl'] = ([IO.FileInfo]::new($vhdx)).Length
    }
} catch {}
ConvertTo-Json -InputObject $values -Compress
"""
SSH_COMMAND = (
    "ssh", "-nT", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8",
    "-o", "ConnectionAttempts=1", "-o", "StrictHostKeyChecking=yes",
    "-o", "UpdateHostKeys=no", "-o", "ControlPath=none", "-o", "ClearAllForwardings=yes",
    "pc-principal", "powershell.exe", "-NoLogo", "-NoProfile", "-NonInteractive",
    "-EncodedCommand", base64.b64encode(POWERSHELL.encode("utf-16le")).decode("ascii"),
)


def collect(command=SSH_COMMAND, timeout=20):
    """Omet chaque mesure invalide et toute sortie d'une commande en échec."""
    measurements = {}
    try:
        result = subprocess.run(
            command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL, timeout=timeout, check=True,
        )
        values = json.loads(result.stdout.decode("utf-8-sig"))
    except (OSError, ValueError, RecursionError, subprocess.SubprocessError):
        return measurements
    if not isinstance(values, dict):
        return measurements

    timestamp = datetime.now(timezone.utc).isoformat()
    for target, metric in (("pc_c", "free_gib"), ("wsl", "size_gib")):
        value = values.get(target)
        if type(value) is int and 0 <= value < 2**63:
            measurements[target] = {"timestamp": timestamp, metric: value / 2**30}
    return measurements


def write_measurements(path, measurements):
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", dir=path.parent, prefix=".mesures-", delete=False
        ) as stream:
            temporary = Path(stream.name)
            json.dump({"measurements": measurements}, stream, separators=(",", ":"))
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
        temporary = None
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def main(argv=None, command=SSH_COMMAND):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=Path("mesures.json"))
    args = parser.parse_args(argv)
    write_measurements(args.output, collect(command))


if __name__ == "__main__":
    main()
