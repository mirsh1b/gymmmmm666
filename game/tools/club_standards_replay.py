"""Reproduce the two offline, muted game-entry A/Bs on clean Git trees.

Supply a Godot 4.7.2 console executable and a NEW output folder outside the repo.
Both game trees and every test slot live in a temporary directory.
"""
from __future__ import annotations
import argparse, json, os, re, shutil, subprocess, sys, tempfile, zipfile
from pathlib import Path

BASE="723dce2b054dd0ed26a598a8bec43e45741e43c3"

def git(repo,*args):
    return subprocess.check_output(["git","-C",str(repo),*args],text=True).strip()

def run(command,env,log,timeout=240):
    with log.open("w",encoding="utf-8") as output:
        p=subprocess.run([str(s) for s in command],env=env,stdout=output,stderr=subprocess.STDOUT,timeout=timeout)
    if p.returncode:raise SystemExit(f"FAILED ({p.returncode}): {log}")
    lines=log.read_text(encoding="utf-8",errors="replace").splitlines()
    if any(v.startswith(("ERROR:","SCRIPT ERROR:","FAIL ")) for v in lines):
        raise SystemExit(f"Engine/test error in {log}")

def unpack(repo,commit,dest):
    archive=dest/"tracked.zip"
    subprocess.run(["git","-C",str(repo),"archive","-o",str(archive),commit,"game"],check=True)
    with zipfile.ZipFile(archive) as z:
        for entry in z.infolist():
            if not (dest/entry.filename).resolve().is_relative_to(dest):raise ValueError("Unexpected archive member")
        z.extractall(dest)
    return dest/"game"

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--godot",required=True,help="path to Godot 4.7.2 console executable")
    p.add_argument("--repo",type=Path,default=Path(__file__).resolve().parents[2])
    p.add_argument("--candidate",default="HEAD",help="HEAD or exact candidate commit")
    p.add_argument("--out",required=True,type=Path,help="new output directory outside the repo")
    opt=p.parse_args()
    repo=opt.repo.resolve(strict=True);out=opt.out.resolve()
    if out.is_relative_to(repo) or out.exists():raise SystemExit("Use a NEW output folder outside the source checkout")
    if opt.candidate!="HEAD" and not re.fullmatch(r"[a-fA-F0-9]{40}",opt.candidate):raise SystemExit("Expected HEAD or full commit SHA")
    exe=Path(shutil.which(opt.godot) or opt.godot).resolve(strict=True)
    version=subprocess.check_output([str(exe),"--version"],text=True).strip()
    if not version.startswith("4.7.2."):raise SystemExit("This exact comparison requires Godot 4.7.2 (console executable)")
    commits={"before":BASE,"after":git(repo,"rev-parse","--verify",opt.candidate+"^{commit}")}
    trees={side:git(repo,"rev-parse","--verify",rev+"^{tree}") for side,rev in commits.items()}
    if trees["before"]==trees["after"]:raise SystemExit("Candidate tree equals baseline")
    out.mkdir(parents=True,exist_ok=False)
    (out/"revision.json").write_text(json.dumps({"godot":version,"commits":commits,"trees":trees},indent=2)+"\n")
    with tempfile.TemporaryDirectory(prefix="dvor-club-ab-") as tmp:
        tmp=Path(tmp).resolve();project={};env={};base={}
        for side in commits:
            folder=tmp/side;folder.mkdir()
            project[side]=unpack(repo,commits[side],folder)
            state=folder/"private-qa";state.mkdir()
            env[side]=dict(os.environ)
            for var,child in (("XDG_DATA_HOME","data"),("XDG_CACHE_HOME","cache"),("XDG_CONFIG_HOME","config"),("APPDATA","roaming"),("LOCALAPPDATA","local"),("HOME","home"),("USERPROFILE","home")):
                dest=state/child;dest.mkdir(exist_ok=True);env[side][var]=str(dest)
            base[side]=[exe,"--headless","--audio-driver","Dummy","--path",project[side]]
            run(base[side]+["--editor","--import"],env[side],out/f"import-{side}.log")
        tools=project["after"]/"tools"
        for label,name in (("fresh","club_standards_scene_test.gd"),("trained","club_standards_trained_test.gd")):
            for side in commits:
                run(base[side]+["--fixed-fps","60","--script",tools/name,"--","--"+side],env[side],out/f"locked-{label}-{side}.log")
        run(base["after"]+["--script",tools/"club_standards_test.gd"],env["after"],out/"matrix.log")
        for label,prefix in (("fresh","club_standards_"),("trained","club_elite_")):
            included=[]
            for side in commits:
                found=[f for f in (tmp/side/"private-qa").rglob("slot_1.json") if f.parent.name.startswith(prefix)]
                if len(found)!=1:raise SystemExit(f"Ambiguous or missing isolated fixture: {side}/{label}")
                included.append(found[0])
            src,after_slot=included
            copy=after_slot.parent.parent/f"club_qa_source_{label}.json"
            shutil.copyfile(src,copy)
            run(base["after"]+["--fixed-fps","60","--script",tools/"club_standards_legacy_witness.gd","--","--club-legacy-qa","--"+label],env["after"],out/f"legacy-{label}.log")
        subprocess.run([sys.executable,str(tools/"club_standards_compare.py"),str(out),"--out",str(out/"before-after.json")],check=True)
    print("Muted comparison finished:",out)
if __name__=="__main__":main()
