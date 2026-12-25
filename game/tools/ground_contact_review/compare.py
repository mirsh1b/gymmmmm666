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
failures=[]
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
  debug=read(w/'candidate'/(name+'_texture_diagnostic.png'))
  def rgb_probe(im):
   pts=[]
   for u,v in metadata['pixels']:
    x,y=round(u),round(v);pts.append(np.median(im[y-2:y+3,x-2:x+3],axis=(0,1)).tolist())
   return pts
  summary['native_texture_diagnostic_rgb']=rgb_probe(debug)
  d=np.abs(on-off).mean(axis=2)
  near_mask=(d>=5)
  yy,xx=np.where(near_mask)
  if len(xx)>0:
   summary['nearest_changed_pixels_to_projected_points']=[float(np.sqrt(((xx-u)**2+(yy-v)**2).min()))for u,v in metadata['pixels']]
  print('GROUND_NATIVE_PROBES',summary,flush=True)
  if not np.median(near)>.015:failures.append((name,'no physical grounding at real points'))
  if not max(controls)<4.:failures.append((name,'changed far control'))
  if not np.median(np.abs(pbase-p0))<8.:failures.append((name,'baseline mismatch'))
 report.append(summary)
(w/'native-summary.json').write_text(json.dumps(report,indent=2));print('GROUND_NATIVE_PAIRS',report);assert not failures,failures
