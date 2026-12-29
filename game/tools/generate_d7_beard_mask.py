"""Generate source-fitted facial-hair coverage from licensed D7 UV geometry.
No external assets; all facial-hair masks and follicle pattern are authored here.
"""
import hashlib,json,struct
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt
import zstandard
ROOT=Path(__file__).resolve().parents[1]
ASSET=ROOT/'assets/cz_d7'
SIZE=1024
def sm(a,b,x):
 q=np.clip((x-a)/(b-a),0,1);return q*q*(3-2*q)
blob=zstandard.ZstdDecompressor().decompress((ASSET/'CZ_D7_runtime_candidate.glb.zst').read_bytes())
assert hashlib.sha256(blob).hexdigest()=='3e53d71c070b76bcdac2a2d566ac0f40e8f4702e32f56c04f3673ebbfc4975ad'
ln=struct.unpack_from('<I',blob,12)[0];doc=json.loads(blob[20:20+ln]);raw=blob[28+ln:]
def arr(k):
 a=doc['accessors'][k];v=doc['bufferViews'][a['bufferView']]
 dtype={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1'}[a['componentType']];n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
 assert v.get('byteStride',np.dtype(dtype).itemsize*n)==np.dtype(dtype).itemsize*n
 return np.frombuffer(raw,dtype=dtype,count=a['count']*n,offset=v.get('byteOffset',0)+a.get('byteOffset',0)).reshape(-1,n)
node=next(x for x in doc['nodes'] if x.get('name')=='CZ • anatomical skin')
p=doc['meshes'][node['mesh']]['primitives'][0];a=p['attributes']
pos,uv,j,w=[arr(a[k]) for k in ('POSITION','TEXCOORD_0','JOINTS_0','WEIGHTS_0')]
names=[doc['nodes'][i]['name'] for i in doc['skins'][node['skin']]['joints']]
head=np.sum(np.array([1. if n=='Head' else 0. for n in names])[j]*w,axis=1)
faces=arr(p['indices']).reshape(-1,3)
xyz=np.zeros((SIZE,SIZE,4),np.float32);counts=np.zeros((SIZE,SIZE),np.int16)
pix=uv*SIZE-.5
for ids in faces:
 if pos[ids,1].max()<1.53 or pos[ids,1].min()>1.68:continue
 a,b,c=pix[ids];lo=np.maximum(0,np.ceil(np.minimum(np.minimum(a,b),c))).astype(int);hi=np.minimum(SIZE-1,np.floor(np.maximum(np.maximum(a,b),c))).astype(int)
 if np.any(hi<lo):continue
 X,Y=np.meshgrid(np.arange(lo[0],hi[0]+1),np.arange(lo[1],hi[1]+1));ab,ac=b-a,c-a;det=ab[0]*ac[1]-ab[1]*ac[0]
 if abs(det)<1e-10:continue
 u=((X-a[0])*ac[1]-(Y-a[1])*ac[0])/det;v=(ab[0]*(Y-a[1])-ab[1]*(X-a[0]))/det;m=(u>=0)&(v>=0)&(u+v<=1)
 q=np.column_stack([pos,head])[ids];value=q[0]*(1-u[...,None]-v[...,None])+q[1]*u[...,None]+q[2]*v[...,None]
 xyz[Y[m],X[m]]+=value[m];counts[Y[m],X[m]]+=1
used=counts>0;xyz[used]/=counts[used,None];x,y,z,h=xyz.transpose(2,0,1);ax=np.abs(x)
# Jaw and cheek line rises towards the sideburn; lip and nose stay clear.
guard=sm(.62,.95,h)*sm(1.548,1.565,y)*(1-sm(1.650,1.667,y))*sm(.010,.060,z)
lip=sm(1.593,1.599,y)*(1-sm(1.609,1.614,y))*(1-sm(.026,.036,ax))*sm(.075,.098,z)
nose=sm(1.627,1.635,y)*(1-sm(.019,.032,ax))*sm(.086,.098,z)
upper=1.606+.039*sm(.018,.075,ax)
full=guard*(1-sm(upper-.005,upper+.003,y))*(1-lip)*(1-nose)
goatee=guard*(1-sm(.022,.036,ax))*(1-sm(1.597,1.604,y))*(1-lip)
must=sm(.88,.99,h)*sm(.065,.098,z)*sm(1.609,1.615,y)*(1-sm(1.626,1.632,y))*(1-sm(.027,.043,ax))*(1-lip)*(1-nose)
full=np.maximum(full,must*.96)
# Follicles in physical head coordinates: reproducible hash grid, not tiled black dots.
cells=np.floor(np.stack((x,y,z))*1850).astype(np.int32)
noise=((cells[0]*73856093)^ (cells[1]*19349663) ^ (cells[2]*83492791)) & 65535
stroke=.42+.58*(noise/65535.)
out=np.stack([full,goatee,must,stroke],axis=2);out[~used]=0
d,nearest=distance_transform_edt(~used,return_indices=True);pad=(~used)&(d<=5);out[pad]=out[nearest[0][pad],nearest[1][pad]]
out[:,:,3]*=np.maximum.reduce(out[:,:,:3],axis=2)>0
Image.fromarray(np.rint(np.clip(out,0,1)*255).astype('uint8'),'RGBA').save(ASSET/'D7_beard_mask.png',optimize=True)
print('painted',np.sum(full>.1),np.sum(goatee>.1),np.sum(must>.1))
