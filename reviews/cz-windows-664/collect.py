"""Only clean original frames, a 20 fps replay of those frames, and receipt; never package GLBs, donor, EXEs or PCKs."""
import sys,json,hashlib,shutil
from pathlib import Path
import numpy as np
from PIL import Image
src,out=map(lambda x:Path(x).resolve(),sys.argv[1:]);out.mkdir();r=json.loads((src/'case.json').read_text(encoding='utf8'));raw=sorted(src.glob('frame-*.png'))
assert r['display']!='headless' and r['native_driver']=='d3d12' and r['method']=='forward_plus'
assert r['actual_reps']>=1 and r['goal_reached'] and r['walk_control_restored'] and not r['actual_failure']
assert r['skin_bones']==86 and r['driver_bones']==44 and not r['visual_accepted'] and len(raw)==r['camera_pngs']==r['measured_ticks']//3 and len(raw)>=80
assert r['resource_sha'] in {'3daced3b2a76b4889fb804b8334da7f055a411a7e65fb501ba943a34c1cda12b','eb8abeddeb4a949f3fd9c8aa62804447e6b2e3270bcb0cff39adba9107b2eb26'}
frames=[];hashes=[];idx=[];last=None;change=[]
for f in raw:
 with Image.open(f) as im:
  assert im.size==(832,560);im=im.convert('RGB');px=np.asarray(im)[::8,::8].astype(float);assert np.std(px)>8 and np.ptp(px)>64
  if last is not None:change.append(float(np.abs(px-last).mean()))
  last=px;frames.append(im.copy());hashes.append(hashlib.sha256(f.read_bytes()).hexdigest())
assert len(set(hashes))>len(raw)//4 and max(change)>.12
trace=r['physics_trace'];eff=[i for i in range(len(raw)) if trace[(i+1)*3-1][1]=='effort'];assert len(eff)>10
high=max(eff,key=lambda i:trace[(i+1)*3-1][3]);sel=sorted({0,eff[0],(eff[0]+high)//2,high,(high+eff[-1])//2,eff[-1],len(raw)-1})
for i in sel:shutil.copy2(raw[i],out/raw[i].name)
frames[0].save(out/'live-20fps.webp',save_all=True,append_images=frames[1:],duration=50,loop=0,quality=84,method=3)
r.update(original_frame_count=len(raw),original_keyframes=[raw[i].name for i in sel],all_original_png_sha256=hashes,peak_mean_rgb_step=max(change))
(out/'receipt.json').write_text(json.dumps(r,ensure_ascii=False),encoding='utf8')
print('CZ_WINDOWS_EXPORT_PASS',r['exercise'],r['actual_grip'],r['height_cm'],r['mass_kg'],len(raw),'frames',r['native_surface_sha'],r['gpu'],flush=True)
