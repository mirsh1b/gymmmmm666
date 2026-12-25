"""Only clean original frames, a 20 fps replay of those frames, and receipt; never package GLBs, donor, EXEs or PCKs."""
import sys,json,hashlib,shutil
from pathlib import Path
import numpy as np
from PIL import Image
src,out=map(lambda x:Path(x).resolve(),sys.argv[1:]);out.mkdir();r=json.loads((src/'case.json').read_text(encoding='utf8'));raw=sorted(src.glob('frame-*.png'))
assert r['display']!='headless' and r['native_driver']=='d3d12' and r['method']=='forward_plus'
assert (r['actual_reps']>=1 or r['hold_seconds']>=2.) and r['goal_reached'] and r['walk_control_restored'] and not r['actual_failure']
assert r['skin_bones']==100 and r['driver_bones']==44 and not r['visual_accepted'] and len(raw)==r['camera_pngs']==r['measured_ticks']//3 and len(raw)>=80
assert r['resource_sha']=='d71dcb937f96754fc0c71b433f62a5611ec16742e12222b79cb86b0f3a98136b' and r['integrated_model']
assert r['native_morph_count'] in [9,41] and r['tissue_enabled']==(r['native_morph_count']==41)
assert r['native_morph_count']==9 or r['peak_flex_weight']>.04
assert r['native_surface_sha']=={9:'e67a079213a6f567f8f1ff4236f8ec4d8211ae49ecece9f425b39fdfd24fa1e2',41:'6f287bb7596f64735fa3ec05a2faea744c8976f4936cc88597f52c7e9553da6f'}[r['native_morph_count']]
assert len(r['surface_landmarks'])==len(raw)
visible=[]
for i,row in enumerate(r['surface_landmarks']):
 if row[1]=='effort':
  assert len(row)==9 and np.isfinite(np.array(row[2:],dtype=float)).all()
  visible.append(sum(not behind and 2<=x<830 and 2<=y<558 for x,y,behind in row[2:]))
assert len(visible)>10 and min(visible)>=3,('Native visible surface landmarks',min(visible),len(visible))
if r['exercise'] in [28,33]:assert r['ring_observed_ticks']>100 and r['ring_bad_visible_counts']==0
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
