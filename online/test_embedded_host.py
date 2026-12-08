import asyncio
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import unittest

from aiohttp import ClientSession
from embedded_host import allowed_address
from host import PROTOCOL, WORLD_SYNC
from test_host import sample, until, BUILD


class EmbeddedHostTest(unittest.IsolatedAsyncioTestCase):
    def test_address_scope(self):
        for addr in ("26.1.2.3","192.168.1.2","127.0.0.1","100.64.0.1"):
            self.assertTrue(allowed_address(addr))
        for addr in ("0.0.0.0","8.8.8.8","::1","192.168.300.2"):
            self.assertFalse(allowed_address(addr))

    async def test_parent_exit_stops_host(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            control=root/"control"
            control.mkdir()
            with socket.socket() as sock:
                sock.bind(("127.0.0.1",0))
                port=sock.getsockname()[1]
            parent=subprocess.Popen([sys.executable,"-c","import time; time.sleep(120)"])
            helper=os.environ.get("DVOR_TEST_HELPER")
            command=[helper] if helper else [sys.executable,str(Path(__file__).with_name("embedded_host.py"))]
            proc=subprocess.Popen(command+["--bind","127.0.0.1","--port",str(port),
                "--revision",BUILD,"--data",str(root/"world"),"--control",str(control),"--parent",str(parent.pid)])
            try:
                for _ in range(300):
                    if (control/"status.json").exists():
                        break
                    if proc.poll() is not None:
                        self.fail("Server quit before parent")
                    await asyncio.sleep(.1)
                self.assertEqual(json.loads((control/"status.json").read_text())["state"],"ready")
                parent.terminate()
                await asyncio.to_thread(parent.wait,10)
                self.assertEqual(await asyncio.to_thread(proc.wait,20),0)
            finally:
                for process in (parent,proc):
                    if process.poll() is None:
                        process.kill()
                        await asyncio.to_thread(process.wait,10)

    async def test_real_process_lifecycle(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            data=root/"world"
            control=root/"first"
            control.mkdir()
            with socket.socket() as sock:
                sock.bind(("127.0.0.1",0))
                port=sock.getsockname()[1]
            helper=os.environ.get("DVOR_TEST_HELPER")
            command=[helper] if helper else [sys.executable,str(Path(__file__).with_name("embedded_host.py"))]
            def start(folder,chosen_port):
                return subprocess.Popen(command+["--bind","127.0.0.1","--port",str(chosen_port),
                    "--revision",BUILD,"--data",str(data),"--control",str(folder),"--parent",str(os.getpid())])
            async def status(folder,process):
                for _ in range(300):
                    path=folder/"status.json"
                    if path.exists():
                        return json.loads(path.read_text(encoding="utf-8"))
                    if process.poll() is not None:
                        self.fail(f"Server exited: {process.returncode}")
                    await asyncio.sleep(.1)
                self.fail("Server startup timed out")
            proc=start(control,port)
            try:
                result=await status(control,proc)
                self.assertEqual(result["state"],"ready",result.get("message"))
                second=root/"second"
                second.mkdir()
                other=start(second,port)
                try:
                    denied=await status(second,other)
                    self.assertEqual(denied["state"],"error")
                finally:
                    if other.poll() is None:
                        other.terminate()
                    await asyncio.to_thread(other.wait,10)
                async with ClientSession() as session:
                    async def join(role,version=BUILD):
                        key=result[role].split("#key=")[1]
                        ws=await session.ws_connect(f"http://127.0.0.1:{port}/ws")
                        await ws.send_json({"type":"hello","protocol":PROTOCOL,"key":key,"build":version})
                        return ws,await ws.receive_json(timeout=4)
                    host,welcome=await join("host")
                    self.assertEqual(welcome["type"],"welcome")
                    self.assertEqual(welcome["world_sync"],WORLD_SYNC)
                    guest,welcome=await join("guest")
                    self.assertEqual(welcome["count"],2)
                    dup,denied=await join("guest")
                    self.assertEqual(denied["type"],"error")
                    await dup.close()
                    await host.send_json({"type":"save","slot":0,"data":sample(45),"op":1})
                    await until(host,"saved")
                    await guest.send_json({"type":"save","slot":0,"data":sample(32),"op":2})
                    await until(guest,"saved")
                    await host.close()
                    await guest.close()
                    wrong,denied=await join("guest","b"*40)
                    self.assertEqual(denied["type"],"error")
                    await wrong.close()
                (control/"stop").write_text("stop")
                self.assertEqual(await asyncio.to_thread(proc.wait,20),0)
                self.assertEqual(json.loads((data/"host"/"slot_1.json").read_text())["strength"][0],45)
                self.assertEqual(json.loads((data/"guest"/"slot_1.json").read_text())["strength"][0],32)
                self.assertTrue((data/"world_sync.json").exists())
                third=root/"third"
                third.mkdir()
                restart=start(third,port)
                try:
                    resumed=await status(third,restart)
                    self.assertEqual(resumed["host"],result["host"])
                    self.assertEqual(resumed["guest"],result["guest"])
                    (third/"stop").write_text("stop")
                    self.assertEqual(await asyncio.to_thread(restart.wait,20),0)
                finally:
                    if restart.poll() is None:
                        restart.kill()
                        await asyncio.to_thread(restart.wait,10)
            finally:
                if proc.poll() is None:
                    (control/"stop").write_text("stop")
                    try:
                        await asyncio.to_thread(proc.wait,10)
                    except subprocess.TimeoutExpired:
                        proc.kill()
                        await asyncio.to_thread(proc.wait,10)
