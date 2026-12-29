"""Fit verified CC0 MakeHuman hair cards to the existing D7 head. No new body.
Source inputs: official hm08-base.obj, extracted short02/short03/bob01 folders
and official bodyparts05_cc0.zip. Individual source hashes in LICENSE record.
Reconstruct each asset on hm08 from the original MHCLO barycentric bindings
before registered head fit. Keep original UV topology; only groom vertices
are moved. Result is CC0 derivative, no MakeHuman base mesh shipped.
"""
import argparse,hashlib,io,json,struct,zipfile
from pathlib import Path
import numpy as np
from PIL import Image
import zstandard
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/cz_d7/groom'
def read_obj(text, only_body=False):
 v=[];uv=[];faces=[];body=True
 for l in text.splitlines():
  t=l.split()
  if not t:continue
  if t[0]=='v':v.append([float(x) for x in t[1:4]])
  elif t[0]=='vt':uv.append([float(x) for x in t[1:3]])
  elif t[0]=='g' and only_body:body=t[1]=='body'
  elif t[0]=='f' and body:
   q=[tuple(int(x) if x else 0 for x in token.split('/')[:2]) for token in t[1:]]
   for k in range(1,len(q)-1):faces.append([q[0],q[k],q[k+1]])
 return np.asarray(v),np.asarray(uv),np.asarray(faces)-1
def mh_fit(text,base):
 assert 'license CC0' in text or 'explicitly released as CC0' in text
 scale=np.ones(3);rows=[];found=False
 for l in text.splitlines():
  t=l.split()
  if not t:continue
  if t[0] in ('x_scale','y_scale','z_scale'):
   i='xyz'.index(t[0][0]);scale[i]=abs(base[int(t[1]),i]-base[int(t[2]),i])/float(t[3])
  elif t[0]=='verts':found=True
  elif found and t[0].isdigit() and len(t)==9:rows.append(t)
  elif found and t[0] in ('weights','delete_verts'):break
 a=np.asarray(rows,float)
 return np.sum(base[a[:,:3].astype(int)]*a[:,3:6,None],axis=1)+a[:,6:]*scale
def map_head(v):
 # Registration from measured source and D7 scalp, chin, lips, eye level.
 q=v.copy();q[:,0]*=.107
 q[:,1]=np.interp(q[:,1],[5.3,6.0,6.53,6.72,6.95,7.20,7.50,8.49,9.3],[1.455,1.520,1.578,1.595,1.615,1.650,1.670,1.780,1.870])
 q[:,2]=q[:,2]*.119-.078
 return q
def d7_head():
 blob=zstandard.ZstdDecompressor().decompress((ROOT/'assets/cz_d7/CZ_D7_runtime_candidate.glb.zst').read_bytes())
 assert hashlib.sha256(blob).hexdigest()=='3e53d71c070b76bcdac2a2d566ac0f40e8f4702e32f56c04f3673ebbfc4975ad'
 n=struct.unpack_from('<I',blob,12)[0];doc=json.loads(blob[20:20+n]);raw=blob[28+n:]
 def arr(k):
  a=doc['accessors'][k];v=doc['bufferViews'][a['bufferView']];dtype={5126:'<f4',5125:'<u4',5123:'<u2'}[a['componentType']];w={'SCALAR':1,'VEC3':3}[a['type']]
  return np.frombuffer(raw,dtype=dtype,offset=v.get('byteOffset',0)+a.get('byteOffset',0),count=a['count']*w).reshape(-1,w)
 node=next(x for x in doc['nodes'] if x.get('name')=='CZ • anatomical skin')
 p=doc['meshes'][node['mesh']]['primitives'][0];v=arr(p['attributes']['POSITION']);i=arr(p['indices']).reshape(-1,3)
 return v,i
class RayHead:
 def __init__(self,v,faces,center):
  pts=v[faces];pts=pts[pts[:,:,1].min(1)>1.455]-center;self.n0=pts[:,0,:];self.e1=pts[:,1,:]-pts[:,0,:];self.e2=pts[:,2,:]-pts[:,0,:];self.c=center
 def radii(self,dirs,origins):
  out=[]
  for d,o in zip(dirs,origins):
   s=o-self.n0;q=np.cross(s,self.e1);num=np.einsum('ij,ij->i',self.e2,q)
   h=np.cross(d,self.e2);a=np.einsum('ij,ij->i',self.e1,h)
   valid=np.abs(a)>1e-12
   inv=np.divide(1.,a,out=np.zeros_like(a),where=valid)
   u=inv*np.einsum('ij,ij->i',s,h);v=inv*np.einsum('ij,j->i',q,d);t=inv*num
   mask=valid&(u>=-1e-7)&(v>=-1e-7)&((u+v)<=1+1e-7)&(t>0.)
   out.append(np.max(t[mask],initial=0.))
  return np.asarray(out)
def fit_surface(points,src,dst,name):
 center=dst.c;d=points-center;origins=np.zeros_like(d);origins[:,1]=d[:,1];d[:,1]=0.
 dist=np.linalg.norm(d,axis=1);dirs=d/np.maximum(dist[:,None],1e-8)
 a=src.radii(dirs,origins);b=dst.radii(dirs,origins)
 ok=(a>0)&(b>0)
 desired=dist.copy();desired[ok]=np.maximum(b[ok]+.0012,dist[ok]+np.clip(b[ok]-a[ok],-.025,.025))
 q=center+origins+dirs*desired[:,None]
 print(name,'vertices',len(q),'rays',int(ok.sum()),'min radial clearance mm',round(float((desired[ok]-b[ok]).min()*1000),3),'bounds',q.min(0).round(4),q.max(0).round(4),'max adjustment mm',round(float(np.max(np.linalg.norm(q-points,axis=1))*1000),3))
 return q
