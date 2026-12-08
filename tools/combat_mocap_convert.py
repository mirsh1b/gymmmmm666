"""Convert audited ACCAD BVH clips to small, root-relative joint tracks.
Standard BVH channel order, per-frame forward kinematics; no third-party
dependencies. Source cm units are normalized by measured leg length.
"""
import argparse
import json
import math
import re
import zipfile
import hashlib
from pathlib import Path
from combat_mocap_audit import SOURCE, ARCHIVE, AUTHOR, LICENSE

def add(a,b): return tuple(x+y for x,y in zip(a,b))
def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def mul(a,k): return tuple(x*k for x in a)
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def norm(a): return math.sqrt(dot(a,a))
def unit(a):
    n=norm(a)
    if n<1e-8: raise ValueError("Degenerate axis")
    return mul(a,1/n)
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
I=((1,0,0),(0,1,0),(0,0,1))
def matmul(a,b):
    return tuple(tuple(dot(row,col) for col in zip(*b)) for row in a)
def mv(a,b): return tuple(dot(row,b) for row in a)
def rotation(axis,deg):
    c=math.cos(math.radians(deg)); s=math.sin(math.radians(deg))
    return {"X":((1,0,0),(0,c,-s),(0,s,c)),"Y":((c,0,s),(0,1,0),(-s,0,c)),"Z":((c,-s,0),(s,c,0),(0,0,1))}[axis]

def parse(raw):
    hierarchy,_,motion=raw.decode("utf-8-sig").partition("MOTION")
    tokens=iter(re.findall(r"[{}]|[^\s{}]+",hierarchy))
    nodes=[]
    def expect(word):
        got=next(tokens)
        if got!=word: raise ValueError((word,got))
    def node(name,parent):
        index=len(nodes); record={"name":name,"parent":parent,"channels":[]}
        nodes.append(record)
        expect("{"); expect("OFFSET")
        record["offset"]=tuple(float(next(tokens)) for _ in range(3))
        while True:
            token=next(tokens)
            if token=="}": break
            if token=="CHANNELS": record["channels"]=[next(tokens) for _ in range(int(next(tokens)))]
            elif token=="JOINT": node(next(tokens),index)
            elif token=="End":
                expect("Site"); node(name+"_end",index)
            else: raise ValueError(token)
    expect("HIERARCHY"); expect("ROOT"); node(next(tokens),-1)
    count=int(re.search(r"Frames\s*:\s*(\d+)",motion).group(1))
    match=re.search(r"Frame\s+Time\s*:\s*([0-9.eE+-]+)",motion)
    dt=float(match.group(1))
    n=sum(len(x["channels"]) for x in nodes)
    numbers=[float(x) for x in motion[match.end():].split()]
    if len(numbers)!=count*n or not all(math.isfinite(x) for x in numbers): raise ValueError("Invalid BVH frame payload")
    frames=[]
    for start in range(0,len(numbers),n):
        values=iter(numbers[start:start+n]); pos=[]; rot=[]
        for j in nodes:
            translation=list(j["offset"]); r=I
            for ch in j["channels"]:
                v=next(values)
                if ch.endswith("position"):
                    # BVH root position channels are absolute translations
                    # in this ACCAD export; the constant offset is immaterial.
                    translation["XYZ".index(ch[0])]+=v
                elif ch.endswith("rotation"): r=matmul(r,rotation(ch[0],v))
                else: raise ValueError(ch)
            parent=j["parent"]
            pos.append(tuple(translation) if parent<0 else add(pos[parent],mv(rot[parent],translation)))
            rot.append(r if parent<0 else matmul(rot[parent],r))
        frames.append({j["name"]:pos[i] for i,j in enumerate(nodes)})
    return frames,dt

