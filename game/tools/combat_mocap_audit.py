"""Offline source audit for the CC BY 3.0 ACCAD combat motion archive.

No runtime download. This does not claim that a BVH is already retargeted.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import zipfile

SOURCE = "https://accad.osu.edu/research/motion-lab/mocap-system-and-data"
ARCHIVE = "https://accad.osu.edu/sites/accad.osu.edu/files/Male2_bvh.zip"
AUTHOR = "Open Motion Project by ACCAD / The Ohio State University"
LICENSE = "https://creativecommons.org/licenses/by/3.0/"
# First pass stays within boxing/hand-to-hand movements, not weapon clips.
CANDIDATES = (
    "Jab left", "Jab right", "Cross left", "Cross right",
    "Hook left", "Hook right", "Upper cut left", "Upper cut right",
    "Body hook left", "Body hook right", "Body cross left", "Body cross right",
    "Body jab left", "Body jab right",
    "Block left high", "Block right high", "Block left low", "Block right low",
    "Block left middle", "Block right middle", "Block middle high", "Block middle low",
    "Dodge left", "Dodge right", "Duck left", "Duck right",
    "Advance", "Retreat", "Quick advance", "Quick retreat",
    "Side step left", "Side step right", "Switch stance", "Bounce",
    "Stand to ready", "Ready to relax",
)

def normalize(name):
    return re.sub(r"[^a-z0-9]","",name.lower())

def header(raw):
    text=raw.decode("utf-8-sig",errors="strict")
    hierarchy, separator, motion=text.partition("MOTION")
    if not separator:
        raise ValueError("No BVH motion section")
    frames=re.search(r"Frames\s*:\s*(\d+)",motion)
    step=re.search(r"Frame\s+Time\s*:\s*([0-9.eE+-]+)",motion)
    joints=re.findall(r"^\s*(?:ROOT|JOINT)\s+(\S+)",hierarchy,re.M)
    if not frames or not step or len(joints)<15:
        raise ValueError("Incomplete BVH metadata")
    return {"frames":int(frames.group(1)), "frame_time":float(step.group(1)), "joints":joints}

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("archive",type=Path)
    parser.add_argument("output",type=Path)
    args=parser.parse_args()
    digest=hashlib.sha256(args.archive.read_bytes()).hexdigest()
    results={}
    with zipfile.ZipFile(args.archive) as z:
        names=[n for n in z.namelist() if n.lower().endswith(".bvh")]
        print("Source BVH files:",len(names),flush=True)
        for n in names:
            print("BVH:",n,flush=True)
        for label in sorted(CANDIDATES,key=len,reverse=True):
            token=normalize(label)
            matches=[n for n in names if normalize(PurePosixPath(n).stem).endswith(token)]
            if not matches:
                continue
            # Prevent body jab from silently being selected as normal jab.
            matches=[n for n in matches if n not in (v["file"] for v in results.values())]
            if not matches:
                continue
            name=min(matches,key=lambda n:len(PurePosixPath(n).stem))
            info=z.getinfo(name)
            if info.file_size>20_000_000:
                raise ValueError("Unexpected BVH size")
            raw=z.read(name)
            results[label]={"file":name,"sha256":hashlib.sha256(raw).hexdigest(),**header(raw)}
            print("SELECTED:",label,name,results[label]["frames"],results[label]["frame_time"],flush=True)
        if names:
            sample=z.read(names[0]).decode("utf-8-sig",errors="replace").partition("MOTION")[0]
            print("SAMPLE HIERARCHY:",sample[:12000],flush=True)
    manifest={"source":SOURCE,"archive":ARCHIVE,"archive_sha256":digest,"author":AUTHOR,
              "license":LICENSE,"selected":results,"missing":[x for x in CANDIDATES if x not in results]}
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding="utf-8")
    print("Selected",len(results),"of",len(CANDIDATES),"candidate clips; not yet retargeted",flush=True)
    if len(results)<20:
        raise SystemExit("Fewer than 20 distinct candidate files found; inspect archive naming")

if __name__=="__main__":
    main()
