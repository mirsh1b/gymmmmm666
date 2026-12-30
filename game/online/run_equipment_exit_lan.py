"""Run two real, quiet native Godot clients on a loopback-only disposable world."""
import asyncio, os, subprocess, sys, tempfile, traceback
from pathlib import Path
from aiohttp import web
from host import World

GAME = Path(__file__).resolve().parents[1]

async def main():
    godot = sys.argv[1] if len(sys.argv)>1 else 'godot'
    rev = subprocess.check_output(['git', '-C', str(GAME), 'rev-parse', 'HEAD'], text=True).strip()
    with tempfile.TemporaryDirectory(prefix='DvorExitAudit-') as tmp:
        d=Path(tmp); world=World(d/'data',d/'builds',rev)
        runner=web.AppRunner(world.app()); await runner.setup()
        site=web.TCPSite(runner,'127.0.0.1',0); await site.start()
        port=runner.addresses[0][1]
        async def run(role):
            env=dict(os.environ, QA_SEAT=role, QA_LINK=f'http://127.0.0.1:{port}/#key={world.keys[role]}', DVOR_BUILD_SHA=rev,
                     XDG_DATA_HOME=str(d/role/'data'),XDG_CONFIG_HOME=str(d/role/'config'),XDG_CACHE_HOME=str(d/role/'cache'),
                     APPDATA=str(d/role/'data'),LOCALAPPDATA=str(d/role/'cache'))
            proc=await asyncio.create_subprocess_exec(godot,'--headless','--audio-driver','Dummy','--max-fps','60','--path',str(GAME),'--script','res://tools/equipment_exit_lan.gd',env=env,stdout=asyncio.subprocess.PIPE,stderr=asyncio.subprocess.STDOUT)
            try:
                try:
                    out,_=await asyncio.wait_for(proc.communicate(),140)
                except asyncio.TimeoutError:
                    proc.kill()
                    out,_=await proc.communicate()
                    print(role,'timed out',flush=True)
                    print(out.decode('utf-8',errors='replace'),flush=True)
                    return 2
                msg=out.decode('utf-8',errors='replace')
                print(role,'rc=',proc.returncode,flush=True)
                for line in msg.splitlines():
                    if 'LAN_' in line or 'ERROR:' in line or 'Error:' in line: print(line,flush=True)
                return int(proc.returncode or 0)
            finally:
                # A console/encoding exception must not leave the peer Godot process
                # holding files inside the private temporary directory.
                if proc.returncode is None:
                    try:
                        proc.kill()
                    except ProcessLookupError:
                        pass
                    await proc.communicate()
        try:
            # Await both actual clients before deleting their private profiles,
            # even if one runner raises. An exception is still a failed gate.
            codes=await asyncio.gather(run('host'),run('guest'),return_exceptions=True)
            for code in codes:
                if isinstance(code,BaseException):traceback.print_exception(code)
            return 0 if all(code==0 for code in codes) else 1
        finally: await runner.cleanup()

if __name__=='__main__':
    # Windows redirected Python output can otherwise use a legacy codepage.
    # Preserve the actual UTF-8 Godot transcript (including Russian messages).
    for stream in (sys.stdout,sys.stderr):
        if hasattr(stream,'reconfigure'):stream.reconfigure(encoding='utf-8',errors='backslashreplace')
    sys.exit(asyncio.run(main()))
