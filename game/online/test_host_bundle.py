"""The legacy ZIP/updater payload must work with just online/host.py installed."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from bundle_host import standalone_source


class StandaloneHostTest(unittest.TestCase):
    def test_artifact_starts_without_source_checkout(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            artifact = root / "host.py"
            artifact.write_text(standalone_source(), encoding="utf-8")
            env = dict(os.environ)
            env.pop("PYTHONPATH", None)
            # -I also excludes the source checkout from the subprocess import path.
            subprocess.run([sys.executable, "-I", str(artifact), "--help"], cwd=root,
                           env=env, check=True, stdout=subprocess.PIPE, timeout=30)
            probe = """import runpy
from pathlib import Path
host = runpy.run_path("host.py")
world = host["World"](Path("data"), Path("builds"), "a" * 40)
assert world.weather_state()["mode"] == 0
assert any(resource.canonical == "/ws" for resource in world.app().router.resources())
"""
            subprocess.run([sys.executable, "-I", "-c", probe], cwd=root,
                           env=env, check=True, timeout=30)
