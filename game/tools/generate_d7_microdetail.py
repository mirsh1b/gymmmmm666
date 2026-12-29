"""Pack two genuine CC0 skin microdetail assets, and derive a D7 UV region
selector from the original mesh. The source archives are supplied locally;
this script never retrieves outside files and never changes D7 geometry.
All maps are linear data. Channel R/G = tangent XY, B = centered roughness,
A = centered luminance (not opacity). Source texture mean/tone is removed
rather than replacing the original D7 skin identity and canonical physiology.
"""
import argparse
import hashlib
import io
import json
import struct
import zipfile
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt
import zstandard

ROOT=Path(__file__).resolve().parents[1]
ASSET=ROOT/"assets/cz_d7"
LIVE_SHA="933fc90b5e3e17581e66654ef77b94d1cb9f30a829f946f122f340b438e88b06"
TC_SHA="54abeaf6ccc3b63bf7dacab8ba86c020e27146ebfe2b3602aae1fe34d3280a72"
D7_SHA="3e53d71c070b76bcdac2a2d566ac0f40e8f4702e32f56c04f3673ebbfc4975ad"
MASK_SIZE=512

def checked_zip(path, expected):
    if hashlib.sha256(path.read_bytes()).hexdigest()!=expected:
        raise ValueError(f"Unexpected source archive {path.name}")
    return zipfile.ZipFile(path)

def read_image(archive,name,mode,size):
    # Pillow reads the approved 16-bit TextureCan normal into linear 8-bit
    # channels. Lossless output avoids JPEG artefacts in the derivative.
    im=Image.open(io.BytesIO(archive.read(name))).convert(mode)
    im=im.resize((size,size),Image.Resampling.LANCZOS)
    return np.asarray(im,dtype=np.float64)/255.

def srgb_linear(a):
    return np.where(a<=.04045,a/12.92,((a+.055)/1.055)**2.4)

def pack_detail(archive,names,size,target):
    n=read_image(archive,names[0],"RGB",size)*2.-1.
    n/=np.maximum(np.linalg.norm(n,axis=2,keepdims=True),1.e-7)
    rough=read_image(archive,names[1],"L",size)
    col=read_image(archive,names[2],"RGB",size)
    lum=srgb_linear(col)@np.array([.2126,.7152,.0722])
    r=np.clip(.5+2.*(rough-np.mean(rough)),.15,.85)
    a=np.clip(.5+1.6*(lum/np.mean(lum)-1.),.15,.85)
    packed=np.concatenate((n[:,:,:2]*.5+.5,r[:,:,None],a[:,:,None]),axis=2)
    Image.fromarray(np.rint(packed*255.).astype("uint8"),"RGBA").save(target,lossless=True,quality=100,method=6)
    print(f"{target.name} {size}² lossless data; rough source mean {rough.mean():.5f}; packed std {packed.std(axis=(0,1))}; sha256 {hashlib.sha256(target.read_bytes()).hexdigest()}")

def smooth(a,b,x):
    q=np.clip((x-a)/(b-a),0.,1.)
    return q*q*(3.-2.*q)

