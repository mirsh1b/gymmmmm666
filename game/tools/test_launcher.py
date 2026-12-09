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

    def test_standalone_launcher_uses_writable_user_install_directory(self):
        with tempfile.TemporaryDirectory() as folder:
            base = Path(folder)
            downloads = base / "Downloads"
            downloads.mkdir()
            (downloads / "DvorLauncher.exe").write_bytes(b"launcher")
            app_data = base / "AppData" / "Local"
            result = launcher.resolve_install_root(downloads, local_app_data=app_data)
            self.assertEqual(result, (app_data / "DVOR").resolve())
            self.assertFalse((downloads / "Dvor.exe").exists())

    def test_partial_existing_game_is_repaired_in_place(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "Dvor.pck").write_bytes(b"partial install")
            self.assertEqual(launcher.resolve_install_root(root, local_app_data=root / "AppData"), root.resolve())

    def test_complete_existing_game_stays_in_its_current_directory(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for name in launcher.REQUIRED:
                (root / name).write_bytes(b"valid")
            self.assertEqual(launcher.resolve_install_root(root, local_app_data=root / "AppData"), root.resolve())

    def test_updater_command_enables_first_install_mode(self):
        command = launcher.updater_command(Path("DvorUpdater.exe"), Path("C:/Games/DVOR"), 123, "release-tag", install=True)
        self.assertEqual(command[-1], "--install")
        self.assertIn("--root", command)
        regular = launcher.updater_command(Path("DvorUpdater.exe"), Path("C:/Games/DVOR"), 123, "release-tag")
        self.assertNotIn("--install", regular)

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

    def test_clean_install_label_does_not_claim_build_zero_is_installed(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            self.assertEqual(launcher.format_build_label(root, install=True), "Игра не установлена")
            self.assertEqual(
                launcher.format_build_label(root, latest_build=412, install=True),
                "Игра не установлена   ·   Доступна сборка: 412")

    def test_installed_build_label_shows_current_and_latest_versions(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "build_number.txt").write_text("399", encoding="ascii")
            self.assertEqual(
                launcher.format_build_label(root, latest_build=412),
                "Установленная сборка: 399   ·   Последняя: 412")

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
