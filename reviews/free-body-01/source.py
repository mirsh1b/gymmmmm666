"""Public CC0 source inputs only. No account, external model viewer or non-public files."""
from pathlib import Path
import urllib.request,concurrent.futures,shutil,hashlib,zipfile,sys,json
from itertools import product
from time import sleep
root=Path(sys.argv[1]) if len(sys.argv)>1 else Path('assets');root.mkdir(exist_ok=True,parents=True);target=root/'targets';target.mkdir(exist_ok=True)
base='https://raw.githubusercontent.com/makehumancommunity/makehuman/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/'
files=['3dobjs/base.obj']+['targets/macrodetails/'+r+'-male-young.target' for r in ['caucasian','asian','african']]+['targets/macrodetails/universal-male-young-'+m+'muscle-'+f+'weight.target' for m,f in product(['min','average','max'],repeat=2)]
regional=[f'armslegs/{side}-{part}-muscle-incr' for side in ['l','r'] for part in ['lowerarm','upperarm','upperarm-shoulder','lowerleg','upperleg']]+['torso/torso-muscle-pectoral-incr','torso/torso-muscle-dorsi-incr','torso/torso-vshape-incr','torso/torso-scale-depth-incr','stomach/stomach-tone-incr','stomach/stomach-tone-decr','measure/measure-waist-circ-incr','measure/measure-upperarm-circ-incr','measure/measure-thigh-circ-incr','measure/measure-calf-circ-incr','buttocks/buttocks-volume-incr']+[f'armslegs/{side}-{part}-fat-incr' for side in ['l','r'] for part in ['upperarm','lowerarm']]
files+=['targets/'+p+'.target' for p in regional]
def retrieve(url,out):
 if out.exists():return
 for i in range(3):
  try:
   with urllib.request.urlopen(url,timeout=70) as r,out.with_suffix('.partial').open('wb') as f:shutil.copyfileobj(r,f)
   out.with_suffix('.partial').replace(out);return
  except Exception:
   if i==2:raise
   sleep(1+i)
def get(n):
 out=target/n.rsplit('/',1)[1];retrieve(base+n,out)
 if n.endswith('target') and 'CC0' not in out.read_text()[:1000]:raise ValueError('Missing source license: '+n)
with concurrent.futures.ThreadPoolExecutor(8) as pool:list(pool.map(get,files))
pack=root/'makehuman-system.zip'
if not pack.exists():retrieve('https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip',pack)
def sha(b):return hashlib.sha256(b).hexdigest()
assert sha(pack.read_bytes())=='b542127a8e25547c7c29c19f2d1d2adb9a664c80396ecd694095dbc8028a0107'
with zipfile.ZipFile(pack) as z:
 for ext,h in [('obj','4f384d7ec5b0a5f370e24117c8f98dfa7ee2a3b357d9275872ae4393135f2b0e'),('proxy','d8ad7508561445b1739b375618fef0b57e08d15112104ebed01a87286043ed41')]:
  n='male_muscle_13290.'+ext;d=z.read('proxymeshes/male_muscle_13290/'+n);assert sha(d)==h;(root/n).write_bytes(d)
print('Verified CC0 source mesh + proxy and',len(files),'upstream adult male source files')
