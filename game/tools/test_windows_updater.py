import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch
import zipfile
import windows_updater as updater

SHA = "a"*40
TAG = "dvor-win-9-"+SHA
MANIFEST = {"tag":TAG,"sha":SHA,"build":9,"archive":updater.ARCHIVE}


class UpdaterTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.base = Path(self.temp.name)
        self.stage, self.root, self.backup = (self.base/name for name in ("stage","game","backup"))
        for p in (self.stage,self.root,self.backup):
            p.mkdir()

    def tearDown(self):
        self.temp.cleanup()

    def archive(self, extra=None, missing=None):
        target = self.base/"release.zip"
        with zipfile.ZipFile(target,"w") as z:
            for name in updater.REQUIRED:
                if name == missing:
                    continue
                value = SHA if name == "version.txt" else "9" if name == "build_number.txt" else "new "+name
                z.writestr(name,value)
            if extra:
                z.writestr(extra,"invalid")
        return target

    def test_stage_and_install_preserve_saves(self):
        for name in updater.REQUIRED:
            (self.root/name).write_text("old "+name)
        (self.root/"save.json").write_text("progress")
        updater.stage_archive(self.archive(),self.stage,MANIFEST)
        updater.install(self.stage,self.root,self.backup)
        self.assertEqual((self.root/"Dvor.exe").read_text(),"new Dvor.exe")
        self.assertEqual((self.root/"DvorServer.exe").read_text(),"new DvorServer.exe")
        self.assertEqual((self.root/"save.json").read_text(),"progress")
        self.assertEqual((self.backup/"Dvor.exe").read_text(),"old Dvor.exe")

    def test_reject_traversal_and_unexpected_file(self):
        for name in ("../escape.exe","save.json","folder/Dvor.exe"):
            with self.assertRaises(ValueError):
                updater.stage_archive(self.archive(extra=name),self.stage,MANIFEST)
        self.assertFalse((self.base/"escape.exe").exists())

    def test_missing_server_rejected(self):
        with self.assertRaises(ValueError):
            updater.stage_archive(self.archive(missing="DvorServer.exe"),self.stage,MANIFEST)

    def test_failed_install_restores_every_original(self):
        updater.stage_archive(self.archive(),self.stage,MANIFEST)
        for name in updater.REQUIRED:
            (self.root/name).write_text("original "+name)
        replace = updater.os.replace
        def fail_one(source,target):
            if Path(source) == self.stage/"DvorUpdater.exe":
                raise PermissionError("locked")
            return replace(source,target)
        with patch.object(updater.os,"replace",side_effect=fail_one):
            with self.assertRaises(PermissionError):
                updater.install(self.stage,self.root,self.backup)
        for name in updater.REQUIRED:
            self.assertEqual((self.root/name).read_text(),"original "+name)
        self.assertFalse(list(self.backup.iterdir()))

    def test_manifest_and_downgrade(self):
        release = {"tag_name":TAG,"draft":False,"prerelease":False,"assets":[
            {"name":updater.ARCHIVE,"size":10,"browser_download_url":updater.asset_url(TAG,updater.ARCHIVE)},
            {"name":updater.MANIFEST,"browser_download_url":updater.asset_url(TAG,updater.MANIFEST)}]}
        manifest = dict(MANIFEST,size=10,sha256="b"*64)
        with patch.object(updater,"read_json",side_effect=[release,manifest]):
            self.assertEqual(updater.release_info(TAG,8),manifest)
        with patch.object(updater,"read_json",return_value=release):
            with self.assertRaises(ValueError):
                updater.release_info(TAG,9)
            with self.assertRaises(ValueError):
                updater.release_info("wrong",8)


if __name__ == "__main__":
    unittest.main()
