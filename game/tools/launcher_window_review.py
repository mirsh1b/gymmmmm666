"""Capture live Windows Tk windows for the reference and candidate on the same verified install."""
import argparse
import importlib
import json
from pathlib import Path
import sys
import tempfile
import time
import zipfile

REFERENCE = "dvor-win-647-4f1435f00326282256a5a3a95b17861e211e5340"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--tools", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--baseline", action="store_true")
    parser.add_argument("--release-json", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    sys.path.insert(0, str(args.tools.resolve()))
    # Both implementations use the identical published game files. Never launch or touch a user's copy.
    runtime = importlib.import_module("launcher")
    update = importlib.import_module("windows_updater")
    from PIL import ImageGrab
    release = (json.loads(args.release_json.read_text(encoding="utf-8-sig")) if args.release_json else
               update.read_json(update.API.replace("/latest", "/tags/") + REFERENCE))
    manifest = update.release_info(REFERENCE, 0, release_payload=release)
    with tempfile.TemporaryDirectory() as work:
        root = Path(work) / "game"
        root.mkdir()
        # Download via the shipping updater, which enforces expected size and SHA before exposing a file.
        archive = Path(work) / update.ARCHIVE
        update.download_file(REFERENCE, {"name": update.ARCHIVE, "asset": update.ARCHIVE,
                                         "size": manifest["size"], "sha256": manifest["sha256"]}, archive)
        with zipfile.ZipFile(archive) as packed:
            for item in manifest["files"]:
                update.safe_target(root / item["name"], root)
                dest = root / item["name"]
                if item["name"] in packed.namelist():
                    with packed.open(item["name"]) as source:
                        dest.parent.mkdir(parents=True, exist_ok=True)
                        dest.write_bytes(source.read())
                else:
                    # The legacy ZIP intentionally omits the launcher; the real updater uses its separate asset.
                    update.download_file(REFERENCE, item, dest)
                if not update.local_matches(dest, item):
                    raise AssertionError("Package integrity failure: " + item["name"])
        app = runtime.Launcher(root, auto_check=False)

        def snap(label):
            app.root.update()
            app.root.lift()
            app.root.update()
            time.sleep(.2)
            x, y = app.root.winfo_rootx(), app.root.winfo_rooty()
            w, h = app.root.winfo_width(), app.root.winfo_height()
            image = ImageGrab.grab(bbox=(x, y, x + w, y + h)).convert("RGB")
            if max(hi - lo for lo, hi in image.getextrema()) < 50:
                raise RuntimeError("The Windows desktop is not capturing a real window")
            image.save(args.output / (label + ".png"))

        try:
            app.checked((manifest, []), None)
            app.root.update()
            assert app.play_button.instate(["!disabled"])
            snap("launcher")
            if not args.baseline:
                assert not app.monitor.winfo_viewable()
                for size in ("630x450", "1040x690"):
                    app.root.geometry(size); app.root.update()
                    assert app.play_button.winfo_viewable()
                    assert app.play_button.winfo_rootx() >= app.root.winfo_rootx()
                    assert app.play_button.winfo_rooty() + app.play_button.winfo_height() <= app.root.winfo_rooty() + app.root.winfo_height()
                app.details_button.invoke(); app.root.update()
                assert app.monitor.winfo_viewable()
                snap("diagnostics")
                app.details_button.invoke()
                # Real damaged file in this disposable verified install; exercise actual optional repair gate.
                damaged = root / "version.txt"
                damaged.write_text("changed", encoding="ascii")
                changed = [i["name"] for i in manifest["files"] if not update.local_matches(root / i["name"], i)]
                assert changed == ["version.txt"]
                app.checked((manifest, changed), None); app.root.update()
                assert app.repair_mode and app.update_button.instate(["!disabled"]) and app.update_button.winfo_viewable()
                snap("repair")
                workdir = root / ".dvor-update-review"
                stage, backup = workdir / "stage", workdir / "backup"
                stage.mkdir(parents=True)
                backup.mkdir()
                staged = update.stage_files(manifest, root, stage)
                assert staged == changed
                update.install(stage, root, backup)
                assert all(update.local_matches(root / i["name"], i) for i in manifest["files"])
                app.checked((manifest, []), None); app.root.update()
                assert app.play_button.instate(["!disabled"]) and not app.update_button.winfo_viewable()
            print("WINDOWS TK ACTUAL WINDOW", app.root.tk.call("info", "patchlevel"), "source:", args.tools,
                  "build", manifest["build"], "verified files", len(manifest["files"]))
        finally:
            app.close()


if __name__ == "__main__":
    main()
