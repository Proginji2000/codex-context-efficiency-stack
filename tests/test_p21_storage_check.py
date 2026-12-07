from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack, redirect_stderr, redirect_stdout
from datetime import datetime, timedelta, timezone
import importlib.util
import io
import json
import os
from pathlib import Path
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "p21-storage-check.py"
SPEC = importlib.util.spec_from_file_location("p21_storage_check", SCRIPT)
storage = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(storage)
NOW = datetime(2026, 12, 7, 12, tzinfo=timezone.utc)


class StorageCheckTests(unittest.TestCase):
    def setUp(self):
        contexts = ExitStack()
        self.addCleanup(contexts.close)
        self.tmp = Path(contexts.enter_context(tempfile.TemporaryDirectory()))
        self.input = self.tmp / "input.json"
        self.state = self.tmp / "state.json"
        self.config = json.loads(storage.DEFAULT_CONFIG.read_text(encoding="utf-8"))
        self.config_path = self.tmp / "config.json"
        self.measurements = {
            "thin_pool": {"data_pct": 45, "metadata_pct": 31},
            "host_root": {"used_pct": 52},
            "backup_ssd": {"used_pct": 41},
            "pc_c": {"free_gib": 214},
            "wsl": {"size_gib": 42},
        }
        for values in self.measurements.values():
            values["timestamp"] = NOW.isoformat().replace("+00:00", "Z")
        self.save_input()
        self.fs = SimpleNamespace(
            f_blocks=100 * storage.GIB, f_bfree=44 * storage.GIB,
            f_bavail=40 * storage.GIB, f_frsize=1, f_files=1000, f_ffree=850,
        )
        self.ismount = contexts.enter_context(patch.object(os.path, "ismount", return_value=True))
        self.statvfs = contexts.enter_context(patch.object(os, "statvfs", return_value=self.fs))
        clock = contexts.enter_context(patch.object(storage, "datetime", wraps=datetime))
        clock.now.return_value = NOW

    def save_input(self):
        self.input.write_text(json.dumps({"measurements": self.measurements}), encoding="utf-8")

    def save_config(self):
        self.config_path.write_text(json.dumps(self.config), encoding="utf-8")

    def invoke(self, *args, with_input=True):
        argv = ["--input", str(self.input)] if with_input else []
        stdout, stderr = io.StringIO(), io.StringIO()
        with redirect_stdout(stdout), redirect_stderr(stderr):
            try:
                code = storage.main([*argv, *map(str, args)])
            except SystemExit as exc:
                code = exc.code
        self.assertEqual(stderr.getvalue() == "", code != 4)
        return code, json.loads(stdout.getvalue()) if stdout.getvalue() else None

    def check(self, report, target, metric):
        return next(
            check for check in report["checks"]
            if check.get("target") == target and check["metric"] == metric
        )

    def test_healthy_default_and_read_only(self):
        before = self.input.read_bytes()
        code, report = self.invoke()
        self.assertEqual((code, report["status"]), (0, "OK"))
        self.assertEqual(len(report["checks"]), 8)
        self.assertTrue(all(check["status"] == "OK" for check in report["checks"]))
        self.assertNotIn("changed", report)
        self.assertEqual(list(self.tmp.iterdir()), [self.input])
        self.assertEqual(self.input.read_bytes(), before)
        self.statvfs.assert_called_once_with("/")

    def test_vm9501_free_space_strict_bounds(self):
        for gib, offset, expected in (
            (15, 0, "OK"), (15, -1, "WARN"), (8, 0, "WARN"), (8, -1, "STOP")
        ):
            with self.subTest(gib=gib, offset=offset):
                self.fs.f_bavail = gib * storage.GIB + offset
                code, report = self.invoke()
                self.assertEqual(self.check(report, "vm9501", "free_gib")["status"], expected)
                self.assertEqual(code, {"OK": 0, "WARN": 1, "STOP": 2}[expected])

    def test_vm9501_inode_strict_bounds(self):
        for used, expected in ((700, "OK"), (701, "WARN"), (850, "WARN"), (851, "STOP")):
            with self.subTest(used=used):
                self.fs.f_ffree = self.fs.f_files - used
                _, report = self.invoke()
                self.assertEqual(self.check(report, "vm9501", "inodes_pct")["status"], expected)

    def test_external_thresholds_and_exact_bounds(self):
        for target, metric, cases in (
            ("thin_pool", "data_pct", ((70, "OK"), (70.1, "WARN"), (85, "WARN"), (85.1, "STOP"))),
            ("thin_pool", "metadata_pct", ((60, "OK"), (60.1, "WARN"), (75, "WARN"), (75.1, "STOP"))),
            ("host_root", "used_pct", ((70, "OK"), (70.1, "WARN"), (85, "WARN"), (85.1, "STOP"))),
            ("backup_ssd", "used_pct", ((70, "OK"), (70.1, "WARN"), (85, "WARN"), (85.1, "STOP"))),
            ("pc_c", "free_gib", ((200, "OK"), (199.9, "WARN"), (100, "WARN"), (99.9, "STOP"))),
            ("wsl", "size_gib", ((60, "OK"), (60.1, "WARN"), (150, "WARN"))),
        ):
            baseline = self.measurements[target][metric]
            for value, expected in cases:
                with self.subTest(target=target, metric=metric, value=value):
                    self.measurements[target][metric] = value
                    self.save_input()
                    code, report = self.invoke()
                    self.assertEqual(self.check(report, target, metric)["status"], expected)
                    self.assertEqual(code, {"OK": 0, "WARN": 1, "STOP": 2}[expected])
            self.measurements[target][metric] = baseline

    def test_external_decimal_beyond_binary_float_precision(self):
        self.input.write_text(
            self.input.read_text(encoding="utf-8").replace('"used_pct": 52', '"used_pct": 70.000000000000001'),
            encoding="utf-8",
        )
        code, report = self.invoke()
        self.assertEqual(code, 1)
        self.assertEqual(self.check(report, "host_root", "used_pct")["status"], "WARN")

    def test_local_mount_override_and_used_percentage(self):
        self.config["targets"]["host_root"]["mount"] = "/example"
        self.measurements["host_root"]["used_pct"] = 100
        self.save_config()
        self.save_input()
        code, report = self.invoke("--config", self.config_path)
        self.assertEqual(code, 0)
        self.statvfs.assert_any_call("/example")
        self.assertAlmostEqual(self.check(report, "host_root", "used_pct")["value"], 100 * 56 / 96)

    def test_missing_input_or_target(self):
        code, report = self.invoke(with_input=False)
        self.assertEqual((code, report["status"]), (3, "UNKNOWN"))
        self.assertEqual(self.check(report, "host_root", "used_pct")["reason"], "input_missing")
        del self.measurements["host_root"]
        self.save_input()
        code, report = self.invoke()
        self.assertEqual(code, 3)
        self.assertEqual(self.check(report, "host_root", "used_pct")["reason"], "measurement_missing")

    def test_unreadable_input(self):
        with patch.object(Path, "open", side_effect=PermissionError):
            measurements, reason = storage.read_input(self.input)
        self.assertEqual((measurements, reason), ({}, "input_unreadable"))
        code, report = self.invoke("--input", self.tmp / "absent", with_input=False)
        self.assertEqual(code, 3)
        self.assertEqual(self.check(report, "host_root", "used_pct")["reason"], "input_unreadable")

    def test_invalid_input_documents(self):
        for document in (b"{", b"[]", b'{"measurements":[]}', b"\xff", b'{"a":1,"a":2}'):
            with self.subTest(document=document):
                self.input.write_bytes(document)
                code, report = self.invoke()
                self.assertEqual(code, 3)
                self.assertEqual(self.check(report, "host_root", "used_pct")["reason"], "input_invalid")

    def test_missing_or_incoherent_external_metric(self):
        del self.measurements["thin_pool"]["data_pct"]
        for invalid in (False, None, -1, 101, "10", float("nan"), float("inf")):
            with self.subTest(invalid=invalid):
                self.measurements["thin_pool"]["metadata_pct"] = invalid
                self.save_input()
                code, report = self.invoke()
                self.assertEqual(code, 3)
                self.assertEqual(self.check(report, "thin_pool", "data_pct")["reason"], "measurement_missing")
                self.assertEqual(self.check(report, "thin_pool", "metadata_pct")["reason"], "measurement_invalid")

    def test_unmounted_or_unreadable_local_mount(self):
        self.ismount.return_value = False
        code, report = self.invoke()
        self.assertEqual(code, 3)
        self.assertEqual(self.check(report, "vm9501", "free_gib")["reason"], "mount_unavailable")
        self.statvfs.assert_not_called()
        self.ismount.return_value = True
        self.statvfs.side_effect = OSError
        code, report = self.invoke()
        self.assertEqual(code, 3)
        self.assertEqual(self.check(report, "vm9501", "free_gib")["reason"], "mount_unreadable")

    def test_incoherent_local_counters(self):
        self.fs.f_bavail = self.fs.f_blocks + 1
        self.fs.f_files = 0
        code, report = self.invoke()
        self.assertEqual(code, 3)
        for metric in ("free_gib", "inodes_pct"):
            self.assertEqual(self.check(report, "vm9501", metric)["reason"], "statvfs_invalid")

    def test_timestamp_expiry_and_exact_boundary(self):
        self.config["max_age_seconds"] = 60
        self.save_config()
        for age, expected in ((60, "OK"), (60.000001, "UNKNOWN"), (0, "OK")):
            with self.subTest(age=age):
                timestamp = (NOW - timedelta(seconds=age)).astimezone(timezone(timedelta(hours=1)))
                self.measurements["host_root"]["timestamp"] = timestamp.isoformat()
                self.save_input()
                _, report = self.invoke("--config", self.config_path)
                check = self.check(report, "host_root", "used_pct")
                self.assertEqual(check["status"], expected)
                if expected == "UNKNOWN":
                    self.assertEqual(check["reason"], "measurement_expired")
                self.assertEqual(self.check(report, "backup_ssd", "used_pct")["status"], "OK")

    def test_invalid_or_future_timestamp(self):
        for timestamp, reason in (
            (None, "timestamp_invalid"),
            ("garbage", "timestamp_invalid"),
            ("2026-12-07T12:00:00", "timestamp_invalid"),
            ((NOW + timedelta(microseconds=1)).isoformat(), "timestamp_future"),
        ):
            with self.subTest(timestamp=timestamp):
                self.measurements["pc_c"]["timestamp"] = timestamp
                self.save_input()
                code, report = self.invoke()
                self.assertEqual(code, 3)
                self.assertEqual(self.check(report, "pc_c", "free_gib")["reason"], reason)

    def test_status_precedence(self):
        del self.measurements["backup_ssd"]
        self.fs.f_bavail = 9 * storage.GIB
        self.save_input()
        code, report = self.invoke()
        self.assertEqual((code, report["status"]), (3, "UNKNOWN"))
        self.assertEqual(self.check(report, "vm9501", "free_gib")["status"], "WARN")
        self.fs.f_bavail = 7 * storage.GIB
        self.fs.f_files = 0
        code, report = self.invoke()
        self.assertEqual((code, report["status"]), (2, "STOP"))

    def test_state_changes_only_when_global_status_changes(self):
        with patch.object(os, "replace", wraps=os.replace) as replace:
            for free, status, changed in (
                (40, "OK", False), (35, "OK", False), (14, "WARN", True),
                (13, "WARN", False), (7, "STOP", True), (40, "OK", True),
            ):
                with self.subTest(free=free):
                    self.fs.f_bavail = free * storage.GIB
                    _, report = self.invoke("--state", self.state)
                    self.assertEqual((report["status"], report["changed"]), (status, changed))
                    self.assertEqual(json.loads(self.state.read_bytes()), {"status": status})
            self.assertEqual(replace.call_count, 4)
        self.assertEqual(set(self.tmp.iterdir()), {self.input, self.state})

    def test_state_serializes_same_transition(self):
        storage.update_state(self.state, "OK")
        with ThreadPoolExecutor(max_workers=2) as pool:
            changed = list(pool.map(lambda status: storage.update_state(self.state, status), ["WARN", "WARN"]))
        self.assertCountEqual(changed, [False, True])
        self.assertEqual(json.loads(self.state.read_bytes()), {"status": "WARN"})

    def test_state_failures_preserve_previous_file(self):
        self.invoke("--state", self.state)
        before = self.state.read_bytes()
        self.fs.f_bavail = 14 * storage.GIB
        with patch.object(os, "replace", side_effect=OSError):
            code, report = self.invoke("--state", self.state)
        self.assertEqual((code, report["changed"]), (3, False))
        self.assertEqual(self.state.read_bytes(), before)
        self.assertEqual(set(self.tmp.iterdir()), {self.input, self.state})
        self.state.write_text('{"status":[]}', encoding="utf-8")
        self.fs.f_bavail = 7 * storage.GIB
        code, report = self.invoke("--state", self.state)
        self.assertEqual((code, report["changed"]), (2, False))
        self.assertEqual(report["checks"][-1]["reason"], "state_unavailable")
        self.assertEqual(self.state.read_text(encoding="utf-8"), '{"status":[]}')

    def test_preflight_exact_boundary_and_stop(self):
        for offset, expected in ((-1, "STOP"), (0, "OK"), (1, "OK")):
            self.fs.f_bavail = 28 * storage.GIB + offset
            code, report = self.invoke("--preflight", "--need-gib", 10)
            self.assertEqual(code, {"STOP": 2, "OK": 0}[expected])
            self.assertEqual(self.check(report, "vm9501", "preflight")["status"], expected)

    def test_preflight_unknown_when_free_space_unavailable(self):
        self.statvfs.side_effect = OSError
        code, report = self.invoke("--preflight", "--need-gib", 10)
        self.assertEqual(code, 3)
        self.assertEqual(self.check(report, "vm9501", "preflight")["status"], "UNKNOWN")

    def test_preflight_decimal_and_configured_remote_target(self):
        self.config["preflight_target"] = "pc_c"
        self.save_config()
        for value, expected in ((100.2, "OK"), (100.199, "STOP")):
            self.measurements["pc_c"]["free_gib"] = value
            self.save_input()
            _, report = self.invoke("--config", self.config_path, "--preflight", "--need-gib", "0.1")
            self.assertEqual(self.check(report, "pc_c", "preflight")["status"], expected)

    def test_usage_errors_exit_four(self):
        for args in (
            ("--unrecognized",), ("--preflight",), ("--need-gib", 5),
            ("--preflight", "--need-gib", "-1"), ("--preflight", "--need-gib", "NaN"),
            ("--preflight", "--need-gib", "bad"), ("--state", self.input),
            ("--config", self.tmp / "absent-config"),
        ):
            with self.subTest(args=args):
                self.assertEqual(self.invoke(*args), (4, None))


if __name__ == "__main__":
    unittest.main()
