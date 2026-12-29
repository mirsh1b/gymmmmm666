import hashlib
import json
import tempfile
from pathlib import Path
import sys
import threading
import time
import unittest
from unittest.mock import patch
import zipfile
import package_release
import windows_updater as updater

SHA = "a" * 40
TAG = "dvor-win-9-" + SHA


class UpdaterTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.base = Path(self.temp.name)
        self.stage, self.root, self.backup = (self.base / name for name in ("stage", "game", "backup"))
        for path in (self.stage, self.root, self.backup):
            path.mkdir()
        self.payloads = {}
        for name in updater.REQUIRED | {"START_GAME.cmd", "online/host.py", "online/requirements.txt", "Запустить игру.bat"}:
            if name == "version.txt":
                value = SHA.encode()
            elif name == "build_number.txt":
                value = b"9"
            else:
                value = ("release:" + name).encode()
            self.payloads[name] = value
        self.manifest = {
            "tag": TAG, "sha": SHA, "build": 9, "archive": updater.ARCHIVE,
            "size": 123, "sha256": "b" * 64,
            "files": [
                {"name": name, "asset": updater.asset_name(name), "size": len(value), "sha256": hashlib.sha256(value).hexdigest()}
                for name, value in sorted(self.payloads.items())
            ],
        }

    def tearDown(self):
        self.temp.cleanup()

    def assets(self):
        assets = {}
        for name, value in self.payloads.items():
            asset = updater.asset_name(name)
            assets[asset] = {"name": asset, "size": len(value), "browser_download_url": updater.asset_url(TAG, asset)}
        assets[updater.ARCHIVE] = {"name": updater.ARCHIVE, "size": 123,
                                   "browser_download_url": updater.asset_url(TAG, updater.ARCHIVE)}
        assets[updater.MANIFEST] = {"name": updater.MANIFEST, "size": 800,
                                    "browser_download_url": updater.asset_url(TAG, updater.MANIFEST)}
        return assets

    def fake_download(self, tag, item, target, progress=None):
        self.assertEqual(tag, TAG)
        target.parent.mkdir(parents=True, exist_ok=True)
        payload = self.payloads[item["name"]]
        target.write_bytes(payload)
        if progress:
            progress(len(payload))

    def test_tls_context_loads_bundled_roots_without_disabling_validation(self):
        updater.tls_context.cache_clear()
        self.addCleanup(updater.tls_context.cache_clear)
        from types import SimpleNamespace
        with patch.object(updater, "certifi", SimpleNamespace(where=lambda: "bundled.pem")), \
             patch.object(updater.ssl, "create_default_context") as factory:
            context = updater.tls_context()
            context.load_verify_locations.assert_called_once_with(cafile="bundled.pem")
            self.assertIs(context, updater.tls_context())
            factory.assert_called_once_with()

    def test_tls_context_keeps_certificate_and_hostname_verification(self):
        updater.tls_context.cache_clear()
        self.addCleanup(updater.tls_context.cache_clear)
        context = updater.tls_context()
        self.assertEqual(context.verify_mode, updater.ssl.CERT_REQUIRED)
        self.assertTrue(context.check_hostname)
        self.assertGreater(context.cert_store_stats()["x509_ca"], 0)

    def test_requests_use_verified_tls_context_and_preserve_range(self):
        with patch.object(updater, "tls_context") as context, \
             patch.object(updater.urllib.request, "urlopen") as open_url:
            updater.request(updater.API, {"Range": "bytes=10-"})
            req = open_url.call_args.args[0]
            self.assertEqual(req.get_header("Range"), "bytes=10-")
            self.assertIs(open_url.call_args.kwargs["context"], context.return_value)
            self.assertEqual(open_url.call_args.kwargs["timeout"], 45)

    def test_empty_directory_is_allowed_only_for_first_install(self):
        with self.assertRaises(ValueError):
            updater.validate_game_directory(self.root)
        updater.validate_game_directory(self.root, install=True)
        (self.root / "Dvor.exe").write_bytes(b"existing")
        (self.root / "Dvor.pck").write_bytes(b"existing")
        updater.validate_game_directory(self.root)
        updater.validate_game_directory(self.root, install=True)

    def test_only_changed_files_are_downloaded(self):
        for name, value in self.payloads.items():
            if name.startswith("online/"):
                (self.root / name).parent.mkdir(parents=True, exist_ok=True)
                (self.root / name).write_bytes(value)
            elif name == "Dvor.pck":
                (self.root / name).write_bytes(b"damaged")
            elif name == "DvorServer.exe":
                continue
            else:
                (self.root / name).write_bytes(value)
        with patch.object(updater, "download_file", side_effect=self.fake_download) as download:
            changed = updater.stage_files(self.manifest, self.root, self.stage)
        self.assertEqual(set(changed), {"Dvor.pck", "DvorServer.exe"})
        self.assertEqual(download.call_count, 2)
        self.assertFalse((self.stage / "Dvor.exe").exists())

    def test_stage_and_install_preserve_saves(self):
        with patch.object(updater, "download_file", side_effect=self.fake_download):
            changed = updater.stage_files(self.manifest, self.root, self.stage)
        self.assertEqual(set(changed), set(self.payloads))
        (self.root / "save.json").write_text("progress")
        updater.install(self.stage, self.root, self.backup)
        self.assertEqual((self.root / "Dvor.exe").read_bytes(), self.payloads["Dvor.exe"])
        self.assertEqual((self.root / "DvorServer.exe").read_bytes(), self.payloads["DvorServer.exe"])
        self.assertEqual((self.root / "save.json").read_text(), "progress")
        self.assertEqual((self.root / "online" / "host.py").read_bytes(), self.payloads["online/host.py"])
        self.assertEqual((self.root / "online" / "requirements.txt").read_bytes(), self.payloads["online/requirements.txt"])
        self.assertFalse(any(path.is_file() for path in self.backup.rglob("*")))

    def test_failed_install_restores_every_original(self):
        with patch.object(updater, "download_file", side_effect=self.fake_download):
            updater.stage_files(self.manifest, self.root, self.stage)
        for name in self.payloads:
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text("original " + name, encoding="utf-8")
        replace = updater.os.replace

        def fail_one(source, target):
            if Path(source) == self.stage / "DvorUpdater.exe":
                raise PermissionError("locked")
            return replace(source, target)

        with patch.object(updater.os, "replace", side_effect=fail_one):
            with self.assertRaises(PermissionError):
                updater.install(self.stage, self.root, self.backup)
        for name in self.payloads:
            self.assertEqual((self.root / name).read_text(encoding="utf-8"), "original " + name)
        self.assertFalse(any(path.is_file() for path in self.backup.rglob("*")))

    def test_release_manifest_and_same_build_repair(self):
        release = {"tag_name": TAG, "draft": False, "prerelease": False, "assets": list(self.assets().values())}
        with patch.object(updater, "read_json", side_effect=[release, self.manifest]):
            self.assertEqual(updater.release_info(TAG, 9), self.manifest)
        with patch.object(updater, "read_json", side_effect=[release, self.manifest]):
            self.assertEqual(updater.release_info(TAG, 8), self.manifest)
        with patch.object(updater, "read_json", side_effect=[release, self.manifest]):
            with self.assertRaises(ValueError):
                updater.release_info(TAG, 10)
        with patch.object(updater, "read_json", side_effect=[release, self.manifest]):
            with self.assertRaises(ValueError):
                updater.release_info("wrong", 8)

    def test_manifest_rejects_traversal_duplicates_and_missing_required(self):
        mutations = (
            lambda m: m["files"].__setitem__(0, dict(m["files"][0], name="../escape.exe")),
            lambda m: m["files"].append(dict(m["files"][0])),
            lambda m: m["files"].pop(next(i for i, x in enumerate(m["files"]) if x["name"] == "DvorServer.exe")),
        )
        for mutation in mutations:
            manifest = {"tag": TAG, "files": [dict(x) for x in self.manifest["files"]]}
            mutation(manifest)
            with self.assertRaises(ValueError):
                updater.validate_file_manifest(manifest, self.assets())

    def test_download_checks_size_and_sha256(self):
        class Response:
            def __enter__(self): return self
            def __exit__(self, *_): return False
            def read(self, _size=-1):
                if hasattr(self, "done"): return b""
                self.done = True
                return self.payload

        response = Response()
        item = self.manifest["files"][0]
        response.payload = self.payloads[item["name"]]
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / item["name"]
            with patch.object(updater, "request", return_value=response):
                updater.download_file(TAG, item, target)
            self.assertEqual(target.read_bytes(), response.payload)
            bad = dict(item, sha256="0" * 64)
            def fresh_bad_response(*_args, **_kwargs):
                response = Response()
                response.payload = self.payloads[item["name"]]
                return response
            with patch.object(updater, "request", side_effect=fresh_bad_response), patch.object(updater.time, "sleep"):
                with self.assertRaises(RuntimeError):
                    updater.download_file(TAG, bad, Path(folder) / "bad.exe")

    def test_download_works_without_console_stdout(self):
        class Response:
            def __enter__(self): return self
            def __exit__(self, *_): return False
            def read(self, _size=-1):
                if hasattr(self, "done"): return b""
                self.done = True
                return self.payload

        item = self.manifest["files"][0]
        response = Response()
        response.payload = self.payloads[item["name"]]
        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / item["name"]
            with patch.object(updater, "request", return_value=response), patch.object(updater.sys, "stdout", None):
                updater.download_file(TAG, item, target)
            self.assertEqual(target.read_bytes(), response.payload)

    def test_package_release_keeps_legacy_zip_and_publishes_nested_assets(self):
        with tempfile.TemporaryDirectory() as folder:
            base = Path(folder)
            source, output = base / "source", base / "release"
            source.mkdir()
            for name, value in self.payloads.items():
                target = source / name
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(value)
            # ACCAD motion is distributed in the game PCK; the user-visible
            # notice must also survive both manual archives and the updater manifest.
            game = Path(__file__).resolve().parents[1]
            readme = (game / "docs" / "PC_EDITION.md").read_bytes()
            for token in (b"Open Motion Project", b"ACCAD/The Ohio State University",
                          b"https://creativecommons.org/licenses/by/3.0/",
                          b"https://accad.ohio-state.edu/research/motion-lab/mocap-system-and-data",
                          b"phase-normalized", b"No endorsement"):
                self.assertIn(token, readme)
            self.assertEqual((game / "export_presets.cfg").read_text(encoding="utf-8").count("docs/ACCAD_LOCOMOTION.md"), 2)
            (source / "README.txt").write_bytes(readme)
            (source / "version.txt").write_text(SHA, encoding="ascii")
            (source / "build_number.txt").write_text("9", encoding="ascii")
            with patch.object(sys, "argv", ["package_release.py", str(source), str(output), TAG]):
                package_release.main()
            manifest = json.loads((output / updater.MANIFEST).read_text(encoding="utf-8"))
            entries = {item["name"]: item for item in manifest["files"]}
            self.assertEqual(entries["README.txt"]["sha256"], hashlib.sha256(readme).hexdigest())
            self.assertIn("online/host.py", entries)
            self.assertEqual(entries["online/host.py"]["asset"], "online__host.py")
            self.assertTrue((output / "assets" / "online__host.py").is_file())
            self.assertEqual(entries["Запустить игру.bat"]["asset"], "start_game_ru.bat")
            self.assertTrue((output / "assets" / "start_game_ru.bat").is_file())
            with zipfile.ZipFile(output / updater.ARCHIVE) as archive:
                archive_names = set(archive.namelist())
                self.assertEqual(archive.read("README.txt"), readme)
                self.assertIn("Dvor.exe", archive_names)
                self.assertIn("Запустить игру.bat", archive_names)
                self.assertNotIn("DvorLauncher.exe", archive_names)
                self.assertNotIn("README.md", archive_names)
                self.assertNotIn("online/host.py", archive_names)
            self.assertTrue((output / "assets" / "DvorLauncher.exe").is_file())
            portable = output / "assets" / package_release.PORTABLE_ARCHIVE
            checksum = portable.with_name(portable.name + ".sha256").read_text(encoding="ascii")
            self.assertEqual(checksum.split(), [updater.file_hash(portable), portable.name])
            self.assertNotIn(portable.name, entries)
            self.assertEqual(manifest["archive"], updater.ARCHIVE)
            fresh = base / "portable-install"
            with zipfile.ZipFile(portable) as package:
                self.assertEqual(package.read("README.txt"), readme)
                self.assertEqual(set(package.namelist()), set(entries))
                package.extractall(fresh)
            self.assertTrue(all(updater.local_matches(fresh / name, item) for name, item in entries.items()))
            self.assertTrue((fresh / "DvorLauncher.exe").is_file() and (fresh / "online/host.py").is_file())
            from launcher import resolve_install_root
            self.assertEqual(resolve_install_root(fresh), fresh.resolve())



    def test_download_resumes_partial_file_after_network_interruption(self):
        item = self.manifest["files"][0]
        payload = self.payloads[item["name"]]
        calls = []

        class Response:
            def __init__(self, chunks, status=200, headers=None):
                self.chunks = list(chunks)
                self.status = status
                self.headers = headers or {}
            def __enter__(self): return self
            def __exit__(self, *_): return False
            def read(self, _size=-1):
                if not self.chunks:
                    return b""
                chunk = self.chunks.pop(0)
                if isinstance(chunk, Exception):
                    raise chunk
                return chunk

        def fake_request(_url, headers=None):
            calls.append(headers or {})
            if len(calls) == 1:
                return Response([payload[:5], updater.http.client.IncompleteRead(b"", len(payload) - 5)])
            return Response(
                [payload[5:]], status=206,
                headers={"Content-Range": f"bytes 5-{len(payload) - 1}/{len(payload)}"})

        with tempfile.TemporaryDirectory() as folder:
            target = Path(folder) / "resumed.bin"
            with patch.object(updater, "request", side_effect=fake_request), patch.object(updater.time, "sleep"):
                updater.download_file(TAG, item, target)
            self.assertEqual(target.read_bytes(), payload)
            self.assertEqual(calls[0], {})
            self.assertEqual(calls[1].get("Range"), "bytes=5-")
            self.assertFalse(target.with_name(target.name + ".part").exists())


    def test_low_disk_space_fails_before_any_download_starts(self):
        from types import SimpleNamespace
        with patch.object(updater.shutil, "disk_usage", return_value=SimpleNamespace(free=1)), \
             patch.object(updater, "download_file") as download:
            with self.assertRaisesRegex(OSError, "Not enough free disk space"):
                updater.stage_files(self.manifest, self.root, self.stage)
        download.assert_not_called()

    def test_stage_downloads_in_parallel_and_reports_aggregate_progress(self):
        active = 0
        peak = 0
        guard = threading.Lock()
        progress = []

        def parallel_download(tag, item, target, progress=None):
            nonlocal active, peak
            with guard:
                active += 1
                peak = max(peak, active)
            time.sleep(0.03)
            self.fake_download(tag, item, target, progress)
            with guard:
                active -= 1

        with patch.object(updater, "download_file", side_effect=parallel_download):
            changed = updater.stage_files(
                self.manifest, self.root, self.stage,
                progress_callback=progress.append, max_workers=4)
        self.assertEqual(set(changed), set(self.payloads))
        self.assertGreaterEqual(peak, 2)
        self.assertTrue(progress)
        self.assertEqual(progress[-1]["percent"], 100)
        self.assertEqual(progress[-1]["completed_files"], len(self.payloads))

    def test_interrupted_install_is_rolled_back_on_next_launcher_start(self):
        work = self.root / ".dvor-update-crashed"
        stage, backup = work / "stage", work / "backup"
        stage.mkdir(parents=True)
        backup.mkdir()
        original = self.root / "Dvor.exe"
        original.write_bytes(b"old game executable")
        (backup / "Dvor.exe").write_bytes(original.read_bytes())
        original.write_bytes(b"partially installed executable")
        (self.root / "Dvor.pck").write_bytes(b"new first-install resource")
        save = self.root / "save.json"
        save.write_text("player progress", encoding="utf-8")
        journal = {
            "version": 1,
            "state": "installing",
            "entries": [
                {"name": "Dvor.exe", "had_original": True},
                {"name": "Dvor.pck", "had_original": False},
            ],
        }
        (work / "transaction.json").write_text(json.dumps(journal), encoding="utf-8")

        recovered = updater.recover_interrupted_updates(self.root)

        self.assertIn(work.name, recovered)
        self.assertEqual(original.read_bytes(), b"old game executable")
        self.assertFalse((self.root / "Dvor.pck").exists())
        self.assertEqual(save.read_text(encoding="utf-8"), "player progress")
        self.assertFalse(work.exists())

    def test_committed_update_journal_is_cleaned_without_rollback(self):
        work = self.root / ".dvor-update-committed"
        (work / "stage").mkdir(parents=True)
        (work / "backup").mkdir()
        executable = self.root / "Dvor.exe"
        executable.write_bytes(b"new committed executable")
        journal = {
            "version": 1,
            "state": "committed",
            "entries": [{"name": "Dvor.exe", "had_original": True}],
        }
        (work / "transaction.json").write_text(json.dumps(journal), encoding="utf-8")

        updater.recover_interrupted_updates(self.root)

        self.assertEqual(executable.read_bytes(), b"new committed executable")
        self.assertFalse(work.exists())


    def test_update_status_persists_live_transfer_metrics(self):
        updater.write_update_status(
            self.root, "downloading", TAG, "Downloading files",
            percent=47, downloaded_bytes=470, total_bytes=1000,
            speed_bytes_sec=1250000, current_file="Dvor.exe")
        status = json.loads((self.root / "launcher-update-status.json").read_text(encoding="utf-8"))
        self.assertEqual(status["status"], "downloading")
        self.assertEqual(status["percent"], 47)
        self.assertEqual(status["downloaded_bytes"], 470)
        self.assertEqual(status["speed_bytes_sec"], 1250000)
        self.assertEqual(status["current_file"], "Dvor.exe")

    def test_release_info_reuses_already_fetched_release_response(self):
        release = {"tag_name": TAG, "draft": False, "prerelease": False,
                   "assets": list(self.assets().values())}
        with patch.object(updater, "read_json", return_value=self.manifest) as read:
            self.assertEqual(updater.release_info(TAG, 9, release_payload=release), self.manifest)
        read.assert_called_once_with(updater.asset_url(TAG, updater.MANIFEST))


    def test_install_rejects_symlink_in_staging(self):
        outside = self.base / "outside.exe"
        outside.write_bytes(b"untouched external file")
        staged = self.stage / "Dvor.exe"
        try:
            staged.symlink_to(outside)
        except (OSError, NotImplementedError):
            self.skipTest("Symlinks are unavailable")
        with self.assertRaises(ValueError):
            updater.install(self.stage, self.root, self.backup)
        self.assertEqual(outside.read_bytes(), b"untouched external file")
        self.assertFalse((self.root / "Dvor.exe").exists())

    def test_failed_update_never_falls_back_to_launching_the_game(self):
        (self.root / "Dvor.exe").write_bytes(b"game executable")
        with patch.object(updater.subprocess, "Popen") as start:
            self.assertFalse(updater.launch(self.root))
        start.assert_not_called()

    def test_safe_target_rejects_symlink(self):
        outside = self.base / "outside"
        outside.write_text("untouched")
        link = self.root / "Dvor.exe"
        try:
            link.symlink_to(outside)
        except (OSError, NotImplementedError):
            self.skipTest("Symlinks are unavailable")
        with self.assertRaises(ValueError):
            updater.safe_target(link)
        self.assertEqual(outside.read_text(), "untouched")


if __name__ == "__main__":
    unittest.main()
