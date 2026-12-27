import base64
import hashlib
import json
import struct
import tempfile
from pathlib import Path
import unittest
from unittest.mock import Mock, patch
import launcher
import launch_pc


class LauncherTests(unittest.TestCase):
    def test_editorial_hero_is_exact_embedded_png_without_runtime_dependency(self):
        import launcher_hero_art as art
        for encoded, dimensions, expected in ((art.WIDE_B64, art.WIDE_SIZE, art.WIDE_SHA256),
                                               (art.COMPACT_B64, art.COMPACT_SIZE, art.COMPACT_SHA256)):
            raw = base64.b64decode(encoded, validate=True)
            self.assertEqual(raw[:8], b"\x89PNG\r\n\x1a\n")
            self.assertEqual(struct.unpack(">II", raw[16:24]), dimensions)
            self.assertEqual(hashlib.sha256(raw).hexdigest(), expected)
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


    def test_prepare_install_root_creates_writable_location(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder) / "AppData" / "Local" / "DVOR"
            result = launcher.prepare_install_root(root)
            self.assertEqual(result, root.resolve())
            self.assertTrue(result.is_dir())
            self.assertFalse((result / ".dvor-write-test").exists())

    def test_clean_install_falls_back_when_local_app_data_is_not_writable(self):
        with tempfile.TemporaryDirectory() as folder:
            base = Path(folder)
            blocked = base / "blocked" / "DVOR"
            home = base / "user"
            with patch.object(launcher, "_probe_writable", side_effect=[PermissionError("read-only"), None]), \
                 patch.object(Path, "home", return_value=home):
                result = launcher.prepare_install_root(blocked)
            self.assertEqual(result, (home / "Games" / "DVOR").resolve())
            self.assertTrue(result.is_dir())

    def test_existing_install_is_not_silently_moved_when_folder_is_read_only(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder) / "DVOR"
            root.mkdir()
            (root / "Dvor.exe").write_bytes(b"existing game")
            with patch.object(launcher, "_probe_writable", side_effect=PermissionError("read-only")):
                with self.assertRaises(PermissionError):
                    launcher.prepare_install_root(root)

    def test_check_updates_fetches_release_metadata_once(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            tag = "dvor-win-412-" + "a" * 40
            release = {"tag_name": tag}
            manifest = {
                "tag": tag,
                "build": 412,
                "files": [{"name": "Dvor.exe", "size": 1, "sha256": "0" * 64}],
            }
            with patch.object(launcher, "read_json", return_value=release) as read, \
                 patch.object(launcher, "release_info", return_value=manifest) as info, \
                 patch.object(launcher, "build_number", return_value=0), \
                 patch.object(launcher, "local_matches", return_value=True):
                result, changed = launcher.check_updates(root)
            self.assertEqual(result, manifest)
            self.assertEqual(changed, [])
            read.assert_called_once_with(launcher.API)
            info.assert_called_once_with(tag, 0, release_payload=release)


    def test_game_core_remains_launchable_when_optional_helpers_are_missing(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "Dvor.exe").write_bytes(b"game")
            (root / "Dvor.pck").write_bytes(b"resources")
            self.assertTrue(launcher.game_core_installed(root))
            self.assertIn("DvorUpdater.exe", launcher.inspect_package(root))

    def test_game_core_is_not_installed_when_executable_or_resources_are_missing(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "Dvor.exe").write_bytes(b"game")
            self.assertFalse(launcher.game_core_installed(root))
            (root / "Dvor.pck").write_bytes(b"resources")
            self.assertTrue(launcher.game_core_installed(root))

    def test_health_file_is_atomic_and_contains_runtime_state(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            launcher.write_health(root, "game_running", 1234)
            import json
            data = json.loads((root / "launcher-health.json").read_text(encoding="utf-8"))
            self.assertEqual(data["status"], "game_running")
            self.assertEqual(data["game_pid"], 1234)
            self.assertTrue(data["game_running"])


class IntegrityActions(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)
        for name in ("Dvor.exe", "Dvor.pck"):
            (self.root / name).write_bytes(b"fixture")
        (self.root / "build_number.txt").write_text("647")
        self.app = launcher.Launcher.__new__(launcher.Launcher)
        self.app.root_dir = self.root
        self.app.repair_marker = self.root / ".dvor-repair-required"
        self.app.game_launch_blocked = self.app.repair_mode = False
        self.app.updating = self.app.checking = self.app.diagnosing = False
        self.app.process = None
        self.app.manifest = None
        self.app.changed = []
        self.app.game_log = self.root / "game.log"
        for name in ("progressbar", "check_button", "play_button", "update_button", "build",
                     "set_status", "set_detail", "set_progress", "log"):
            setattr(self.app, name, Mock())
        self.manifest = {"tag": "fixture-tag", "build": 647}

    def action(self):
        return self.app.play_button.configure.call_args.kwargs["command"]

    def test_damage_routes_primary_to_repair_and_blocks_game_and_diagnostic(self):
        self.app.checked((self.manifest, ["version.txt"]), None)
        self.assertEqual(self.action(), self.app.update)
        self.assertEqual(self.app.update_button.configure.call_args.kwargs["state"], "disabled")
        self.assertTrue(self.app.repair_marker.exists())
        with patch("launcher_runtime.game_is_running", return_value=False), patch("launcher_runtime.subprocess.Popen") as process:
            self.app.play()
            self.app.async_job = Mock()
            self.app.diagnostics()
            process.assert_not_called()
            self.app.async_job.assert_not_called()
        self.app._restore_action_buttons()
        self.assertEqual(self.action(), self.app.update)

    def test_offline_after_damage_and_after_restart_must_not_reenable_play(self):
        self.app.checked((self.manifest, ["Dvor.exe"]), None)
        self.app.checked(None, "offline")
        self.assertEqual(self.action(), self.app.check)
        self.app.game_launch_blocked = False  # In-memory observations lost, persistent marker still exists.
        self.app.checked(None, "offline")
        self.assertEqual(self.action(), self.app.check)
        self.app.checked((self.manifest, []), None)
        self.assertFalse(self.app.game_launch_blocked)
        self.assertFalse(self.app.repair_marker.exists())
        self.assertEqual(self.action(), self.app.play)
        self.app.checked(None, "offline")
        self.assertEqual(self.action(), self.app.play)

    def test_missing_core_in_known_build_is_named_repair(self):
        (self.root / "Dvor.exe").unlink()
        self.app.checked((self.manifest, ["Dvor.exe"]), None)
        self.assertEqual(self.action(), self.app.update)
        self.assertTrue(self.app.repair_mode)
        self.assertFalse(self.app.install_mode)

    def test_older_playable_build_offers_optional_update_but_missing_core_is_primary(self):
        newer = dict(self.manifest, build=648)
        self.app.checked((newer, ["DvorUpdater.exe"]), None)
        self.assertEqual(self.action(), self.app.play)
        self.assertEqual(self.app.update_button.configure.call_args.kwargs["state"], "normal")
        self.app.checked((newer, ["Dvor.pck"]), None)
        self.assertEqual(self.action(), self.app.update)
        self.assertTrue(self.app.game_launch_blocked)
        self.assertFalse(self.app.repair_marker.exists())

    def test_fresh_install_keeps_download_as_only_primary(self):
        for name in ("Dvor.exe", "Dvor.pck", "build_number.txt"):
            (self.root / name).unlink()
        self.app.checked((self.manifest, ["Dvor.exe", "Dvor.pck"]), None)
        self.assertEqual(self.action(), self.app.update)
        self.assertTrue(self.app.install_mode)
        self.assertFalse(self.app.repair_mode)


class SourceRevisionTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        patched = patch.object(launch_pc, "ROOT", self.root)
        patched.start()
        self.addCleanup(patched.stop)
        for name in ("project.godot", "online/host.py", "online/embedded_host.py",
                     "online/requirements.txt"):
            self.write(name, b"initial")

    def write(self, name, content):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)

    def test_revision_tracks_nested_gameplay_shaders_and_host_modules(self):
        previous = launch_pc.revision()
        for name in ("world/npc/brain.gd", "assets/body/skin.gdshaderinc",
                     "online/host_protocol.py", "online/host_socket.py", "online/host_resident_sports.py"):
            with self.subTest(name=name):
                self.write(name, b"initial\n")
                current = launch_pc.revision()
                self.assertNotEqual(current, previous)
                self.write(name, b"initial\r\n")
                self.assertEqual(launch_pc.revision(), current)
                self.write(name, b"modified\n")
                previous = launch_pc.revision()
                self.assertNotEqual(current, previous)

    def test_revision_ignores_test_tools_caches_profiles_and_godot_ignored_folders(self):
        before = launch_pc.revision()
        for name in ("tools/animation_cases/gait.gd", "online/coop_test_socket.py",
                     "online/test_host.py", ".godot/edited.gd", "build/transient.gd",
                     "data_a/profile.json", "world/tests/assertions.gd",
                     "scratch/.gdignore", "scratch/test_model.gd"):
            self.write(name, b"not part of the game")
        self.assertEqual(launch_pc.revision(), before)


if __name__ == "__main__":
    unittest.main()