def output_glb(target,p,uv,faces):
 normals=np.zeros_like(p);ix=faces[:,:,0]
 n=np.cross(p[ix[:,1]]-p[ix[:,0]],p[ix[:,2]]-p[ix[:,0]])
 for k in range(3):np.add.at(normals,ix[:,k],n)
 normals/=np.maximum(np.linalg.norm(normals,axis=1,keepdims=True),1e-10)
 # Duplicate only at actual UV seam; upload compact portable glTF.
 pairs,idx=np.unique(faces.reshape(-1,2),axis=0,return_inverse=True)
 v=p[pairs[:,0]].astype('<f4');nor=normals[pairs[:,0]].astype('<f4');tex=uv[pairs[:,1]].astype('<f4');tex[:,1]=1-tex[:,1]
 idx=idx.astype('<u2' if len(v)<65536 else '<u4')
 payload=b'';views=[];access=[]
 for i,(a,typ,component) in enumerate([(v,'VEC3',5126),(nor,'VEC3',5126),(tex,'VEC2',5126),(idx,'SCALAR',5123 if idx.dtype.itemsize==2 else 5125)]):
  payload+=b'\0'*((-len(payload))%4);off=len(payload);data=a.tobytes();payload+=data
  views.append(dict(buffer=0,byteOffset=off,byteLength=len(data),target=34963 if i==3 else 34962))
  acc=dict(bufferView=i,componentType=component,count=len(a),type=typ)
  if i==0:acc.update(min=v.min(0).tolist(),max=v.max(0).tolist())
  access.append(acc)
 payload+=b'\0'*((-len(payload))%4)
 doc=dict(asset={'version':'2.0','generator':'DVOR CC0 groom fit'},scene=0,scenes=[{'nodes':[0]}],nodes=[{'mesh':0}],meshes=[{'primitives':[{'attributes':{'POSITION':0,'NORMAL':1,'TEXCOORD_0':2},'indices':3,'mode':4}]}],buffers=[{'byteLength':len(payload)}],bufferViews=views,accessors=access)
 info=json.dumps(doc,separators=(',',':')).encode();info+=b' '*((-len(info))%4)
 target.write_bytes(struct.pack('<III',0x46546c67,2,12+8+len(info)+8+len(payload))+struct.pack('<II',len(info),0x4e4f534a)+info+struct.pack('<II',len(payload),0x004e4942)+payload)
def output_texture(target,blob,size):
 im=Image.open(io.BytesIO(blob)).convert('RGBA');im.thumbnail((size,size),Image.Resampling.LANCZOS)
 # Preserve original colored RGBA texture and actual alpha cards losslessly.
 im.save(target,lossless=True,quality=100,method=6)
def main(args):
 OUT.mkdir(parents=True,exist_ok=True)
 base,_,faces=read_obj(args.base.read_text(),True)
 assert hashlib.sha256(args.base.read_bytes()).hexdigest()=='8e761e6624b8f54536409135d1636da63b32486a90d4897f84e121d144f6fb4c'
 sv=map_head(base);dv,di=d7_head();center=np.array([0.,1.665,-.012]);s=RayHead(sv,faces[:,:,0],center);d=RayHead(dv,di,center)
 for name in ['short02','short03','bob01']:
  folder=args.hair/name;ob=folder/(name+'.obj');cl=folder/(name+'.mhclo');tx=folder/(name+'_diffuse.png')
  v,uv,f=read_obj(ob.read_text());native=mh_fit(cl.read_text(),base);assert len(native)==len(v)
  p=fit_surface(map_head(native),s,d,name)
  output_glb(OUT/(name+'.glb'),p,uv,f);output_texture(OUT/(name+'.webp'),tx.read_bytes(),768)
 with zipfile.ZipFile(args.beard) as z:
  assert hashlib.sha256(args.beard.read_bytes()).hexdigest()=='262bba42246f85b2a91f493dd920296b258a3b4544eb495c91c4d08e57c528fd'
  for name,folder in [('viking_beard','rehmanpolanski_beard_viking'),('viking_moustache','rehmanpolanski_moustache_viking')]:
   names=[f for f in z.namelist() if '/'+folder+'/' in f]
   ob=next(f for f in names if f.endswith('.obj'));cl=next(f for f in names if f.endswith('.mhclo'));tx=next(f for f in names if f.lower().endswith('.png'))
   v,uv,f=read_obj(z.read(ob).decode());raw=mh_fit(z.read(cl).decode(),base);assert len(raw)==len(v)
   p=map_head(raw)
   if name=='viking_moustache':
    p[:,0]*=.90
    p[:,1]=np.interp(raw[:,1],[raw[:,1].min(),raw[:,1].max()],[1.589,1.600])
    # Front-only fit, strictly above the real lip and below nostrils.
    p[:,2]=np.maximum(p[:,2],.109)
   else:
    # Keep longer tips clear of shoulders, while retaining true dangling hair.
    p[:,1]=np.where(p[:,1]<1.52,1.52+(p[:,1]-1.52)*.64,p[:,1])
   p=fit_surface(p,s,d,name)
   if name=='viking_moustache':p[:,1]=np.clip(p[:,1],1.589,1.600)
   output_glb(OUT/(name+'.glb'),p,uv,f);output_texture(OUT/(name+'.webp'),z.read(tx),768)
 for f in sorted(OUT.iterdir()):
  print(f.name,f.stat().st_size,hashlib.sha256(f.read_bytes()).hexdigest())
if __name__=='__main__':
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--base',required=True,type=Path);p.add_argument('--hair',required=True,type=Path);p.add_argument('--beard',required=True,type=Path);main(p.parse_args())
