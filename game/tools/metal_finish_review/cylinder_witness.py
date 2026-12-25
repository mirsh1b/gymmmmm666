"""Numerical witness for the two neighboring positions at the angular seam.
Uses shader world coordinates of 5 built horizontal bars and 2 rails at each of 5 dip stations.
This is sampling the material, not rendering a screenshot.
"""
import numpy as np, json
from pathlib import Path
w=Path(__file__).parent
def smooth(a,b,v):
 t=np.clip((v-a)/(b-a),0,1);return t*t*(3-2*t)
def fract(v):return v-np.floor(v)
def hash21(x,y):
 qx=fract(x*np.float32(.1031));qy=fract(y*np.float32(.1031));qz=qx
 d=qx*(qy+np.float32(33.33))+qy*(qz+np.float32(33.33))+qz*(qx+np.float32(33.33))
 qx=qx+d;qy=qy+d;qz=qz+d
 return fract((qx+qy)*qz)
def noise(x,y,period=0):
 i=np.floor(x);j=np.floor(y);f=fract(x);g=fract(y);u=f*f*(3-2*f);v=g*g*(3-2*g)
 a0=i%period if period else i;a1=(i+1)%period if period else i+1
 return (hash21(a0,j)*(1-u)+hash21(a1,j)*u)*(1-v)+(hash21(a0,j+1)*(1-u)+hash21(a1,j+1)*u)*v
def surf(angle,along,wx,wz,mode,foot):
 ax=np.arctan2(np.sin(angle),np.cos(angle));sh=wx*.11;sv=wz*.11
 if mode=='old':
  patch=noise(ax*8+sh,along*13+sv);hair=smooth(.82,.98,noise(ax*88,along*3.5))
 else:
  turn=ax/(2*np.pi)+.5;patch=noise(turn*50+sh,along*13+sv,50)
  hair=(1-smooth(.004,.016,foot))*smooth(.82,.98,noise(turn*552+sh,along*3.5+sv,552)) + smooth(.004,.016,foot)*.025
 chips=smooth(.68,.88,patch)
 lane=1-smooth(.135,.235,np.abs(np.abs(along)-.30));worn=np.clip(.10+lane*(.37+.20*patch)+chips*.28+hair*.21,0,1)
 oxide=chips*(1-worn)*.10*.58
 rough=.76*(1-worn)+.3*worn+oxide*.09
 metal=(.04*(1-worn)+.82*worn)*(1-oxide)
 return np.column_stack((rough,metal))
bar=[(0,0),(-5.5,0),(7.5,0),(-9,6.6),(7.6,6.6)]
dips=[(2.75,0),(-9.7,0),(11,0),(-5,8),(11,7.5)]
out={}
for mode in ('old','new'):
 all_diff=[];distant=[]
 for x,z,d in [(a,b,0)for a,b in bar]+[(a+c,b,1)for a,b in dips for c in(-.35,.35)]:
  radius=.034 if d==0 else .035
  l=np.linspace(-1.22 if d==0 else -.85,1.22 if d==0 else .85,241,dtype='f4')
  wx=x+l if not d else np.full_like(l,x+radius);wz=np.full_like(l,z) if not d else z+.05+l
  for footprint in (.001,.021):
   values=[]
   for sign in (-1,1):
    a=np.full_like(l,sign*(np.pi-1.e-6))
    values.append(surf(a,l,wx,wz,mode,footprint))
   q=np.abs(values[0]-values[1]);(all_diff if footprint<.002 else distant).append(q)
 all_diff=np.concatenate(all_diff);dist=np.concatenate(distant);out[mode]={'profiles':len(all_diff),'world_position_gap_mm_max':.035*2.e-6*1000,'close_seam_roughness_p95_max':np.quantile(all_diff[:,0],[.95,1]).tolist(),'close_seam_metallic_p95_max':np.quantile(all_diff[:,1],[.95,1]).tolist(),'far_seam_roughness_p95_max':np.quantile(dist[:,0],[.95,1]).tolist()}
assert out['new']['close_seam_roughness_p95_max'][1]<.002
assert out['new']['close_seam_metallic_p95_max'][1]<.004
assert out['old']['close_seam_roughness_p95_max'][1]>.05
print(json.dumps(out,indent=2));(w/'cylinder-seam.json').write_text(json.dumps(out,indent=2))
