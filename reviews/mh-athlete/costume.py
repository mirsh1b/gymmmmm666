from pathlib import Path
import urllib.request,zipfile,sys,json
src=Path(sys.argv[1]);out=src/'costume';out.mkdir(exist_ok=True)
for n in ('default.mhskel','default_weights.mhw'):
 f=out/n
 if not f.exists():f.write_bytes(urllib.request.urlopen('https://raw.githubusercontent.com/makehumancommunity/makehuman/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/rigs/'+n,timeout=60).read())
 assert json.loads(f.read_text())['license']=='CC0'
folders=['hair/short02/','eyebrows/eyebrow012/','hair/short04/','eyes/low-poly/','eyes/materials/','eyebrows/eyebrow008/','skins/young_caucasian_male/','skins/young_caucasian_male2/','clothes/shoes05/']
with zipfile.ZipFile(src/'makehuman-system.zip') as z:
 for n in z.namelist():
  if n.endswith('/') or not n.startswith(tuple(folders)):continue
  f=out/n;f.parent.mkdir(exist_ok=True,parents=True);f.write_bytes(z.read(n))

for rel in ['chin/chin-width-incr','chin/chin-prominent-incr','cheek/l-cheek-bones-incr','cheek/r-cheek-bones-incr','nose/nose-width2-decr']:
 f=src/'targets'/(rel.split('/')[-1]+'.target')
 if not f.exists():f.write_bytes(urllib.request.urlopen('https://raw.githubusercontent.com/makehumancommunity/makehuman/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/targets/'+rel+'.target',timeout=50).read())
 assert 'CC0' in f.read_text()[:1000]
