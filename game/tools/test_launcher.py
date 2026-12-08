import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch
import launcher


class LauncherTests(unittest.TestCase):
    def test_package_health_reports_missing_components(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            missing = launcher.inspect_package(root)
            self.assertIn("DvorLauncher.exe", missing)
            for name in launcher.REQUIRED:
                (root / name).write_bytes(b"ok")
            self.assertEqual(launcher.inspect_package(root), [])

    def test_self_test_accepts_complete_package(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for name in launcher.REQUIRED:
                (root / name).write_bytes(b"valid")
            self.assertEqual(launcher.self_test(root), 0)

    def test_self_test_is_safe_without_console_stdout(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for name in launcher.REQUIRED:
                (root / name).write_bytes(b"valid")
            with patch.object(launcher.sys, "stdout", None):
                self.assertEqual(launcher.self_test(root), 0)

    def test_build_number_fails_safe(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            self.assertEqual(launcher.build_number(root), 0)
            (root / "build_number.txt").write_text("12")
            self.assertEqual(launcher.build_number(root), 12)
            (root / "build_number.txt").write_text("invalid")
            self.assertEqual(launcher.build_number(root), 0)

    def test_health_file_is_atomic_and_contains_runtime_state(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            launcher.write_health(root, "game_running", 1234)
            import json
            data = json.loads((root / "launcher-health.json").read_text(encoding="utf-8"))
            self.assertEqual(data["status"], "game_running")
            self.assertEqual(data["game_pid"], 1234)
            self.assertTrue(data["game_running"])


if __name__ == "__main__":
    unittest.main()
