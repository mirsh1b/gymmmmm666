"""Build the selected 100-bind derivative from the public 86-bind stage and public earlier R4, then install the exact narrow presentation changes. Worktree is a disposable official #664 checkout."""
import sys,shutil,hashlib,subprocess as S,json,os
from pathlib import Path
import numpy as np
root,pub,previous=map(lambda x:Path(x).resolve(),sys.argv[1:]);d=Path(__file__).resolve().parent
S.run(['git','-C',root,'apply','--check',d/'presentation.patch'],check=True);S.run(['git','-C',root,'apply',d/'presentation.patch'],check=True)
old=previous/'reviews/cz-windows-664';sys.path.insert(0,str(old));from glbio import GLB
assert S.check_output(['git','-C',root,'rev-parse','HEAD'],text=True).strip()=='388e09b82457691e9031fb7a2f75eec62a5ade1c' and S.check_output(['git','-C',pub,'rev-parse','HEAD'],text=True).strip()=='17ec050e7032946388ed52305807dfadcf8ac319'
g=root/'game';src=pub/'game/assets/cz_athlete';dst=g/'assets/cz_athlete';assert not dst.exists();dst.mkdir()
for name in ['CZ_region_relief_1k.png','CZ_skin_soft_1k.png','CZ_vascular_1k.png','cz03_live.glb.import']:shutil.copy2(src/name,dst/name)
for f in (d/'adapter').iterdir():assert f.suffix in ['.gd','.gdshader','.txt'];shutil.copy2(f,dst/f.name)
s=root/'review-build-private';s.mkdir();C=s/'c.glb';G=s/'g.glb';L=s/'l.glb'
S.run([sys.executable,old/'restore_c.py',src/'cz03_live.glb',C],check=True)
S.run([sys.executable,old/'restore_g.py',C,G],check=True)
o=GLB(G);a=np.load(old/'L-weights.npz');k=a['indices'];assert len(k)==961 and len(set(k))==961;o.atr('JOINTS_0')[k]=a['joints'];o.atr('WEIGHTS_0')[k]=a['weights'];o.save(L)
env=os.environ|{'PYTHONPATH':str(old)};S.run([sys.executable,d/'restore_Q_asset.py',L,dst/'cz03_live.glb'],env=env,check=True)
exp=json.loads((d/'expected-code.json').read_text(encoding='utf-8'));h=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
for rel,ss in exp.items():assert h(root/rel)==ss,('Derived source differs',rel,h(root/rel),ss)
q=g/'cz_integrated_diagnostic';q.mkdir();shutil.copy2(d/'motion.gd',q/'motion.gd')
(q/'start.tscn').write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://cz_integrated_diagnostic/motion.gd" id="1"]\n[node name="ModelProbe" type="Node"]\nscript = ExtResource("1")\n',encoding='utf-8')
f=g/'project.godot';v=f.read_text(encoding='utf-8');entry='run/main_scene="res://main.tscn"';assert v.count(entry)==1
f.write_text(v.replace(entry,'run/main_scene="res://cz_integrated_diagnostic/start.tscn"')+'\n[cz_review]\ngeometry_sha="'+exp['game/assets/cz_athlete/cz03_live.glb']+'"\n',encoding='utf-8')
print('EXACT_COMBINED_PRESENTATION',len(exp),exp['game/assets/cz_athlete/cz03_live.glb'])
