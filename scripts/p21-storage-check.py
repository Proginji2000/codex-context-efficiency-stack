#!/usr/bin/env python3
"""Supervision P21 du stockage. Une ligne JSON, mesures locales ou importées."""

import argparse
from datetime import datetime, timezone
from decimal import Decimal, InvalidOperation
import fcntl
from fractions import Fraction
import json
import math
import os
from pathlib import Path
import stat
import sys
import tempfile


GIB = 2**30
DEFAULT_CONFIG = Path(__file__).with_name("p21-storage-thresholds.json")
EXIT_CODES = {"OK": 0, "WARN": 1, "STOP": 2, "UNKNOWN": 3}
STATUS_PRIORITY = {"OK": 0, "WARN": 1, "UNKNOWN": 2, "STOP": 3}
LOCAL_METRICS = {"free_gib", "used_pct", "inodes_pct"}
PERCENT_METRICS = {"used_pct", "inodes_pct", "data_pct", "metadata_pct"}
METRICS = PERCENT_METRICS | {"free_gib", "size_gib"}


class ArgumentParser(argparse.ArgumentParser):
    def error(self, message):
        self.print_usage(sys.stderr)
        self.exit(4, f"{self.prog}: {message}\n")


def unique_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("Clé JSON dupliquée")
        result[key] = value
    return result


def read_json(path):
    if not stat.S_ISREG(path.stat().st_mode):
        raise ValueError("Fichier ordinaire requis")
    with path.open(encoding="utf-8") as source:
        try:
            return json.load(source, parse_float=Decimal, object_pairs_hook=unique_keys)
        except InvalidOperation as exc:
            raise ValueError("Nombre JSON invalide") from exc


def valid_number(value, metric):
    if type(value) is Decimal:
        if not value.is_finite():
            return False
        approximate = float(value)
        if not math.isfinite(approximate) or (value and not approximate):
            return False
    elif type(value) is not int:
        return False
    return value >= 0 and (metric not in PERCENT_METRICS or value <= 100)


def load_config(path):
    config = read_json(path)
    if not isinstance(config, dict):
        raise ValueError("Configuration JSON invalide")
    max_age = config.get("max_age_seconds")
    if type(max_age) is not int or max_age <= 0:
        raise ValueError("max_age_seconds doit être un entier positif")
    targets = config.get("targets")
    if not isinstance(targets, dict) or not targets:
        raise ValueError("targets doit contenir au moins une cible")

    for target, spec in targets.items():
        if not target or not isinstance(spec, dict):
            raise ValueError("Cible invalide")
        mount = spec.get("mount")
        if "mount" in spec and (
            not isinstance(mount, str) or not os.path.isabs(mount) or "\0" in mount
        ):
            raise ValueError(f"{target}: mount doit être un chemin absolu")
        metrics = spec.get("metrics")
        if not isinstance(metrics, dict) or not metrics:
            raise ValueError(f"{target}: metrics doit contenir au moins une mesure")
        allowed_metrics = LOCAL_METRICS if mount is not None else METRICS
        for metric, limits in metrics.items():
            if metric not in allowed_metrics or not isinstance(limits, dict):
                raise ValueError(f"{target}.{metric}: mesure invalide")
            warn = limits.get("warn")
            if not valid_number(warn, metric):
                raise ValueError(f"{target}.{metric}: seuil WARN invalide")
            if "stop" in limits:
                stop = limits["stop"]
                if not valid_number(stop, metric) or crosses(warn, stop, metric):
                    raise ValueError(f"{target}.{metric}: seuil STOP invalide")

    preflight_target = config.get("preflight_target")
    if "preflight_target" in config and (
        not isinstance(preflight_target, str)
        or preflight_target not in targets
        or "stop" not in targets[preflight_target]["metrics"].get("free_gib", {})
    ):
        raise ValueError("preflight_target doit avoir un seuil STOP pour free_gib")
    return config


def crosses(value, limit, metric):
    return value < limit if metric == "free_gib" else value > limit


def local_measurements(mount):
    try:
        if not os.path.ismount(mount):
            return {}, "mount_unavailable"
        fs = os.statvfs(mount)
    except OSError:
        return {}, "mount_unreadable"

    values = {}
    if 0 <= fs.f_bavail <= fs.f_bfree <= fs.f_blocks and fs.f_blocks > 0:
        if fs.f_frsize > 0:
            values["free_gib"] = Fraction(fs.f_bavail * fs.f_frsize, GIB)
        used = fs.f_blocks - fs.f_bfree
        if used + fs.f_bavail > 0:
            values["used_pct"] = Fraction(100 * used, used + fs.f_bavail)
    if 0 <= fs.f_ffree <= fs.f_files and fs.f_files > 0:
        values["inodes_pct"] = Fraction(100 * (fs.f_files - fs.f_ffree), fs.f_files)
    return values, None


def read_input(path):
    if path is None:
        return {}, "input_missing"
    try:
        payload = read_json(path)
    except OSError:
        return {}, "input_unreadable"
    except (ValueError, RecursionError):
        return {}, "input_invalid"
    if not isinstance(payload, dict) or not isinstance(payload.get("measurements"), dict):
        return {}, "input_invalid"
    return payload["measurements"], None


