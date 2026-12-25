from pathlib import Path
import numpy as np,json,sys
from PIL import Image
w=Path(sys.argv[1])
def geometry(side):
 for line in (w/('geometry-'+side+'.log')).read_text(encoding='utf-8-sig',errors='replace').splitlines():
  if line.startswith('CONTACT_GEOMETRY '):return json.loads(line[17:])
 raise RuntimeError('Missing source geometry witness: '+side)
g0=geometry('reference');g1=geometry('candidate')
assert g0['bad']==g1['bad']==0
for k in g0:
 if k not in ('bad','tests'):assert g0[k]==g1[k],(k,g0[k],g1.get(k))
print('GEOMETRY_IDENTICAL',g0['real_mesh_count'],g0['park_obstacle_count'],g0['collision_samples'],g0['park_total'],'instances')
a=json.loads((w/'candidate/camera.json').read_text());b=json.loads((w/'reference/camera.json').read_text())
assert a.keys()==b.keys()
def read(p):
 x=np.array(Image.open(p).convert('RGB')).astype('float32');assert x.shape==(540,900,3) and x.std()>5;return x
def luminance(x):return x @ np.array([.2126,.7152,.0722],dtype='float32')
def probes(x,p):
 y=luminance(x)
 return np.array([np.median(y[round(v)-2:round(v)+3,round(u)-2:round(u)+3])for u,v in p])
report=[]
for name,metadata in a.items():
 assert np.allclose(metadata['pixels'],b[name]['pixels'],atol=.02)
 off=read(w/'candidate'/(name+'_off.png'));on=read(w/'candidate'/(name+'_on.png'));reference=read(w/'reference'/(name+'_reference.png'))
 summary={'view':name,'same_candidate_scene_pixel_delta':float(np.abs(on-off).mean())}
 if metadata['pixels']:
  p0=probes(off,metadata['pixels']);p1=probes(on,metadata['pixels']);pbase=probes(reference,metadata['pixels'])
  near=1-p1[:3]/np.maximum(p0[:3],1.)
  controls=np.abs(p1[3:]-p0[3:])
  summary.update(grounding_darkening_fraction=near.tolist(),unchanged_far_luma_difference=controls.tolist(),baseline_off_probe_difference=np.abs(pbase-p0).tolist())
  # Exact camera and visible response. Do not equate this localized
  # material measurement with a complete aesthetic acceptance review.
  assert np.median(near)>.015,(name,summary)
  assert max(controls)<4.,(name,summary)
  assert np.median(np.abs(pbase-p0))<8.,(name,summary)
 report.append(summary)
(w/'native-summary.json').write_text(json.dumps(report,indent=2));print('GROUND_NATIVE_PAIRS',report)
