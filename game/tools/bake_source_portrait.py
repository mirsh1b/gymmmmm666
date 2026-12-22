"""Reproject the game's original, CC0 MakeHuman UV faces, offline.

Usage: python bake_source_portrait.py base.obj young_lightskinned_male_diffuse.png
The runtime keeps every rest/morph/weight attribute intact. No body/private
atlas region is distributed; only head triangles are read into this bake.
"""
from pathlib import Path
from itertools import combinations
import argparse, hashlib, json
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter

def project(points, uv, image, triangles, view, width, height):
    zbuffer=np.full((height,width),np.inf)
    target=np.zeros((height,width,3))
    for ids,tuv in triangles:
        p=points[ids]
        x=(p[:,0]/.184+.5)*(width-1) if view==0 else ((p[:,2]+.190)/.275)*(width-1)
        y=((1.768-p[:,1])/.230)*(height-1)
        z=p[:,2] if view==0 else view*p[:,0]
        lo=max(0,int(np.floor(x.min()))); hi=min(width-1,int(np.ceil(x.max())))
        top=max(0,int(np.floor(y.min()))); bottom=min(height-1,int(np.ceil(y.max())))
        if hi<lo or bottom<top:continue
        X,Y=np.meshgrid(np.arange(lo,hi+1),np.arange(top,bottom+1))
        den=(y[1]-y[2])*(x[0]-x[2])+(x[2]-x[1])*(y[0]-y[2])
        if abs(den)<1e-8:continue
        a=((y[1]-y[2])*(X-x[2])+(x[2]-x[1])*(Y-y[2]))/den
        b=((y[2]-y[0])*(X-x[2])+(x[0]-x[2])*(Y-y[2]))/den
        c=1.-a-b; d=a*z[0]+b*z[1]+c*z[2]
        zb=zbuffer[top:bottom+1,lo:hi+1];mask=(a>=-1e-7)&(b>=-1e-7)&(c>=-1e-7)&(d<zb)
        if not np.any(mask): continue
        uvw=a[mask,None]*uv[tuv[0]]+b[mask,None]*uv[tuv[1]]+c[mask,None]*uv[tuv[2]]
        sy=np.clip((1.-uvw[:,1])*(image.shape[0]-1),0,image.shape[0]-1)
        sx=np.clip(uvw[:,0]*(image.shape[1]-1),0,image.shape[1]-1)
        x0=sx.astype(int);y0=sy.astype(int)
        x1=np.minimum(x0+1,image.shape[1]-1);y1=np.minimum(y0+1,image.shape[0]-1)
        fx=(sx-x0)[:,None];fy=(sy-y0)[:,None]
        sampled=(image[y0,x0]*(1.-fx)+image[y0,x1]*fx)*(1.-fy)+(image[y1,x0]*(1.-fx)+image[y1,x1]*fx)*fy
        target[top:bottom+1,lo:hi+1][mask]=sampled;zb[mask]=d[mask]
    valid=np.isfinite(zbuffer)
    if np.count_nonzero(valid)<.25*width*height:raise ValueError("Invalid vertex/UV correspondence")
    ii=distance_transform_edt(~valid,return_distances=False,return_indices=True)
    return target[ii[0],ii[1]]

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('obj',type=Path);parser.add_argument('albedo',type=Path)
    parser.add_argument('--proof',type=Path);args=parser.parse_args()
    o=args.obj.read_bytes()
    if hashlib.sha1(f'blob {len(o)}\0'.encode()+o).hexdigest()!='d26635e9326e3cca30778fd7b9c00062b03cce09': raise ValueError('Wrong source mesh')
    data=Path(__file__).resolve().parents[1]/'assets/body'
    rows=sum([json.loads(p.read_bytes()) for p in sorted(data.glob('vertices_*.json'))],[])
    points=np.array(rows)[:,:3]/100000.0
    tr=np.asarray(json.loads((data/'faces_0.json').read_bytes())).reshape(-1,3)
    tr=tr[(points[tr,1].max(axis=1)>1.533)&(points[tr,1].min(axis=1)<1.777)]
    uv=[];faces={};g=''
    for line in o.decode().splitlines():
        if line.startswith('g '):g=line[2:].strip()
        elif line.startswith('vt '):uv.append([float(v) for v in line.split()[1:3]])
        elif line.startswith('f ') and g=='body':
            slots=[tuple(int(i)-1 for i in v.split('/')[:2]) for v in line.split()[1:]]
            for tri in combinations(slots,3):
                faces[tuple(sorted(v for v,t in tri))]=dict(tri)
    triangles=[]
    for ids in tr:
        slot=faces.get(tuple(sorted(ids)))
        if slot is None:raise ValueError('Source OBJ and game topology disagree')
        triangles.append((ids,[slot[v] for v in ids]))
    if hashlib.sha256(args.albedo.read_bytes()).hexdigest()!='862a26e335e958b70534cb5f0d7c47ef30ab148a56c42b3e9da969cf76f12963':raise ValueError('Wrong source pigment')
    src=np.array(Image.open(args.albedo).convert('RGB')).astype('float32')/255.
    if src.shape!=(2048,2048,3):raise ValueError('Wrong diffuse atlas')
    sheets=[project(points,np.asarray(uv),src,triangles,side,w,560) for side,w in [(0,448),(1,352),(-1,352)]]
    raw=np.concatenate(sheets,axis=1)
    if args.proof:Image.fromarray(np.uint8(np.clip(raw,0,1)*255)).save(args.proof)
    # Hue of this reference performer is not assigned to a player or NPC.
    # Normalize relative optical density against bare forehead/upper cheek.
    front=sheets[0];reference=np.median(front[125:175,175:250],axis=(0,1))
    lin=lambda v: np.where(v<.04045,v/12.92,((v+.055)/1.055)**2.4)
    output=[]
    for part in sheets:
        density=np.log(np.maximum(lin(part),.012)/np.maximum(lin(reference),.012))
        # De-emphasize broad illumination in the captured albedo without
        # deleting lips, cartilage, real freckles or asymmetrical skin detail.
        low=gaussian_filter(density,(21,21,0),mode='nearest')
        density=np.clip(.54*low+.94*(density-low),-.83,.53)
        output.append(np.exp(density)*.50)
    out=np.concatenate(output,axis=1)
    Image.fromarray(np.uint8(np.rint(np.clip(out,0,1)*255))).save(data/'portrait/source_face_pigment.png',optimize=True)
    print('Verified and reprojected',len(triangles),'actual source head triangles, neutral RGB reference',reference)
if __name__=='__main__':main()