def remote_measurements(measurements, target, now, max_age):
    if target not in measurements:
        return {}, "measurement_missing"
    values = measurements[target]
    if not isinstance(values, dict):
        return {}, "measurement_invalid"
    timestamp = values.get("timestamp")
    if not isinstance(timestamp, str):
        return {}, "timestamp_invalid"
    if timestamp.endswith("Z"):
        timestamp = timestamp[:-1] + "+00:00"
    try:
        collected = datetime.fromisoformat(timestamp)
        if collected.utcoffset() is None:
            return {}, "timestamp_invalid"
        age = (now - collected).total_seconds()
    except (ValueError, OverflowError):
        return {}, "timestamp_invalid"
    if age < 0:
        return {}, "timestamp_future"
    if age > max_age:
        return {}, "measurement_expired"
    return values, None


def metric_status(value, metric, limits):
    if "stop" in limits and crosses(value, limits["stop"], metric):
        return "STOP"
    if crosses(value, limits["warn"], metric):
        return "WARN"
    return "OK"


def json_number(value):
    return value if type(value) is int else float(value)


def collect_checks(config, measurements, input_error, now, need_gib):
    checks = []
    for target, spec in config["targets"].items():
        local = "mount" in spec
        if local:
            values, error = local_measurements(spec["mount"])
        elif input_error:
            values, error = {}, input_error
        else:
            values, error = remote_measurements(
                measurements, target, now, config["max_age_seconds"]
            )
        for metric, limits in spec["metrics"].items():
            value = values.get(metric)
            reason = error
            if reason is None and metric not in values:
                reason = "statvfs_invalid" if local else "measurement_missing"
            if reason is None and not local and not valid_number(value, metric):
                reason = "measurement_invalid"

            check = {"target": target, "metric": metric}
            if reason:
                check.update(status="UNKNOWN", reason=reason)
            else:
                check.update(status=metric_status(value, metric, limits), value=json_number(value))
            checks.append(check)

            if need_gib is not None and target == config["preflight_target"] and metric == "free_gib":
                preflight = {"target": target, "metric": "preflight", "status": "UNKNOWN"}
                if reason:
                    preflight["reason"] = reason
                else:
                    required = 2 * Fraction(need_gib) + Fraction(limits["stop"])
                    preflight.update(
                        status="STOP" if crosses(value, required, metric) else "OK",
                        value=json_number(value),
                        need_gib=json_number(need_gib),
                        reserve_gib=json_number(limits["stop"]),
                    )
                checks.append(preflight)
    return checks


def write_state(path, status):
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", encoding="utf-8", dir=path.parent, prefix=".p21-storage-", delete=False
        ) as stream:
            temporary = Path(stream.name)
            json.dump({"status": status}, stream, separators=(",", ":"))
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
        temporary = None
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def update_state(path, status):
    # Verrouiller le répertoire permet de sérialiser l'accès malgré le remplacement.
    directory = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
    try:
        fcntl.flock(directory, fcntl.LOCK_EX)
        if path.is_symlink():
            raise ValueError("Le fichier d'état est un lien symbolique")
        try:
            previous = read_json(path)
        except FileNotFoundError:
            write_state(path, status)
            return False
        if (
            not isinstance(previous, dict) or set(previous) != {"status"}
            or not isinstance(previous["status"], str)
            or previous["status"] not in EXIT_CODES
        ):
            raise ValueError("Fichier d'état invalide")
        changed = previous["status"] != status
        if changed:
            write_state(path, status)
        return changed
    finally:
        os.close(directory)


def main(argv=None):
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG)
    parser.add_argument("--input", type=Path)
    parser.add_argument("--state", type=Path)
    parser.add_argument("--preflight", action="store_true")
    parser.add_argument("--need-gib")
    args = parser.parse_args(argv)
    if args.preflight != (args.need_gib is not None):
        parser.error("--preflight et --need-gib doivent être utilisés ensemble")

    need_gib = None
    if args.preflight:
        try:
            need_gib = Decimal(args.need_gib)
        except InvalidOperation:
            parser.error("--need-gib doit être un nombre positif ou nul")
        if not valid_number(need_gib, "free_gib"):
            parser.error("--need-gib doit être un nombre fini, positif ou nul")

    try:
        config = load_config(args.config)
        if args.state is not None and any(
            os.path.realpath(args.state) == os.path.realpath(source)
            for source in (args.config, args.input) if source is not None
        ):
            parser.error("--state doit être distinct de --config et --input")
    except (OSError, ValueError, RecursionError) as exc:
        parser.error(f"Configuration invalide ({exc})")
    if args.preflight and "preflight_target" not in config:
        parser.error("--preflight requiert preflight_target dans la configuration")

    measurements, input_error = read_input(args.input)
    checks = collect_checks(config, measurements, input_error, datetime.now(timezone.utc), need_gib)
    status = max((check["status"] for check in checks), key=STATUS_PRIORITY.__getitem__)
    output = {"status": status, "checks": checks}
    if args.state is not None:
        try:
            output["changed"] = update_state(args.state, status)
        except (OSError, ValueError, RecursionError):
            checks.append(
                {"target": "state", "metric": "status", "status": "UNKNOWN", "reason": "state_unavailable"}
            )
            output.update(status="STOP" if status == "STOP" else "UNKNOWN", changed=False)

    print(json.dumps(output, separators=(",", ":")))
    return EXIT_CODES[output["status"]]


if __name__ == "__main__":
    raise SystemExit(main())
