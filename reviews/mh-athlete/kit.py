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
  a=V0[f];yvals=a[:,1] - (.062*np.clip(np.abs(a[:,0])/.177,0,1)**1.4 if kind in ('shorts','trim') else 0.)
  if yvals.max()<ylo or a[:,1].min()>yhi or abs(a[:,0].mean())>.28:continue
  poly=clip(list(np.eye(3)),ylo,True)
  if kind=='shorts':yvals=a[:,1]
  poly=clip(poly,yhi,False)
  if len(poly)<3:continue
  p0=len(U);U.extend((f,i) for i in poly);FF.extend([[p0,p0+i,p0+i+1] for i in range(1,len(poly)-1)])
 # Join the exact same source/edge correspondence across faces: smooth fabric
 # normals and fewer vertices, without changing its cut, dimensions, or training morphology.
 unique={};compact=[];oldnew=[]
 for f,ws in U:
  key=tuple(sorted((int(v),round(float(a),9)) for v,a in zip(f,ws) if abs(a)>1e-8))
  if key not in unique:unique[key]=len(compact);compact.append((f,ws))
  oldnew.append(unique[key])
 FF=[[oldnew[i] for i in row] for row in FF];FF=[f for f in FF if len(set(f))==3];U=compact
 fs=np.array([i for i,w in U]);b=np.array([w for i,w in U]);allv=[];baseV=(V0[fs]*b[:,:,None]).sum(1)
 for v,no in zip(states,alln):
  v0=(v[fs]*b[:,:,None]).sum(1);N=norm((no[fs]*b[:,:,None]).sum(1));y=v0[:,1];a=np.abs(v0[:,0]);sg=np.sign(v0[:,0]);v0+=N*shell
  # Hem extra ease, outside thigh and across the groin; not a recolouring of body polygons.
  ease=np.clip((.98-y)/.28,0,1.3);v0[:,0]+=sg*.0020*ease
  if kind=='shorts':v0[:,2]+=.004*np.clip((v0[:,2]-.03)*10,0,1)*ease
  allv.append(v0)
 W=(wtable[fs]*b[:,:,None]).sum(1);j4,w4=skin4(W)
 uv=np.column_stack((baseV[:,0]*3+baseV[:,2]*2,np.asarray(baseV[:,1])*3))
 return allv,FF,uv,FF,j4,w4
def club_patch(P,F,j4,w4):
 tri0=tri(F);ref=P[0];verts=[];uv=[]
 for v in np.linspace(0,1,4):
  for u in np.linspace(0,1,7):
   xy=np.array([-.155+.049*u,.910+.021*v]);cand=tri0[(ref[tri0][:,:,:2].min(1)<=xy).all(1)&(ref[tri0][:,:,:2].max(1)>=xy).all(1)];best=None
   for f in cand:
    q=ref[f,:2];A=np.column_stack((q[1]-q[0],q[2]-q[0]))
    if abs(np.linalg.det(A))<1e-10:continue
    a,b=np.linalg.solve(A,xy-q[0]);w=np.array([1-a-b,a,b])
    if w.min()<-.00001:continue
    z=w@ref[f,2]
    if best is None or z>best[0]:best=(z,f,w)
   if best is None:raise ValueError(('Patch cannot be on actual cloth',xy))
   verts.append(best[1:]);uv.append([u,v])
 fi=np.asarray([f for f,s in verts]);weights=np.asarray([s for f,s in verts]);states=[]
 for vv in P:
  n=normals(vv,tri0);states.append((weights[:,:,None]*vv[fi]).sum(1)+.0014*norm((weights[:,:,None]*n[fi]).sum(1)))
 table=np.zeros((len(ref),163))
 for k in range(4):np.add.at(table,(np.arange(len(ref)),j4[:,k]),w4[:,k])
 jj,ww=skin4((table[fi]*weights[:,:,None]).sum(1));faces=[]
 for y in range(3):
  for x in range(6):
   a=y*7+x;faces.append([a,a+1,a+8,a+7])
 return states,faces,np.array(uv),faces,jj,ww
