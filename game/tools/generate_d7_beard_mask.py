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
 if pos[ids,1].max()<1.515 or pos[ids,1].min()>1.68:continue
 a,b,c=pix[ids];lo=np.maximum(0,np.ceil(np.minimum(np.minimum(a,b),c))).astype(int);hi=np.minimum(SIZE-1,np.floor(np.maximum(np.maximum(a,b),c))).astype(int)
 if np.any(hi<lo):continue
 X,Y=np.meshgrid(np.arange(lo[0],hi[0]+1),np.arange(lo[1],hi[1]+1));ab,ac=b-a,c-a;det=ab[0]*ac[1]-ab[1]*ac[0]
 if abs(det)<1e-10:continue
 u=((X-a[0])*ac[1]-(Y-a[1])*ac[0])/det;v=(ab[0]*(Y-a[1])-ab[1]*(X-a[0]))/det;m=(u>=0)&(v>=0)&(u+v<=1)
 q=np.column_stack([pos,head])[ids];value=q[0]*(1-u[...,None]-v[...,None])+q[1]*u[...,None]+q[2]*v[...,None]
 xyz[Y[m],X[m]]+=value[m];counts[Y[m],X[m]]+=1
used=counts>0;xyz[used]/=counts[used,None];x,y,z,h=xyz.transpose(2,0,1);ax=np.abs(x)
# Landmarks measured on the indexed source front projection, meters:
# lips y1.560..1.588 +/-x.030; nostril floor y1.601, nasal tip y1.61;
# lower chin y1.522. The previous visual V1 mislocated the moustache on
# the nose: correct it against the actual source, not a generic face.
guard=sm(.60,.88,h)*sm(1.520,1.535,y)*(1-sm(1.645,1.658,y))*sm(.010,.060,z)
lower_lip=1.558+.009*sm(.0,.030,ax)
upper_lip=1.589-.007*sm(.012,.030,ax)
lip=sm(lower_lip-.003,lower_lip,y)*(1-sm(upper_lip,upper_lip+.003,y))*(1-sm(.028,.033,ax))*sm(.066,.091,z)
nose=sm(1.600,1.604,y)*(1-sm(.018,.028,ax))*sm(.080,.104,z)
upper=1.578+.054*sm(.028,.072,ax)
full=guard*(1-sm(upper-.009,upper+.005,y))*(1-lip)*(1-nose)
goatee=guard*(1-sm(.017,.030,ax))*(1-sm(1.564,1.570,y))*(1-lip)*(1-nose)
# Thin curved moustache below the nostrils, with rounded ends and philtrum.
must_lo=1.589-.004*sm(.014,.030,ax)
must_hi=1.600-.003*sm(.017,.037,ax)
must=sm(.80,.98,h)*sm(.071,.098,z)*sm(must_lo-.002,must_lo+.002,y)*(1-sm(must_hi-.001,must_hi+.001,y))*(1-sm(.028,.037,ax))*(1-lip)*(1-nose)
must*=.72+.28*sm(.003,.008,ax)
full=np.maximum(full,must*.88)
# Original follicle pattern: high-frequency deterministic avalanche hash,
# no lattice or cross-hatching. Region density is separated from shadow.
u=np.arange(SIZE,dtype=np.uint32)[None,:];v=np.arange(SIZE,dtype=np.uint32)[:,None]
noise=u*np.uint32(747796405)+v*np.uint32(2891336453)+np.uint32(134775813)
noise^=noise>>np.uint32(16);noise*=np.uint32(2246822519);noise^=noise>>np.uint32(13);noise*=np.uint32(3266489917);noise^=noise>>np.uint32(16)
stroke=((noise&np.uint32(65535)).astype(np.float32)/65535.)
out=np.stack([full,goatee,must,stroke],axis=2);out[~used]=0
d,nearest=distance_transform_edt(~used,return_indices=True);pad=(~used)&(d<=5);out[pad]=out[nearest[0][pad],nearest[1][pad]]
out[:,:,3]*=np.maximum.reduce(out[:,:,:3],axis=2)>0
Image.fromarray(np.rint(np.clip(out,0,1)*255).astype('uint8'),'RGBA').save(ASSET/'D7_beard_mask.png',optimize=True)
print('painted',np.sum(full>.1),np.sum(goatee>.1),np.sum(must>.1))
