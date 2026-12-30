"""Verify matching 60 Hz live Godot transcripts, not self-reported aggregate totals."""
from __future__ import annotations
import argparse
import hashlib
import json
from pathlib import Path

MATRIX = {
    "fresh": ({"fresh": 0, "partial": 0, "hang": 0, "debut": 1, "reload": 1, "base_hold": 1, "base_push": 1, "base_squat": 2},
              ("balance","body","claimed","endurance","grip","growth","kcals","mastery","nutrition","records","strength"),
              "CLUB_LIVE_INPUTSET ", "CLUB_SCENE "),
    "trained": ({"trained_none":0,"paired_dumbbells":0,"barbell_squat":1,"barbell_bench":3,"ring_support":4,"reopened_elite":4},
                ("body","cash","endurance","grip","growth","mastery","nutrition","ordinary_claims","records","strength"),
                "CLUB_ELITE_INPUTSET ", "CLUB_ELITE "),
}

def load_log(path, marker, end):
    lines = path.read_text(encoding="utf-8").splitlines()
    endline = [v for v in lines if v.startswith(end)]
    records = [v[len(marker):] for v in lines if v.startswith(marker)]
    if len(endline) != 1 or "failures=0" not in endline[0] or len(records) != 1:
        raise ValueError(f"{path.name}: incomplete/failed run")
    if any(v.startswith(("ERROR:","SCRIPT ERROR:","FAIL ")) for v in lines):
        raise ValueError(f"{path.name}: engine or test error")
    obs = json.loads(records[0])
    if isinstance(obs, list):
        ordered = {v["stage"]:v for v in obs}
        if len(ordered) != len(obs): raise ValueError("duplicate observation")
        obs=ordered
    return obs, endline[0]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", type=Path, help="directory with locked-{fresh,trained}-{before,after}.log")
    parser.add_argument("--out",type=Path)
    opt = parser.parse_args()
    checks=0
    report={}
    for run,(expected,fields,mark,end) in MATRIX.items():
        paths=[opt.logs/f"locked-{run}-{v}.log" for v in ("before","after")]
        (a,ra),(b,rb)=[load_log(p, mark, end) for p in paths]
        if set(a)!=set(expected) or set(b)!=set(expected):raise ValueError(f"{run}: stage set differs")
        stages=[]
        for key,rank in expected.items():
            l,r=a[key],b[key]
            if l["rank"]!=-1 or r["rank"]!=rank:raise ValueError(f"{run} {key}: incorrect title")
            for f in fields:
                if l[f]!=r[f]:raise ValueError(f"{run}.{key}.{f}: BEFORE {l[f]} != AFTER {r[f]}")
                checks+=1
            stages.append({"stage":key,"baseline_rank":None,"candidate_rank":rank,
                           "records":r["records"],"body_kg":r["body"],
                           "kcal":r["nutrition"]["kcal"],"cash":r.get("cash",r.get("balance")),
                           "candidate_caption":r.get("summary",r.get("popup",""))})
        report[run]={"source_sha256":[hashlib.sha256(p.read_bytes()).hexdigest() for p in paths],
                     "status":[ra,rb],"identical_fields":list(fields),"stages":stages}
    payload={"status":"PASS","exact_field_comparisons":checks,"stages":14,"runs":report}
    if opt.out:opt.out.write_text(json.dumps(payload,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    print(f"PASS: {checks} exact field comparisons in 14 real career snapshots")
if __name__=="__main__":main()
