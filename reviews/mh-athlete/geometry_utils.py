from pathlib import Path
import numpy as np
from collections import defaultdict
def norm(x):return x/np.maximum(np.linalg.norm(x,axis=-1,keepdims=True),1e-12)
def tri(faces):
 return np.asarray([[f[0],f[i],f[i+1]] for f in faces for i in range(1,len(f)-1)])
def normals(v,inds):
 cross=np.cross(v[inds[:,1]]-v[inds[:,0]],v[inds[:,2]]-v[inds[:,0]]);n=np.zeros_like(v)
 for i in range(3):np.add.at(n,inds[:,i],cross)
 return norm(n)
def split_uv(faces,faceuv):
 keys={};vlist=[];ulist=[];ts=[]
 for f,us in zip(faces,faceuv):
  row=[]
  for i,j in zip(f,us):
   if (i,j) not in keys:keys[i,j]=len(vlist);vlist.append(i);ulist.append(j)
   row.append(keys[i,j])
  ts.extend([[row[0],row[i],row[i+1]] for i in range(1,len(row)-1)])
 return np.array(vlist),np.array(ulist),np.asarray(ts)
class Fit:
 def __init__(self,path,n):
  lines=path.read_text().splitlines();self.scale=[]
  for s in ('x','y','z'):
   row=next(l for l in lines if l.startswith(s+'_scale')).split();self.scale.append((int(row[1]),int(row[2]),float(row[3])))
  start=next(i for i,l in enumerate(lines) if l.strip().startswith('verts '));ids=[];ws=[];ds=[]
  for l in lines[start+1:]:
   t=l.split()
   if not t or not t[0].lstrip('-').isdigit():continue
   if len(t)==1:ids.append([int(t[0])]*3);ws.append([1.,0.,0.]);ds.append([0.,0.,0.])
   elif len(t)==9:ids.append(list(map(int,t[:3])));ws.append(list(map(float,t[3:6])));ds.append(list(map(float,t[6:])))
   else:raise ValueError((path,l))
   if len(ids)==n:break
  assert len(ids)==n
  self.ids=np.asarray(ids);self.w=np.asarray(ws);self.offset=np.asarray(ds)
 def apply(self,b):
  scales=[abs(b[i,k]-b[j,k])/d for k,(i,j,d) in enumerate(self.scale)];return (b[self.ids]*self.w[:,:,None]).sum(1)+self.offset*scales
def skin4(w,root=0):
 w=np.maximum(w,0);r=w.sum(1)<1e-10
 w[r,root]=1.
 ix=np.argpartition(w,-4,axis=1)[:,-4:];t=np.take_along_axis(w,ix,axis=1);order=np.argsort(-t,axis=1);w4=np.take_along_axis(t,order,axis=1);j4=np.take_along_axis(ix,order,axis=1)
 return np.asarray(j4,dtype=np.uint8),np.asarray(w4/np.maximum(w4.sum(1,keepdims=True),1e-12),np.float32)
def weighted4(wtable,fit):
 return skin4(sum(wtable[fit.ids[:,j]]*fit.w[:,j:j+1] for j in range(3)))
def quat(M):
 # Unit quaternion xyzw of right-handed orthogonal 3x3 matrix.
 from scipy.spatial.transform import Rotation
 return Rotation.from_matrix(M).as_quat().tolist()
def make_rig(b,skel,weight,m):
 js=skel['joints']; bones=skel['bones'];names=[]
 def push(n):
  if n in names:return
  p=bones[n]['parent']
  if p:push(p)
  names.append(n)
 for n in bones:push(n)
 idx={n:i for i,n in enumerate(names)};world=[]
 surface=m.fit(b);miny=surface[:,1].min();scale=1.78/np.ptp(surface[:,1])
 def co(k):v=b[js[k]].mean(0).copy();v[1]-=miny;return v*scale
 for n in names:
  o=bones[n];h,t=co(o['head']),co(o['tail']);Y=norm(t-h);axis=np.array([0.,0.,1.]) if abs(Y[2])<.9 else np.array([1.,0.,0.]);X=norm(np.cross(Y,axis));Z=norm(np.cross(X,Y));M=np.eye(4);M[:3,:3]=np.column_stack((X,Y,Z));M[:3,3]=h;world.append(M)
 table=np.zeros((len(b),len(names)))
 for n,rows in weight['weights'].items():
  if n in idx:
   for vi,we in rows:table[vi,idx[n]]=we
 nodes=[]
 for i,n in enumerate(names):
  pa=bones[n]['parent'];M=np.linalg.inv(world[idx[pa]])@world[i] if pa else world[i];nodes.append({'name':n,'translation':M[:3,3].tolist(),'rotation':quat(M[:3,:3])})
 for i,n in enumerate(names):
  if bones[n]['parent']:nodes[idx[bones[n]['parent']]].setdefault('children',[]).append(i)
 return names,idx,world,table,nodes
