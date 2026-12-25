from pathlib import Path
import numpy as np
from PIL import Image
import sys,json
w=Path(sys.argv[1]);uns=[];expected=('01-warm-pull-grip','02-noon-bar','03-rain-dip','04-silver-dip')
for n in expected:
 b=np.array(Image.open(w/'before'/(n+'.png')).convert('RGB')).astype('int16');a=np.array(Image.open(w/'after'/(n+'.png')).convert('RGB')).astype('int16');assert b.shape==a.shape and b.std()>4 and a.std()>4
 h,wid=b.shape[:2];roi=np.abs(a[h//2-h//8:h//2+h//8,wid//3:2*wid//3]-b[h//2-h//8:h//2+h//8,wid//3:2*wid//3]);uns.append(dict(view=n,width=wid,height=h,center_mean_rgb_difference=float(roi.mean()),center_changed_pixels=int(np.any(roi>2,axis=2).sum())))
assert sum(v['center_changed_pixels'] for v in uns)>64
(w/'native-centered-patches.json').write_text(json.dumps(uns,indent=2));print('NATIVE_PAIRS',uns)
