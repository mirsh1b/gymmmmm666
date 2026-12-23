from pathlib import Path
import numpy as np
from itertools import product
def read_obj(file):
 v=[];u=[];pf=[];pt=[]
 for l in file.read_text().splitlines():
  a=l.split()
  if not a:continue
  if a[0]=='v':v.append(tuple(map(float,a[1:4])))
  elif a[0]=='vt':u.append(tuple(map(float,a[1:3])))
  elif a[0]=='f':
   items=[q.split('/') for q in a[1:]];pf.append([int(q[0])-1 for q in items]);pt.append([int(q[1])-1 if len(q)>1 and q[1] else 0 for q in items])
 return np.asarray(v),np.asarray(u),pf,pt
def target(file,n):
 out=np.zeros((n,3))
 with file.open() as f:
  for row in f:
   v=row.split()
   if len(v)==4 and v[0].isdigit():out[int(v[0])]=list(map(float,v[1:]))
 return out
class Model:
 def __init__(self,src):
  self.real,self.uv,self.faces,self.faceuv=read_obj(src/'male_muscle_13290.obj')
  self.base=read_obj(src/'targets/base.obj')[0]
  st=(src/'male_muscle_13290.proxy').read_text().split('verts 0')[1]
  rows=[r.split() for r in st.splitlines() if r.strip()]
  self.ids=[];self.w=[];self.offset=[]
  for t in rows:
   if len(t)==1:self.ids.append([int(t[0])]*3);self.w.append([1.,0.,0.]);self.offset.append([0,0,0])
   else:self.ids.append([int(x) for x in t[:3]]);self.w.append([float(x) for x in t[3:6]]);self.offset.append([float(x) for x in t[6:9]])
  self.ids=np.asarray(self.ids);self.w=np.asarray(self.w);self.offset=np.asarray(self.offset);self.tris=np.asarray([[f[0],f[i],f[i+1]] for f in self.faces for i in range(1,len(f)-1)])
  T=lambda n:target(src/'targets'/(n+'.target'),len(self.base))
  self.male=sum(T(r+'-male-young') for r in ('caucasian','asian','african'))/3.
  self.forms={(m,f):T('universal-male-young-'+m+'muscle-'+f+'weight') for m,f in product(('min','average','max'),repeat=2)}
  assert len(self.real)==len(rows)==13290
 def fit(self,b):
  v=(b[self.ids]*self.w[:,:,None]).sum(1)
  scale=[abs(b[5399,0]-b[11998,0])/1.434,abs(b[791,1]-b[881,1])/2.4098,abs(b[962,2]-b[5320,2])/2.0001]
  return v+self.offset*scale
 def normalized(self,b):
  b=b.copy();b[:,1]-=b[:,1].min();b*=1.78/(b[:,1].max()-b[:,1].min());return b
 def verts(self,m,f):
  weights=lambda t:[('min',-t),('average',1+t)] if t<0 else [('average',1-t),('max',t)]
  d=sum(self.forms[a,c]*b*e for a,b in weights(m) for c,e in weights(f))
  # Preserve the OBJ's exact local details, displace by the assigned MakeHuman surface delta.
  return self.normalized(self.real + self.fit(self.base+self.male+d)-self.fit(self.base))
 def volume(self,xyz):
  a,b,c=(xyz[self.tris[:,i]] for i in range(3));return abs(np.einsum('ij,ij->',a,np.cross(b,c)))/6
if __name__=='__main__':
 import sys
 m=Model(Path(sys.argv[1]));print('raw reconstruction', np.percentile(np.linalg.norm(m.real-m.fit(m.base),axis=1),[0,50,95,100]))
 for a in [-1,0,1]:
  for b in [-1,0,1]:
   v=m.verts(a,b); print(a,b,'volume',round(m.volume(v)*1000,1),'xyz',np.round(np.ptp(v,axis=0),3))
