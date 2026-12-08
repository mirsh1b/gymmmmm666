"""Packaged local PC host. No tunnel, updater, Python installation or internet required."""
from __future__ import annotations

import argparse
import asyncio
import contextlib
import ipaddress
import os
from pathlib import Path
import sys
import time

from aiohttp import web
from host import World, SHA, atomic_json

NETWORKS = tuple(ipaddress.ip_network(n) for n in (
    "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "26.0.0.0/8",
    "100.64.0.0/10", "169.254.0.0/16", "127.0.0.0/8",
))


def allowed_address(value: str) -> bool:
    try:
        ip = ipaddress.IPv4Address(value)
        return any(ip in net for net in NETWORKS)
    except ValueError:
        return False


@contextlib.contextmanager
def world_lock(data: Path):
    data.mkdir(parents=True, exist_ok=True)
    with (data / "server.lock").open("a+b") as lock:
        lock.seek(0, os.SEEK_END)
        if lock.tell() == 0:
            lock.write(b"0")
            lock.flush()
        lock.seek(0)
        if os.name == "nt":
            import msvcrt
            msvcrt.locking(lock.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        try:
            yield
        finally:
            lock.seek(0)
            if os.name == "nt":
                msvcrt.locking(lock.fileno(), msvcrt.LK_UNLCK, 1)
            else:
                fcntl.flock(lock, fcntl.LOCK_UN)


class Parent:
    def __init__(self, pid: int):
        self.pid = pid
        self.handle = None
        if os.name == "nt":
            import ctypes
            from ctypes import wintypes
            self.kernel = ctypes.WinDLL("kernel32", use_last_error=True)
            self.kernel.OpenProcess.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
            self.kernel.OpenProcess.restype = wintypes.HANDLE
            self.kernel.WaitForSingleObject.argtypes = [wintypes.HANDLE, wintypes.DWORD]
            self.kernel.WaitForSingleObject.restype = wintypes.DWORD
            self.kernel.CloseHandle.argtypes = [wintypes.HANDLE]
            self.kernel.CloseHandle.restype = wintypes.BOOL
            self.handle = self.kernel.OpenProcess(0x00100000, False, pid)

    def alive(self) -> bool:
        if os.name == "nt":
            return bool(self.handle) and self.kernel.WaitForSingleObject(self.handle, 0) == 258
        try:
            os.kill(self.pid, 0)
            return True
        except OSError:
            return False

    def close(self):
        if self.handle:
            self.kernel.CloseHandle(self.handle)
            self.handle = None


async def serve(args, parent: Parent):
    if not allowed_address(args.bind) or not 1024 <= args.port <= 65535:
        raise ValueError("Choose a local or VPN IPv4 address and port 1024–65535.")
    if not SHA.fullmatch(args.revision):
        raise ValueError("Invalid game revision.")
    if not parent.alive():
        raise RuntimeError("Game process has exited.")
    data = args.data.resolve()
    # The packaged Windows helper has no console. Keep diagnostics without
    # recording the invitation keys; acquire the world lock before truncating.
    with world_lock(data), (data / "server.log").open("w", encoding="utf-8", buffering=1) as log, contextlib.redirect_stdout(log), contextlib.redirect_stderr(log):
        print(f"Starting local server on {args.bind}:{args.port}", flush=True)
        world = World(data, data / "builds", args.revision)
        runner = web.AppRunner(world.app(), access_log=None, shutdown_timeout=2)
        await runner.setup()
        started = False
        try:
            await web.TCPSite(runner, args.bind, args.port).start()
            started = True
            print("Local server listening", flush=True)
            if (args.control / "stop").exists() or not parent.alive():
                return
            url = f"http://{args.bind}:{args.port}/#key="
            atomic_json(args.control / "status.json", {
                "state": "ready", "host": url + world.keys["host"],
                "guest": url + world.keys["guest"],
            })
            while parent.alive() and not (args.control / "stop").exists():
                await asyncio.sleep(.2)
        finally:
            if started:
                await asyncio.gather(*(ws.close(code=1001, message=b"Host stopped")
                                       for ws in list(world.peers.values())), return_exceptions=True)
            try:
                await runner.cleanup()
            finally:
                if started:
                    world.save_npcs()
                print("Local server stopped", flush=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--bind", required=True)
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--revision", required=True)
    parser.add_argument("--data", type=Path, required=True)
    parser.add_argument("--control", type=Path, required=True)
    parser.add_argument("--parent", type=int, required=True)
    args = parser.parse_args()
    args.control.mkdir(parents=True, exist_ok=True)
    parent = Parent(args.parent)
    try:
        asyncio.run(serve(args, parent))
    except Exception as exc:
        # Never put either private invitation in logs or in error messages.
        message = ("Port or world already in use, or address unavailable."
                   if isinstance(exc, OSError) else str(exc)[:300])
        atomic_json(args.control / "status.json", {"state": "error", "message": message})
        return 1
    finally:
        parent.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
