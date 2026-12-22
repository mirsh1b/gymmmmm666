"""Summarize measured world-space bones in the rendered capture, not anchor flags alone."""
from __future__ import annotations
import csv,json,math,sys
from pathlib import Path

def summarize(table: Path):
    groups={}
    for raw in csv.DictReader(table.open()):
        rows=groups.setdefault(raw.pop('shot'),[])
        rows.append({k:float(v) for k,v in raw.items()})
    out={}
    for shot, rows in groups.items():
        item={'ticks':len(rows),'distance_m':0.,'peak_height_m':max(r['root_y'] for r in rows),
              'final_speed_ms':rows[-1]['speed'],'feet':{}}
        for a,b in zip(rows,rows[1:]):item['distance_m']+=math.hypot(b['root_x']-a['root_x'],b['root_z']-a['root_z'])
        for side in ['r','l']:
            pairs=[]
            for a,b in zip(rows,rows[1:]):
                d=math.hypot(b[f'{side}_ankle_x']-a[f'{side}_ankle_x'],b[f'{side}_ankle_z']-a[f'{side}_ankle_z'])
                pairs.append((d,int(b['frame']),bool(a[f'{side}_planted'] and b[f'{side}_planted'])))
            stance=[a for a in pairs if a[2]]
            item['feet'][side]={'held_ticks':len(stance),'max_loaded_ankle_m':max((a[0] for a in stance),default=0),
                              'max_tick_ankle_m':max(a[0] for a in pairs),'worst_tick':max(pairs)[1]}
        out[shot]=item
    return out

if __name__=='__main__':
    report=summarize(Path(sys.argv[1]));print(json.dumps(report,indent=2));turn=report['02_direction']['feet']
    if report['01_paces']['final_speed_ms']>0.08:raise SystemExit('Pace sequence must show complete braking, not cut during a stop')
    for s,foot in turn.items():
        if foot['held_ticks']<30:raise SystemExit(f'Insufficient actual stance coverage for foot {s}')
        if foot['max_loaded_ankle_m']>0.04 or foot['max_tick_ankle_m']>0.115:raise SystemExit(f'Foot {s} has discontinuous stance or swing; inspect the film')