def generate_regions(source,target):
    blob=zstandard.ZstdDecompressor().decompress(source.read_bytes())
    if hashlib.sha256(blob).hexdigest()!=D7_SHA:raise ValueError("Unexpected licensed D7 source")
    n,tag=struct.unpack_from("<II",blob,12)
    if tag!=0x4e4f534a:raise ValueError("Unexpected GLB")
    doc=json.loads(blob[20:20+n]);raw=blob[28+n:]
    def accessor(i):
        a=doc["accessors"][i]; v=doc["bufferViews"][a["bufferView"]]
        dtype={5126:"<f4",5125:"<u4",5123:"<u2",5121:"u1"}[a["componentType"]]
        width={"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
        stride=np.dtype(dtype).itemsize*width
        if v.get("byteStride",stride)!=stride:raise ValueError("Unexpected accessor stride")
        return np.frombuffer(raw,dtype=dtype,offset=v.get("byteOffset",0)+a.get("byteOffset",0),count=a["count"]*width).reshape(-1,width)
    node=next(x for x in doc["nodes"] if x.get("name")=="CZ • anatomical skin")
    primitive=doc["meshes"][node["mesh"]]["primitives"][0];attr=primitive["attributes"]
    pos,uv,joints,w=[accessor(attr[k]) for k in ("POSITION","TEXCOORD_0","JOINTS_0","WEIGHTS_0")]
    faces=accessor(primitive["indices"]).reshape(-1,3)
    names=[doc["nodes"][i]["name"].split(".")[0] for i in doc["skins"][node["skin"]]["joints"]]
    face_coeff=np.array([1. if name=="Head" else .18 if name=="Neck" else 0. for name in names])
    guard_coeff=np.array([.34 if "_" in name else .75 if name in ["Hand","Foot"] else 1. for name in names])
    face=np.sum(face_coeff[joints]*w,axis=1)
    guard=np.sum(guard_coeff[joints]*w,axis=1)
    x,y,z=pos.T
    # Preserve the delicate painted lip and upper lid borders; this soft
    # artist region mask uses actual source landmarks, not a pasted UV box.
    front=smooth(.055,.105,z)
    mouth=front*(1-smooth(.021,.050,np.abs(x)))*smooth(1.575,1.596,y)*(1-smooth(1.618,1.646,y))
    eye=front*smooth(.018,.031,np.abs(x))*(1-smooth(.052,.073,np.abs(x)))*smooth(1.64,1.661,y)*(1-smooth(1.688,1.713,y))
    guard*=1-.62*mouth-.43*eye
    vertex=np.stack((np.clip(face,0,1),np.clip(guard,0,1)),axis=1)
    size=MASK_SIZE
    accum=np.zeros((size,size,2),np.float64);count=np.zeros((size,size),np.int32)
    pixel=uv*size-.5
    for ids in faces:
        a,b,c=pixel[ids]
        xlo,ylo=np.maximum(0,np.ceil(np.minimum(np.minimum(a,b),c))).astype(int)
        xhi,yhi=np.minimum(size-1,np.floor(np.maximum(np.maximum(a,b),c))).astype(int)
        if xhi<xlo or yhi<ylo:continue
        xg,yg=np.meshgrid(np.arange(xlo,xhi+1),np.arange(ylo,yhi+1))
        ab,ac=b-a,c-a;det=ab[0]*ac[1]-ab[1]*ac[0]
        if abs(det)<1e-10:continue
        u=((xg-a[0])*ac[1]-(yg-a[1])*ac[0])/det;v=(ab[0]*(yg-a[1])-ab[1]*(xg-a[0]))/det
        m=(u>=-1e-6)&(v>=-1e-6)&(u+v<=1.000001)
        value=vertex[ids[0]]*(1-u[...,None]-v[...,None])+vertex[ids[1]]*u[...,None]+vertex[ids[2]]*v[...,None]
        accum[yg[m],xg[m],:]+=value[m,:]
        count[yg[m],xg[m]]+=1
    used=count>0;values=np.zeros((size,size,2),np.float64)
    values[used,:]=accum[used,:]/count[used,None]
    dist,nearest=distance_transform_edt(~used,return_indices=True)
    values[~used,:]=[0.,1.]
    padding=(~used)&(dist<=6)
    values[padding,:]=values[nearest[0][padding],nearest[1][padding],:]
    rgba=np.concatenate((values,np.zeros((size,size,1)),np.ones((size,size,1))),axis=2)
    Image.fromarray(np.rint(rgba*255.).astype("uint8"),"RGBA").save(target,optimize=True)
    print(f"{target.name} {size}² D7 UV selector painted={used.sum()} sha256 {hashlib.sha256(target.read_bytes()).hexdigest()}")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--live",required=True,type=Path);p.add_argument("--texturecan",required=True,type=Path)
    p.add_argument("--source",type=Path,default=ASSET/"CZ_D7_runtime_candidate.glb.zst")
    p.add_argument("--output",type=Path,default=ASSET)
    args=p.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    with checked_zip(args.live,LIVE_SHA) as z:
        prefix="warm-olive-sunlit-human-skin_"
        pack_detail(z,[prefix+"NormalGL.png",prefix+"Roughness.png",prefix+"BaseColor.png"],512,args.output/"D7_body_microdetail.webp")
    with checked_zip(args.texturecan,TC_SHA) as z:
        pack_detail(z,["skin_0001_normal_opengl_2k.png","skin_0001_roughness_2k.jpg","skin_0001_color_2k.jpg"],512,args.output/"D7_face_microdetail.webp")
    generate_regions(args.source,args.output/"D7_microdetail_regions.png")