JOINTS=["Hips","Neck","Head","LeftLeg","RightLeg","LeftFoot","RightFoot","LeftHand","RightHand","LeftForeArm","RightForeArm"]
def convert(raw,label):
    frames,dt=parse(raw)
    first=frames[0]
    # Hip sockets define anatomical right. World Y is vertical.
    right=sub(first["RightUpLeg"],first["LeftUpLeg"])
    right=unit((right[0],0,right[2]))
    up=(0,1,0); back=cross(right,up)
    scale=0.83/(norm(sub(first["LeftUpLeg"],first["LeftLeg"]))+norm(sub(first["LeftLeg"],first["LeftFoot"])))
    if not 0.003<scale<0.03: raise ValueError("Unexpected capture units")
    def local(p):
        return mul((dot(p,right),p[1],dot(p,back)),scale)
    def coords(f):
        origin=f["Hips"]
        # Remove horizontal root travel; preserve actual vertical weight transfer.
        origin=(origin[0],first["Hips"][1],origin[2])
        return [local(sub(f[j],origin)) for j in JOINTS]
    poses=[coords(f) for f in frames]
    initial=poses[0]
    # Peak motion identifies the action rather than long idle lead-ins.
    attack=any(x in label.lower() for x in ("jab","cross","hook","upper cut"))
    arm=7 if label.endswith("left") else 8
    if attack:
        peak=max(range(1,len(poses)-1),key=lambda i: initial[arm][2]-poses[i][arm][2]+0.25*norm(sub(poses[i][arm],initial[arm])))
    else:
        peak=max(range(1,len(poses)-1),key=lambda i:sum(norm(sub(poses[i][j],initial[j])) for j in (0,1,2,7,8)))
    lo=max(0,peak-round(.55/dt)); hi=min(len(poses)-1,peak+round(.70/dt))
    if hi-lo<3: raise ValueError("Empty action")
    base=poses[lo]; end=poses[hi]
    samples=[]
    for k in range(25):
        t=k/24
        at=lo+(peak-lo)*t/.45 if t<=.45 else peak+(hi-peak)*(t-.45)/.55
        i=min(int(at),len(poses)-2); f=at-i
        row=[]
        for j in range(len(JOINTS)):
            val=add(mul(poses[i][j],1-f),mul(poses[i+1][j],f))
            baseline=add(mul(base[j],1-t),mul(end[j],t))
            delta=sub(val,baseline)
            row.extend(round(max(-.8,min(.8,x))*1000) for x in delta)
        samples.append(row)
    samples[0]=[0]*33; samples[-1]=[0]*33
    if max(abs(x) for row in samples for x in row)<10: raise ValueError("No motion "+label)
    return {"source_frames":len(frames),"dt":dt,"trim":[lo,peak,hi],"samples":samples}

def main():
    p=argparse.ArgumentParser()
    p.add_argument("archive",type=Path);p.add_argument("manifest",type=Path);p.add_argument("out",type=Path)
    p.add_argument("--emit",action="store_true");a=p.parse_args()
    manifest=json.loads(a.manifest.read_text())
    if hashlib.sha256(a.archive.read_bytes()).hexdigest()!=manifest["archive_sha256"]: raise ValueError("Archive changed")
    result={"schema":1,"author":AUTHOR,"source":SOURCE,"license":LICENSE,"archive_sha256":manifest["archive_sha256"],"units":"millimetre deltas","joints":JOINTS,"clips":{}}
    with zipfile.ZipFile(a.archive) as z:
        for label,info in manifest["selected"].items():
            raw=z.read(info["file"])
            if hashlib.sha256(raw).hexdigest()!=info["sha256"]: raise ValueError("Clip hash mismatch")
            clip=convert(raw,label)
            clip.update(file=info["file"],sha256=info["sha256"])
            key=label.lower().replace(" ","_")
            result["clips"][key]=clip
            print("Converted",key,clip["trim"],"max_mm",max(abs(x) for row in clip["samples"] for x in row),flush=True)
            if a.emit:
                print("MOCAP_CLIP "+key+" "+json.dumps(clip,separators=(",",":")),flush=True)
    if len(result["clips"])!=36: raise ValueError("Expected 36 unique clips")
    a.out.parent.mkdir(parents=True,exist_ok=True)
    a.out.write_text(json.dumps(result,separators=(",",":")),encoding="utf-8")
    print("MOCAP_META "+json.dumps({k:v for k,v in result.items() if k!="clips"},separators=(",",":")),flush=True)
    print("Converted 36 clips, bytes",a.out.stat().st_size,flush=True)
if __name__=="__main__": main()
