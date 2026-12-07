import importlib.util
import json
from pathlib import Path
import sys
import tempfile
import unittest
from datetime import datetime, timezone
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "p21-storage-collect.py"
SPEC = importlib.util.spec_from_file_location("storage_collect", SCRIPT)
COLLECTOR = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(COLLECTOR)


def remote(code):
    return (sys.executable, "-c", code)


class StorageCollectTest(unittest.TestCase):
    def test_measurements_and_closed_stdin(self):
        code = ("import sys; assert sys.stdin.read() == ''; "
                "print('{\"pc_c\":2147483648,\"wsl\":536870912}')")
        measurements = COLLECTOR.collect(remote(code))
        self.assertEqual(measurements["pc_c"]["free_gib"], 2)
        self.assertEqual(measurements["wsl"]["size_gib"], 0.5)
        timestamp = measurements["pc_c"]["timestamp"]
        self.assertEqual(measurements["wsl"]["timestamp"], timestamp)
        self.assertEqual(datetime.fromisoformat(timestamp).tzinfo, timezone.utc)

    def test_invalid_or_missing_measurement_is_omitted(self):
        for payload in ('{"pc_c":0}', '{"pc_c":0,"wsl":true}', '{"pc_c":0,"wsl":-1}',
                        '{"pc_c":0,"wsl":1.5}', '{"pc_c":0,"wsl":9223372036854775808}'):
            with self.subTest(payload=payload):
                result = COLLECTOR.collect(remote(f"print({payload!r})"))
                self.assertEqual(set(result), {"pc_c"})
                self.assertEqual(result["pc_c"]["free_gib"], 0)

    def test_failure_does_not_reuse_previous_measurements(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "mesures.json"
            output.write_text('{"measurements":{"old":{}}}', encoding="utf-8")
            COLLECTOR.main(
                ["--output", str(output)],
                command=remote("print('{\"pc_c\":1}'); raise SystemExit(1)"),
            )
            self.assertEqual(json.loads(output.read_text()), {"measurements": {}})
            self.assertEqual(list(output.parent.iterdir()), [output])

    def test_missing_command_invalid_json_and_timeout(self):
        self.assertEqual(COLLECTOR.collect(("/nonexistent/p21-ssh",)), {})
        self.assertEqual(COLLECTOR.collect(remote("print('bad json')")), {})
        self.assertEqual(COLLECTOR.collect(remote("import time; time.sleep(2)"), timeout=0.1), {})

    def test_failed_replace_preserves_previous_file(self):
        with tempfile.TemporaryDirectory() as directory:
            output = Path(directory) / "mesures.json"
            output.write_text("previous", encoding="utf-8")
            with patch.object(COLLECTOR.os, "replace", side_effect=OSError):
                with self.assertRaises(OSError):
                    COLLECTOR.write_measurements(output, {})
            self.assertEqual(output.read_text(), "previous")
            self.assertEqual(list(output.parent.iterdir()), [output])


if __name__ == "__main__":
    unittest.main()
