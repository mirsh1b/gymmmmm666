import numpy as np
from geometry_utils import *
def cloth_patch(V0,states,faces,wtable,ylo,yhi,shell,kind):
 # Clip the source skin triangles at clean sew lines. Retain barycentric correspondences,
 # so every fibre follows the 3D morph and bone weights on either side of the hem.
 src=tri(faces);alln=[normals(v,src) for v in states]
 U=[];FF=[];weights=[]
 def clip(poly,y,above):
  if not poly:return []
  o=[];a=poly[-1];ya=np.dot(yvals,a)-y
  for b in poly:
   yb=np.dot(yvals,b)-y;ain=ya>=-1e-8 if above else ya<=1e-8;bin=yb>=-1e-8 if above else yb<=1e-8
   if ain!=bin:o.append(a+(b-a)*ya/(ya-yb))
   if bin:o.append(b)
   a=b;ya=yb
  return o
 for f in src:
  a=V0[f];yvals=a[:,1]
  if yvals.max()<ylo or yvals.min()>yhi or abs(a[:,0].mean())>.28:continue
  poly=clip(clip(list(np.eye(3)),ylo,True),yhi,False)
  if len(poly)<3:continue
  p0=len(U);U.extend((f,i) for i in poly);FF.extend([[p0,p0+i,p0+i+1] for i in range(1,len(poly)-1)])
 fs=np.array([i for i,w in U]);b=np.array([w for i,w in U]);allv=[];baseV=(V0[fs]*b[:,:,None]).sum(1)
 for v,no in zip(states,alln):
  v0=(v[fs]*b[:,:,None]).sum(1);N=norm((no[fs]*b[:,:,None]).sum(1));y=v0[:,1];a=np.abs(v0[:,0]);sg=np.sign(v0[:,0]);v0+=N*shell
  # Hem extra ease, outside thigh and across the groin; not a recolouring of body polygons.
  ease=np.clip((.98-y)/.28,0,1.3);v0[:,0]+=sg*.0065*ease
  if kind=='shorts':v0[:,2]+=.004*np.clip((v0[:,2]-.03)*10,0,1)*ease
  allv.append(v0)
 W=(wtable[fs]*b[:,:,None]).sum(1);j4,w4=skin4(W)
 uv=np.column_stack((baseV[:,0]*3+baseV[:,2]*2,np.asarray(baseV[:,1])*3))
 return allv,FF,uv,FF,j4,w4
