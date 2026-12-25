"""Numerical material properties, not screenshots."""
from pathlib import Path
import numpy as np, json
from hashlib import sha256
source=(Path(__file__).parent.parent.parent/'campus_glazing.gdshader').read_text()
assert 'render_mode cull_back' in source and 'cull_disabled' not in source
assert 'SPECULAR=.50' in source and 'METALLIC=0.' in source
assert 'fresnel=.04+.96*pow(1.-cosine,5.)' in source
assert 'optical_depth=mix(.090,.116,damp)' in source
assert 'exp(-optical_depth/max(.12,cosine))' in source
cosine=np.cos(np.deg2rad(np.arange(901)*.1))
old_alpha=.15+.40*(1-cosine)**2
# Baseline drew both facing sides of the actual 28 mm closed mesh.
legacy_two_surface_approx=1-(1-old_alpha)**2
new={}
for wet in (0.,1.):
 t=(1-(.04+.96*(1-cosine)**5))*np.exp(-(.090+.026*wet)/np.maximum(.12,cosine))
 alpha=1-t
 assert np.max(np.diff(t))<=1e-8 and np.all((0<=alpha)&(alpha<=1))
 assert t[0]>.84 and t[-1]<1e-8
 new[str(wet)]={str(k):float(t[k*10])for k in(0,30,45,60,75,85,90)}
out={'material_source_sha256':sha256(source.encode()).hexdigest(),'checked_cosines_per_wetness':len(cosine),'legacy_two_alpha_estimate_no_band':{str(k):float(1-legacy_two_surface_approx[k*10])for k in(0,30,45,60,75,85,90)},'slab_transmission':new,'meaning':'Shader-formula tests; old estimated double face opacity assumes both fragments pass depth and excludes decorative band. GPU appearance tested separately.'}
print(json.dumps(out))
