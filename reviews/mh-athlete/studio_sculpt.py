"""Surface-local muscle/fat layers in SI units, on the real stock topology.
Shape rests before the original skeletal skinning. No regional displacement is coupled to a joint angle.
"""
import numpy as np,json
from scipy.special import expit
from scipy.sparse import coo_matrix,diags
class StageSurface:
 def __init__(self,m,src):
  self.m=m
  edges=np.vstack((m.tris[:,[0,1]],m.tris[:,[1,2]],m.tris[:,[2,0]]));edges=np.concatenate([edges,edges[:,::-1]])
  a=coo_matrix((np.ones(len(edges)),(edges[:,0],edges[:,1])),shape=(len(m.real),len(m.real))).tocsr()
  a.data[:]=1.;self.adj=diags(1./np.maximum(1.,np.asarray(a.sum(1)).ravel()))@a
  w=json.loads((src/'costume/default_weights.mhw').read_text())['weights']
  def semantic(keys):
   buf=np.zeros(len(m.base))
   for n,row in w.items():
    if any(n.startswith(k) for k in keys):
     for i,v in row:buf[i]+=v
   return np.clip((buf[m.ids]*m.w).sum(1),0.,1.)
  self.upper=semantic(['upperarm']);self.lower=semantic(['lowerarm']);self.legs=semantic(['upperleg','lowerleg']);self.core=semantic(['spine','clavicle','shoulder','breast','pelvis'])
 def layer(self,v,s,p):
  x,y,z=v.T;ax=np.abs(x);sg=np.sign(x);m=self.m;out=v.copy()
  ga=lambda a,w:np.exp(-.5*(a/w)**2)
  env=lambda low,high,edge,t:expit((t-low)/edge)*expit((high-t)/edge)
  fat=np.interp(p,[5,9,12,14,26],[-.20,0.,.32,.48,1.0]);drive=np.clip((s-.24)/.76,0,1.30);lean=np.clip(1.-fat*.94,.08,1.2)
  # Anatomical normals on the continuous surface: subcutaneous tissue follows arms,
  # lower back, flanks and legs rather than being stuck on the navel.
  i=m.tris;c=np.cross(v[i[:,1]]-v[i[:,0]],v[i[:,2]]-v[i[:,0]]);norms=np.zeros_like(v)
  for n in range(3):np.add.at(norms,i[:,n],c)
  norms/=np.maximum(np.linalg.norm(norms,axis=1)[:,None],1e-12)
  sp=expit((ax-.065)/.023)*self.core
  front=expit((z-.054)/.025);back=1-front;lat=expit((ax-.118)/.023);thor=env(1.05,1.48,.027,y)
  area=thor*self.core
  # The lat is ONE long oblique sheet; at its insertion it turns anteriorly,
  # rather than making an independent sphere under the upper arm. Neighbour
  # relaxation is local to the posterior axillary wall, preserving shoulder tip.
  rim=env(.96,1.43,.043,y)*expit((ax-(.063+.20*np.clip(y-1.11,0.,.33)))/.015)*self.core*(.34+.66*back)
  avg=self.adj@v;avg2=self.adj@avg;out+=((avg*.40+avg2*.60)-v)*(rim*np.minimum(1.1,.10+.91*drive))[:,None]
  fan=ga(y-1.263,.113)*env(.082,.239,.023,ax)*self.core
  out[:,0]+=sg*drive*(.0122*fan*(.30+.7*back)-.0089*area*ga(y-1.353,.040)*ga(ax-.205,.034))
  out[:,2]-=drive*back*self.core*(.0102*ga(ax-(.076+.28*(y-1.18)),.053)*ga(y-1.254,.111)+.0063*ga(ax-.061,.028)*ga(y-1.342,.070))
  # Trapezius, scapular plane and lumbodorsal midline: broad overlapping tensional
  # surfaces interrupted by one shallow diagonal, not parallel muscle sausages.
  out[:,2]-=drive*lean*self.core*back*(.0075*ga(y-(1.459-.46*ax),.041)*ga(ax-.074,.079)+.0065*ga(ax-.036,.026)*ga(y-1.123,.101)-.0054*ga(x,.014)*ga(y-1.292,.135)-.0039*ga(y-(1.367-.49*ax),.016)*ga(ax-.107,.042))
  # Lean forward relief tapers at sternum, iliac crest and clavicle. Smooth
  # unilateral variation keeps the six-pack and quad insertions off a perfect grid.
  mask=drive*lean*self.core*front
  out[:,2]+=mask*(.0038*ga(y-(1.395-.14*ax),.025)*ga(ax-.110,.068)-.0028*ga(y-(1.273+.15*ax),.013)*ga(ax-.112,.050)+.0036*ga(ax-(.089+.25*(y-1.13)),.017)*ga(y-1.151,.070))
  knee=self.legs*drive*lean*front
  out[:,2]+=knee*(.0091*ga(ax-(.128+.13*(y-.66)),.035)*ga(y-.680,.111)+.0053*ga(ax-.086,.023)*ga(y-.554,.046)-.0052*ga(ax-(.124+.16*(y-.55)),.013)*ga(y-.622,.074))
  lateral=sp*env(.94,1.19,.043,y)*(.4+.6*(1.-np.abs(norms[:,2])))
  padding=(.0124*self.upper+.0062*self.lower+.0068*self.legs+ .0170*lateral+.0104*back*sp*ga(y-1.037,.091))
  out+=norms*(fat*padding)[:,None]
  # Retain soft slip under the arm; surface relaxation smooths separation at high fat.
  smooth=(.32*self.upper+.19*self.lower+.15*self.legs+.25*thor*self.core)*max(0,fat)
  out+=(avg-v)*smooth[:,None]
  # Clearance in the opposed inner thighs and gluteal fold. Use UNDEFORMED side
  # correspondence: heavy morphs can cross the centreline; using current x
  # flips the wrong half. Smoothly decompress the buried seam (not the silhouette).
  ref=m.normalized(m.real);rx=ref[:,0]; ry=ref[:,1]; rsg=np.tanh(rx/.009)
  fold=np.exp(-.5*(rx/.051)**2)*env(.69,1.035,.030,ry)
  out[:,0]+=rsg*fold*np.maximum(0.,(.023*drive+.009*max(0,fat)))
  return out
