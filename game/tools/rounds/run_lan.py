"""Private loopback only. Two real Godot processes; requires the existing aiohttp dev dependency."""
import argparse,asyncio,json,os,subprocess,sys,tempfile,traceback
from pathlib import Path
from aiohttp import web
async def run(args):
    game=Path(args.game).resolve()
    sys.path.insert(0,str(game/'online'))
    from host import World
    fixture=Path(args.fixture).resolve()
    rev=subprocess.check_output(['git','-C',str(game),'rev-parse','HEAD'],text=True).strip()
    with tempfile.TemporaryDirectory(prefix='dvor-rounds-lan-') as tmp:
        d=Path(tmp);w=World(d/'data',d/'builds',rev)
        runner=web.AppRunner(w.app());await runner.setup()
        site=web.TCPSite(runner,'127.0.0.1',0);await site.start()
        port=site._server.sockets[0].getsockname()[1]
        async def seat(role):
            env=dict(os.environ,QA_SEAT=role,QA_URL=f'ws://127.0.0.1:{port}/ws',QA_REV=rev,
                QA_TOKEN=w.keys[role],XDG_DATA_HOME=str(d/role),XDG_CACHE_HOME=str(d/(role+'-cache')),
                APPDATA=str(d/role),LOCALAPPDATA=str(d/(role+'-cache')),QA_ROUNDS_FIXTURE=str(fixture),
                QA_EXPECT_REJECT=str(int(args.expect_reject)))
            p=await asyncio.create_subprocess_exec(args.engine,'--headless','--audio-driver','Dummy','--path',str(game),
                '--script','res://tools/resident_rounds_lan.gd',env=env,stdout=asyncio.subprocess.PIPE,stderr=asyncio.subprocess.STDOUT)
            try:
                try: out,_=await asyncio.wait_for(p.communicate(),45)
                except TimeoutError:
                    p.kill();out,_=await p.communicate()
                    print(role,'timed out',out.decode('utf-8',errors='replace'),flush=True)
                    raise
                print(role,p.returncode,out.decode('utf-8',errors='replace'),flush=True)
                return p.returncode
            finally:
                if p.returncode is None:
                    try:p.kill()
                    except ProcessLookupError:pass
                    await p.communicate()
        try:
            host=asyncio.create_task(seat('host'))
            for _ in range(120):
                if w.npc_owner=='host' or host.done():break
                await asyncio.sleep(.075)
            codes=await asyncio.gather(host,seat('guest'),return_exceptions=True)
            for code in codes:
                if isinstance(code,BaseException):traceback.print_exception(code)
            rc=0 if all(code==0 for code in codes) else 1
        finally:await runner.cleanup()
        if rc:return rc
        # A fresh production server reconstructs the saved world through its
        # normal validators, not the live in-memory object or a mock database.
        restored=World(d/'data',d/'builds',rev)
        if args.expect_reject:
            ok=not restored.npc_states and not restored.npc_checkpoint
            print('SERVER_RESTART baseline_unaccepted_world_absent=',ok,flush=True)
        else:
            src=json.loads(fixture.read_text())
            ok=(len(restored.npc_profiles)==len(restored.npc_states)==len(restored.npc_checkpoint)==30)
            if ok:
                ok=all(p['name']==o['name'] and p['records']==o['records'] for p,o in zip(restored.npc_profiles,src['profiles']))
                ok=ok and all(r['phase']==o['phase'] and r.get('social_next','')==o.get('social_next','') for r,o in zip(restored.npc_checkpoint,src['checkpoint']))
            active=sum(bool(r.get('social_next')) for r in restored.npc_checkpoint)
            print('SERVER_RESTART accepted=',ok,'residents=',len(restored.npc_checkpoint),'outings=',active,flush=True)
        return 0 if ok else 1
if __name__=='__main__':
    for stream in (sys.stdout,sys.stderr):
        if hasattr(stream,'reconfigure'):stream.reconfigure(encoding='utf-8',errors='backslashreplace')
    parser=argparse.ArgumentParser()
    parser.add_argument('engine');parser.add_argument('game');parser.add_argument('fixture');parser.add_argument('--expect-reject',action='store_true')
    sys.exit(asyncio.run(run(parser.parse_args())))
