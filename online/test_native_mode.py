import tempfile
import unittest
from pathlib import Path
from aiohttp.test_utils import TestClient, TestServer
from host import World

BUILD = "b" * 40

class NativeModeTest(unittest.IsolatedAsyncioTestCase):
    async def test_native_server_without_web_build(self):
        with tempfile.TemporaryDirectory() as directory:
            p = Path(directory)
            world = World(p/"data", p/"builds", BUILD)
            self.assertEqual(world.current, BUILD)
            self.assertFalse(world.build_ok(BUILD))
            async with TestClient(TestServer(world.app())) as client:
                home = await client.get("/")
                self.assertEqual(home.status, 200)
                self.assertIn("DVOR PC server", await home.text())
                old = await client.ws_connect("/ws")
                await old.send_json({"type":"hello","protocol":1,"key":world.keys["host"],"build":"a"*40})
                self.assertEqual((await old.receive_json(timeout=3))["type"], "error")
                await old.close()
                host = await client.ws_connect("/ws")
                await host.send_json({"type":"hello","protocol":1,"key":world.keys["host"],"build":BUILD})
                self.assertEqual((await host.receive_json(timeout=3))["role"], "host")
                guest = await client.ws_connect("/ws")
                await guest.send_json({"type":"hello","protocol":1,"key":world.keys["guest"],"build":BUILD})
                self.assertEqual((await guest.receive_json(timeout=3))["count"], 2)
                await host.close()
                await guest.close()
    async def test_bad_revision(self):
        with tempfile.TemporaryDirectory() as directory:
            p = Path(directory)
            with self.assertRaises(ValueError):
                World(p/"data", p/"builds", "latest")
