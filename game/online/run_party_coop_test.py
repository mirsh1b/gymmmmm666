"""Run two separate headless Godot Game instances against the real host."""
from __future__ import annotations
import asyncio
from pathlib import Path
import os
import sys
import tempfile
from aiohttp import web
from host import World

async def main(binary: str) -> int:
    with tempfile.TemporaryDirectory() as tmp:
        base=Path(tmp)
        w=World(base/"data",base/"builds","a"*40)
        runner=web.AppRunner(w.app(),access_log=None)
        await runner.setup()
        site=web.TCPSite(runner,"127.0.0.1",0)
        await site.start()
        port=site._server.sockets[0].getsockname()[1]
        processes={}
        logs={}
        try:
            for role in ("host","guest"):
                home=base/role
                home.mkdir()
                env={**os.environ,"XDG_DATA_HOME":str(home),"XDG_CONFIG_HOME":str(home)}
                path=home/"client.log"
                with path.open("wb") as stream:
                    proc=await asyncio.create_subprocess_exec(binary,"--headless","--path",str(Path(__file__).resolve().parents[1]),
                        "--max-fps","60","--script","res://tools/party_coop_test.gd","--",
                        f"--url=ws://127.0.0.1:{port}/ws",f"--key={w.keys[role]}",f"--role={role}",f"--barrier={base}",
                        env=env,stdout=stream,stderr=asyncio.subprocess.STDOUT)
                processes[role]=proc
                logs[role]=path
            try:
                await asyncio.wait_for(asyncio.gather(*(p.wait() for p in processes.values())),150)
            except asyncio.TimeoutError:
                print("Co-op clients timed out",flush=True)
            finally:
                for p in processes.values():
                    if p.returncode is None:
                        p.kill()
                await asyncio.gather(*(p.wait() for p in processes.values()))
            failed=False
            for role,p in processes.items():
                output=logs[role].read_text(errors="replace")
                # Invitation keys are not included in the output.
                print(f"--- {role} ---\n{output}",flush=True)
                failed|=p.returncode!=0 or f"Party co-op {role} failures: 0" not in output or "SCRIPT ERROR:" in output or "Parse Error:" in output
            return int(failed)
        finally:
            await runner.cleanup()

if __name__=="__main__":
    raise SystemExit(asyncio.run(main(sys.argv[1])))
