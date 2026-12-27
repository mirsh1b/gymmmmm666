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

        # Tk's initial desktop placement can leave the right edge beyond the monitor;
        # ImageGrab's default pads that offscreen region black. Require the whole client
        # inside the actual Windows work area (excludes the taskbar) before any capture.
        from ctypes import byref, windll, wintypes
        workarea = wintypes.RECT()
        assert windll.user32.SystemParametersInfoW(48, 0, byref(workarea), 0)
        left, top, right, bottom = workarea.left, workarea.top, workarea.right, workarea.bottom
        def fit_window(width, height):
            width = min(width, right-left-20)
            height = min(height, bottom-top-44)
            app.root.geometry(f"{width}x{height}+{max(0,left+1)}+{max(0,top+1)}")
            app.root.update()

        def screen_rect(widget):
            x, y = widget.winfo_rootx(), widget.winfo_rooty()
            return (x, y, x + widget.winfo_width(), y + widget.winfo_height())

        def snap(label):
            app.root.lift()
            app.root.update()
            time.sleep(.2)
            bounds = screen_rect(app.root)
            assert left <= bounds[0] < bounds[2] <= right and top <= bounds[1] < bounds[3] <= bottom, (label, bounds, (left, top, right, bottom))
            for widget in (app.play_button, app.check_button, app.update_button):
                if widget.winfo_viewable():
                    x, y, x2, y2 = screen_rect(widget)
                    assert bounds[0] <= x < x2 <= bounds[2] and bounds[1] <= y < y2 <= bounds[3], (label, str(widget), bounds, (x, y, x2, y2))
            image = ImageGrab.grab(bbox=bounds).convert("RGB")
            if max(hi - lo for lo, hi in image.getextrema()) < 50:
                raise RuntimeError("The Windows desktop is not capturing a real window")
            image.save(args.output / (label + ".png"))

        try:
            app.checked((manifest, []), None)
            app.root.update()
            assert app.play_button.instate(["!disabled"])
            fit_window(1000, 690)  # Same real client area in reference and candidate.
            snap("launcher")
            if hasattr(app, "_hero_images"):
                assert app._hero_images["wide"].width() == 1000 and app._hero_images["compact"].width() == 720
                assert any(app.hero.type(item) == "image" for item in app.hero.find_all())
                print("ACTUAL ORIGINAL IMAGEGEN HERO embedded in live Tk Canvas")
            if not args.baseline:
                assert not app.monitor.winfo_viewable()
                for size in ((630, 450), (1040, 690)):
                    fit_window(*size)
                    assert app.play_button.winfo_viewable()
                    assert app.play_button.winfo_rootx() >= app.root.winfo_rootx()
                    assert app.play_button.winfo_rooty() + app.play_button.winfo_height() <= app.root.winfo_rooty() + app.root.winfo_height()
                    if size == (630, 450):
                        snap("compact")
                app.open_settings(); app.root.update()
                dialogs = [child for child in app.root.winfo_children() if child.winfo_class() == "Toplevel"]
                assert len(dialogs) == 1
                dialog = dialogs[0]
                dialog.geometry(f"560x360+{max(0,left+12)}+{max(0,top+12)}")
                dialog.lift(); dialog.update(); time.sleep(.2)
                bounds = screen_rect(dialog)
                assert left <= bounds[0] < bounds[2] <= right and top <= bounds[1] < bounds[3] <= bottom
                image = ImageGrab.grab(bbox=bounds).convert("RGB")
                assert max(hi-lo for lo,hi in image.getextrema()) >= 50
                image.save(args.output / "settings.png")
                dialog.destroy(); app.root.update()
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
                assert app.repair_mode and app.game_launch_blocked and app.play_button.instate(["!disabled"])
                assert "ВОССТАНОВИТЬ" in str(app.play_button["text"]) and not app.update_button.winfo_viewable()
                assert app.repair_marker.is_file()
                # A failed online recheck must not permit running a known bad install.
                app.checked(None, "offline")
                assert app.game_launch_blocked and "ПРОВЕРКУ" in str(app.play_button["text"])
                app.checked((manifest, changed), None); app.root.update()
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
                assert "ИГРАТЬ" in str(app.play_button["text"]) and not app.repair_marker.exists()
            print("WINDOWS TK ACTUAL WINDOW", app.root.tk.call("info", "patchlevel"), "source:", args.tools,
                  "build", manifest["build"], "verified files", len(manifest["files"]))
        finally:
            app.close()


if __name__ == "__main__":
    main()
