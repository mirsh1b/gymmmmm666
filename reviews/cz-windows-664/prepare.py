"""Reproduce the *derived* nominated asset from the project's previous public derivative, inside the disposable runner."""
import sys,shutil,hashlib,subprocess
from pathlib import Path
import numpy as np
from glbio import GLB
root=Path(sys.argv[1]).resolve();pub=Path(sys.argv[2]).resolve();side=sys.argv[3];here=Path(__file__).parent.resolve()
assert side in ('G','L')
pin='17ec050e7032946388ed52305807dfadcf8ac319'
assert subprocess.check_output(['git','-C',pub,'rev-parse','HEAD'],text=True).strip()==pin
src=pub/'game/assets/cz_athlete';dst=root/'game/assets/cz_athlete';assert not dst.exists()
shutil.copytree(src,dst);old=src/'cz03_live.glb';C=root/'review-c.glb';G=root/'review-g.glb';out=dst/'cz03_live.glb'
subprocess.run([sys.executable,str(here/'restore_c.py'),str(old),str(C)],check=True)
subprocess.run([sys.executable,str(here/'restore_g.py'),str(C),str(G)],check=True)
if side=='G':shutil.copy2(G,out)
else:
 d=GLB(G);a=np.load(here/'L-weights.npz');k=a['indices'];assert len(k)==961 and len(set(k))==961;d.atr('JOINTS_0')[k]=a['joints'];d.atr('WEIGHTS_0')[k]=a['weights'];d.save(out)
want={'G':'3daced3b2a76b4889fb804b8334da7f055a411a7e65fb501ba943a34c1cda12b','L':'eb8abeddeb4a949f3fd9c8aa62804447e6b2e3270bcb0cff39adba9107b2eb26'}[side]
assert hashlib.sha256(out.read_bytes()).hexdigest()==want
shutil.copy2(here/'volume_palette.gd',dst/'volume_palette.gd')
review=root/'game/cz_664_diagnostic';review.mkdir();shutil.copy2(here/'motion.gd',review/'motion.gd')
with (dst/'CREDITS.txt').open('a',encoding='utf8') as f:f.write('\nPrivate QA derivative: localized adaptation of upper arm to forearm weights, visual shoulder and elbow supports. Harshit Prajapati / CharacterZone; CC BY 4.0. No creator endorsement.\n')
(review/'start.tscn').write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://cz_664_diagnostic/motion.gd" id="1"]\n[node name="ModelProbe" type="Node"]\nscript = ExtResource("1")\n',encoding='utf8')
cfg=root/'game/project.godot';original=cfg.read_text(encoding='utf8');entry='run/main_scene="res://main.tscn"';assert original.count(entry)==1
cfg.write_text(original.replace(entry,'run/main_scene="res://cz_664_diagnostic/start.tscn"'),encoding='utf8')
with (root/'game/project.godot').open('a',encoding='utf8') as f:f.write('\n[cz_review]\ngeometry_sha="'+want+'"\n')
print('Exact licensed derived test geometry',side,want,flush=True)
