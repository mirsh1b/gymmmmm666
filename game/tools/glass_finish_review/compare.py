from pathlib import Path
import numpy as np, json,sys
from PIL import Image
w=Path(sys.argv[1]);before=json.loads((w/'before/witness.json').read_text());after=json.loads((w/'after/witness.json').read_text())
assert before==after and len(before)==6
assert before['01-hall-front']['cos_to_pane']>.9 and before['02-hall-oblique']['cos_to_pane']<.45
assert before['03-hall-inside']['cos_to_pane']>.9
def read(p):
 x=np.array(Image.open(p).convert('RGB')).astype('int16');assert x.shape==(510,850,3) and x.std()>5;return x
report=[]
for name,meta in before.items():
 assert meta["viewport_scale"]==1. and meta["logical_size"]==meta["raw_size"]==[850,510]
 a=read(w/'before'/(name+'.png'));b=read(w/'after'/(name+'.png'))
 deltas=[]
 for u,v in meta['pixel_probes']:
  x,y=round(u),round(v);deltas.append(float(np.abs(a[y-5:y+6,x-5:x+6]-b[y-5:y+6,x-5:x+6]).mean()))
 report.append({'view':name,'same_native_frame_size':[850,510],'cos_to_real_surface':meta['cos_to_pane'],'measured_RGB_delta_on_actual_pane':deltas})
assert np.median([d for r in report for d in r['measured_RGB_delta_on_actual_pane']])>.5
(w/'native-summary.json').write_text(json.dumps(report,indent=2));print('SLAB_NATIVE_PAIRS',report)
