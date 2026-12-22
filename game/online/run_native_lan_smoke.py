import os,sys,asyncio,tempfile,subprocess
from pathlib import Path
from aiohttp import web
g=Path(__file__).resolve().parents[1]
engine=sys.argv[1] if len(sys.argv)>1 else 'godot'
events='--resident-sports' in sys.argv[2:]
probe='res://tools/resident_sport_lan.gd' if events else 'res://tools/native_lan_smoke.gd'
sys.path.insert(0,str(g/'online'));from host import World
async def run():
 with tempfile.TemporaryDirectory(prefix='dvor-sports-net-') as tmp:
  d=Path(tmp);rev=subprocess.check_output(['git','-C',str(g),'rev-parse','HEAD']).decode().strip();w=World(d/'data',d/'builds',rev)
  runner=web.AppRunner(w.app());await runner.setup();site=web.TCPSite(runner,'127.0.0.1',0);await site.start()
  port=site._server.sockets[0].getsockname()[1]
  async def seat(role):
   env=os.environ.copy();env.update(QA_SEAT=role,QA_URL=f'ws://127.0.0.1:{port}/ws',QA_REV=rev,QA_TOKEN=w.keys[role],XDG_DATA_HOME=str(d/role))
   p=await asyncio.create_subprocess_exec(engine,'--headless','--path',str(g),'--script',probe,env=env,stdout=asyncio.subprocess.PIPE,stderr=asyncio.subprocess.STDOUT)
   try: out,_=await asyncio.wait_for(p.communicate(),85 if events else 45)
   except TimeoutError:p.kill();await p.wait();raise
   print(role,p.returncode,out.decode(errors='replace')[-3300:]);return p.returncode
  try:rc=await asyncio.gather(seat('host'),seat('guest'))
  finally:await runner.cleanup()
  return max(rc)
sys.exit(asyncio.run(run()))
