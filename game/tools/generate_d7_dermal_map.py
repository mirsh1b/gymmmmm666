"""Generate a D7 region-based transmittance hint from the shipped licensed mesh.
No external assets. UV rasterizer interpolates source skin weights; this is an
artist-controlled thickness proxy (not a measured medical skin model).
"""
import argparse
import hashlib
import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt
import zstandard

ROOT = Path(__file__).resolve().parents[1]
ASSET = ROOT / "assets/cz_d7"
SOURCE = ASSET / "CZ_D7_runtime_candidate.glb.zst"
SOURCE_SHA = "3e53d71c070b76bcdac2a2d566ac0f40e8f4702e32f56c04f3673ebbfc4975ad"
SIZE = 1024

def smooth(a, b, x):
    q = np.clip((x-a)/(b-a), 0., 1.)
    return q*q*(3.-2.*q)

def generate(target):
    blob = zstandard.ZstdDecompressor().decompress(SOURCE.read_bytes())
    if hashlib.sha256(blob).hexdigest() != SOURCE_SHA:
        raise ValueError("Unexpected D7 source bytes; review the atlas/rig")
    n, tag = struct.unpack_from("<II", blob, 12)
    if tag != 0x4e4f534a:
        raise ValueError("Unexpected GLB JSON")
    doc = json.loads(blob[20:20+n])
    raw = blob[28+n:]
    def accessor(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        dtype = {5126:"<f4",5125:"<u4",5123:"<u2",5121:"u1"}[a["componentType"]]
        width = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
        stride = np.dtype(dtype).itemsize*width
        if v.get("byteStride",stride) != stride:
            raise ValueError("Expected tightly packed licensed D7 arrays")
        return np.frombuffer(raw, dtype=dtype,
          offset=v.get("byteOffset",0)+a.get("byteOffset",0),
          count=a["count"]*width).reshape(-1,width)
    node = next(n for n in doc["nodes"] if n.get("name") == "CZ • anatomical skin")
    primitive = doc["meshes"][node["mesh"]]["primitives"][0]
    attr = primitive["attributes"]
    pos, uv, joints, weights = [accessor(attr[k]) for k in ("POSITION","TEXCOORD_0","JOINTS_0","WEIGHTS_0")]
    faces = accessor(primitive["indices"]).reshape(-1,3)
    names = [doc["nodes"][i]["name"].split(".")[0] for i in doc["skins"][node["skin"]]["joints"]]
    # Thickness proxy: thin edges (digits/ears) transmit more than the broad
    # torso. Skin influences are continuous, including wrist/ankle seams.
    coefficients = {"Pelvis":.14,"Spine":.15,"Chest":.16,"Neck":.30,"Head":.22,
                    "Clavicle":.20,"UpperArm":.19,"Forearm":.29,"Hand":.60,
                    "Thigh":.15,"Shin":.25,"Foot":.36}
    joint_values = np.array([coefficients.get(name,.86) for name in names])
    transmission = np.sum(joint_values[joints]*weights, axis=1)
    x,y,z = pos.T
    # Ears are laterally extended at a distinct y/z band. Use source-space
    # landmarks, not a rectangular UV patch; face/skull remain restrained.
    e = smooth(.074,.092,np.abs(x))*smooth(1.58,1.617,y)*(1-smooth(1.672,1.705,y))
    e *= smooth(-.077,-.054,z)*(1-smooth(-.012,.025,z))
    transmission = np.maximum(transmission,(.22+.70*e)*(e>0.))
    accum = np.zeros((SIZE,SIZE), np.float64)
    count = np.zeros((SIZE,SIZE), np.int32)
    pixel = uv*SIZE-.5
    for ids in faces:
        a,b,c = pixel[ids]
        xlo,ylo = np.maximum(0,np.ceil(np.minimum(np.minimum(a,b),c))).astype(int)
        xhi,yhi = np.minimum(SIZE-1,np.floor(np.maximum(np.maximum(a,b),c))).astype(int)
        if xhi < xlo or yhi < ylo:
            continue
        xg,yg = np.meshgrid(np.arange(xlo,xhi+1),np.arange(ylo,yhi+1))
        ab,ac = b-a,c-a
        det = ab[0]*ac[1]-ab[1]*ac[0]
        if abs(det)<1e-10:
            continue
        u = ((xg-a[0])*ac[1]-(yg-a[1])*ac[0])/det
        v = (ab[0]*(yg-a[1])-ab[1]*(xg-a[0]))/det
        mask = (u>=-1e-6)&(v>=-1e-6)&(u+v<=1.000001)
        value = transmission[ids[0]]*(1-u-v)+transmission[ids[1]]*u+transmission[ids[2]]*v
        accum[yg[mask],xg[mask]] += value[mask]
        count[yg[mask],xg[mask]] += 1
    used = count>0
    values = np.zeros_like(accum)
    values[used] = accum[used]/count[used]
    # Pad the exact rasterized islands for mip/anisotropic filtering. Pixels
    # beyond the padding stay at a neutral low transmission, rather than halo.
    dist, nearest = distance_transform_edt(~used, return_indices=True)
    values[~used] = .15
    padding = (~used)&(dist<=10)
    values[padding] = values[nearest[0][padding],nearest[1][padding]]
    image = np.rint(np.clip(values,0.,1.)*255.).astype(np.uint8)
    Image.fromarray(image,"L").save(target,optimize=True)
    print(f"D7 dermal atlas {SIZE}x{SIZE}, painted={used.sum()}, min={values[used].min():.4f}, max={values[used].max():.4f}, sha256={hashlib.sha256(target.read_bytes()).hexdigest()}")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output",type=Path,default=ASSET/"D7_dermal_thickness.png")
    generate(parser.parse_args().output)
