import hashlib
import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch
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
        for name in updater.REQUIRED | {"START_GAME.cmd"}:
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
                {"name": name, "size": len(value), "sha256": hashlib.sha256(value).hexdigest()}
                for name, value in sorted(self.payloads.items())
            ],
        }

    def tearDown(self):
        self.temp.cleanup()

    def assets(self):
        assets = {}
        for name, value in self.payloads.items():
            assets[name] = {"name": name, "size": len(value), "browser_download_url": updater.asset_url(TAG, name)}
        assets[updater.ARCHIVE] = {"name": updater.ARCHIVE, "size": 123,
                                   "browser_download_url": updater.asset_url(TAG, updater.ARCHIVE)}
        assets[updater.MANIFEST] = {"name": updater.MANIFEST, "size": 800,
                                    "browser_download_url": updater.asset_url(TAG, updater.MANIFEST)}
        return assets

    def fake_download(self, tag, item, target):
        self.assertEqual(tag, TAG)
        target.write_bytes(self.payloads[item["name"]])

    def test_only_changed_files_are_downloaded(self):
        for name, value in self.payloads.items():
            if name == "Dvor.pck":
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
        self.assertFalse(list(self.backup.iterdir()))

    def test_failed_install_restores_every_original(self):
        with patch.object(updater, "download_file", side_effect=self.fake_download):
            updater.stage_files(self.manifest, self.root, self.stage)
        for name in self.payloads:
            (self.root / name).write_text("original " + name)
        replace = updater.os.replace

        def fail_one(source, target):
            if Path(source) == self.stage / "DvorUpdater.exe":
                raise PermissionError("locked")
            return replace(source, target)

        with patch.object(updater.os, "replace", side_effect=fail_one):
            with self.assertRaises(PermissionError):
                updater.install(self.stage, self.root, self.backup)
        for name in self.payloads:
            self.assertEqual((self.root / name).read_text(), "original " + name)
        self.assertFalse(list(self.backup.iterdir()))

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
            response = Response()
            response.payload = self.payloads[item["name"]]
            with patch.object(updater, "request", return_value=response):
                with self.assertRaises(ValueError):
                    updater.download_file(TAG, bad, Path(folder) / "bad.exe")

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
