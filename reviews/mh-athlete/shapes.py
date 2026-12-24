from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"free-body-01"))
from geometry import *
import struct,json,sys
src=Path(sys.argv[1]);out=Path(sys.argv[2]);out.mkdir(exist_ok=True,parents=True);m=Model(src)
from studio_sculpt import StageSurface
sculpt=StageSurface(m,src)
group={}
def read(k):return target(src/'targets'/(k+'.target'),len(m.base))
def acc(n,c):group[n]=group.get(n,0.)+c
for side in ('l','r'):
 for limb,k in [('upperarm',.95),('upperarm-shoulder',.90),('lowerarm',.72),('upperleg',.98),('lowerleg',.80)]:acc('muscle',k*read(side+'-'+limb+'-muscle-incr'))
 for limb,k in [('upperarm',.88),('lowerarm',.41)]:acc('fat',k*read(side+'-'+limb+'-fat-incr'))
for n,k in [('torso-muscle-pectoral-incr',1.0),('torso-muscle-dorsi-incr',1.),('torso-vshape-incr',.58),('torso-scale-depth-incr',.32),('measure-upperarm-circ-incr',.24),('measure-thigh-circ-incr',.36),('measure-calf-circ-incr',.23),('buttocks-volume-incr',.28)]:acc('muscle',k*read(n))
for n,k in [('measure-waist-circ-incr',.98),('buttocks-volume-incr',.52),('stomach-tone-decr',.76)]:acc('fat',k*read(n))
tone=read('stomach-tone-incr')
face=.22*read('chin-width-incr')+.11*read('chin-prominent-incr')+.17*(read('l-cheek-bones-incr')+read('r-cheek-bones-incr'))+.08*read('nose-width2-decr')
def co(t):
 return [('min',-t),('average',1+t)] if t<0 else [('average',1-t),('max',t)]
def upstream(s,percent):
 d=np.interp(percent,[5,9,12,14,26],[-.20,0.,.32,.48,1.])
 # The stock "weight" knob represents overall build, not a medical body-fat percentage.
 a=np.clip(-1+2.55*s,-1,1);w=np.clip(-1+1.91*s+.16*d*max(0.,s),-1,1)
 base=m.base+m.male+face+sum(m.forms[x,y]*u*v for x,u in co(a) for y,v in co(w))
 h=max(0.,(s-.24)/.76)
 if s<0:base=base+(m.forms["min","min"]-m.forms["min","average"])*(-s)
 base=base+group['muscle']*h*(1-.38*d)+group['fat']*d*(.66+.48*s)+tone*h*(1-.84*d)*.66
 return base
def density(f):return 1./((f/100)/900+(1.-f/100)/1100)
def relief(v,a,p):
 from scipy.special import expit
 # All surface displacements are local to the anatomical area and fade with fat.
 # Front is +Z. Positive flesh accents never displace bone tips, neck, feet or head.
 x,y,z=v.T;ax=np.abs(x);sg=np.sign(x);o=v.copy()
 front=expit((z-.074)*44);back=1-front;strength=max(0.,min(1.5,(a-.16)/.87));dry=np.clip((.3+(26-p)/20),.24,1.36)
 def g(a,w):return np.exp(-.5*(a/w)**2)
 def blob(cx,cy,wx,wy):return g(ax-cx,wx)*g(y-cy,wy)
 # Shape the continuous pec fan and axillary fall-off, not two round balls.
 pec=(.018*blob(.105,1.343,.073,.060)-.013*blob(.008,1.33,.012,.075)-.016*blob(.172,1.345,.025,.048)-.010*g(y-(1.281+.12*ax),.014)*g(ax-.091,.073))
 ab=x*0.
 for level,w,shift in [(1.246,.025,.001),(1.188,.028,.004),(1.127,.034,-.002)]:
  ab += .0132*g(ax-.032,.025)*g(y-level-shift*sg,w)-.0078*g(y-level+.029+.022*ax,.009)*g(ax-.045,.027)
 ab-=.0074*g(x,.009)*g(y-1.18,.098)
 ob=.006*g(ax-(.085+.26*(y-1.10)),.016)*g(y-1.13,.086)
 o[:,2]+=strength*dry*front*(pec+ab+ob)
 # Fan outward at the high pectoral insertion without bulging the outer shoulder.
 o[:,0]+=sg*strength*dry*(.0038*blob(.135,1.354,.040,.047))*front
 # Posterior mantle (rhomboids/lat columns) and lumbodorsal relief.
 o[:,2]-=strength*dry*back*(.010*blob(.105,1.367,.070,.073)+.008*blob(.038,1.132,.022,.114)-.005*blob(.005,1.248,.012,.160))
 # Anterior thigh head rolls with a diagonal separation and distal taper.
 o[:,2]+=strength*dry*front*(.009*blob(.121,.662,.043,.117)-.006*g(ax-(.143+.095*(y-.66)),.012)*g(y-.67,.112)+.0065*blob(.099,.552,.028,.061))
 return sculpt.layer(o,a,p)
def specimen(s,p):
 b=upstream(s,p);return relief(m.normalized(m.fit(b)),s,p)
def pick(kg,f):
 lo,hi=-.30,1.55
 for _ in range(18):
  mid=(lo+hi)/2
  if m.volume(specimen(mid,f))*density(f)<kg:lo=mid
  else:hi=mid
 s=(lo+hi)/2;b=upstream(s,f);v=specimen(s,f);return b,v,{'kg':kg,'fat':f,'shape':s,'estimated_kg':m.volume(v)*density(f),'height':float(np.ptp(v[:,1]))}
