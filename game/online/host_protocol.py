"""Protocol constants, validators and wire codecs shared by the world and its socket."""
from __future__ import annotations
import base64
import gzip
import zlib
import json
import math
import re
from host_resident_sports import marks as resident_marks, optional as resident_checkpoint

PROTOCOL = 1
WORLD_SYNC = 14
SAVE_SLOT_COUNT = 4
WEATHER_TIME_HOURS = (12.0, 6.25, 12.0, 17.80, 23.0)
WEATHER_SECONDS_PER_HOUR = 60.0
NPC_LEASE_SECONDS = 12.0
NPC_CONGESTION_GRACE = 40.0
NPC_ALIVE_WINDOW = 7.0
PLAYER_LEASE_SECONDS = 20.0
MAX_WIRE_BYTES = 2_097_152
SNAPSHOT_BACKLOG_BYTES = 262_144
SNAPSHOT_SEND_TIMEOUT = 1.5
CONTROL_SEND_TIMEOUT = 15.0
NPC_COUNT = 30
STATION_CENTERS = ((0,0),(2.75,0),(-3.7,-16.2),(-5.5,0),(-9.7,0),(-3.7,-7.9),(7.5,0),(11,0),(-3.7,-12.4),(9.4,-7.5),(9.4,-11),(9.4,-14.5),(-9,6.6),(-5,8),(7.6,6.6),(11,7.5),(2.9,-15),(2.9,-9.6),(-15.8,3.5))
STATION_TYPES = (0,5,6,0,5,6,0,5,6,22,22,22,0,5,0,5,23,24,28)
EXERCISE_COUNT = 34
ROLES = ("host", "guest")
# Two authenticated game clients can field teams of up to five fighters each.
MAX_SAVE_BYTES = 524_288
SHA = re.compile(r"[a-f0-9]{40}")
ASSET = re.compile(r"[A-Za-z0-9_.-]+")
VERSION_FILE = "version.txt"


def valid_save_state(value: object) -> bool:
    return isinstance(value,dict) and type(value.get("revision")) is int and 0 <= value["revision"] <= 2**53-1 and type(value.get("deleted")) is bool


def number(value: object, low: float, high: float) -> bool:
    return type(value) in (int, float) and low <= value <= high and math.isfinite(value)


def compact_json(value: object) -> str:
    return json.dumps(value,ensure_ascii=False,allow_nan=False,separators=(",",":"))


def encode_npc_packet(payload: str) -> str:
    raw = payload.encode("utf-8")
    if len(raw) < 4096 or len(raw) > MAX_WIRE_BYTES:
        return payload
    packed = compact_json({"type":"npc_zip","payload":base64.b64encode(gzip.compress(raw, compresslevel=1)).decode("ascii")})
    return packed if len(packed.encode("utf-8")) < len(raw) else payload


def decode_npc_packet(packet: dict) -> dict:
    value = packet.get("payload")
    if not isinstance(value, str) or len(value) > MAX_WIRE_BYTES:
        raise ValueError("Invalid compressed NPC packet")
    try:
        compressed = base64.b64decode(value, validate=True)
        decoder = zlib.decompressobj(wbits=31)
        raw = decoder.decompress(compressed, MAX_WIRE_BYTES + 1)
        if len(raw) > MAX_WIRE_BYTES or not decoder.eof or decoder.unused_data or decoder.unconsumed_tail:
            raise ValueError("Compressed NPC packet exceeds limit or has invalid framing")
        data = json.loads(raw)
    except (zlib.error, UnicodeError, ValueError) as exc:
        raise ValueError("Invalid compressed NPC packet") from exc
    if not isinstance(data, dict) or data.get("type") != "npc_update":
        raise ValueError("Compressed packets may only contain NPC checkpoints")
    return data


def clean_outfit(value: object) -> list:
    if not isinstance(value, list) or len(value) != 4:
        return [0, 0, 0, 0]
    # Four stable categories, indices 0..9 in cosmetic_catalog.gd.
    return [int(v) if number(v, 0, 9) and int(v) == v else 0 for v in value]


def valid_face_damage(value: object) -> bool:
    return isinstance(value,list) and len(value)==8 and all(number(v,0,1) for v in value)

def valid_height(value: object) -> bool:
    return number(value, 167, 195) and int(value) == value


def valid_physique(p: object) -> bool:
    return isinstance(p,dict) and set(p)=={"tone","fat","groups"} and number(p["tone"],0,7) and int(p["tone"])==p["tone"] and number(p["fat"],9,28) and isinstance(p["groups"],list) and len(p["groups"])==16 and all(number(v,0,1.6) for v in p["groups"])


def valid_physique_packet(p: object) -> bool:
    return isinstance(p,list) and len(p)==25 and valid_physique({"tone":p[0],"fat":p[1],"groups":p[2:18]}) and all(number(v,0,1) for v in p[18:])


def clean_nickname(value: object) -> str:
    if not isinstance(value,str):
        return ""
    normalized=" ".join(value.split())
    normalized="".join(ch for ch in normalized if ch.isprintable() and ch not in "/\\")
    return normalized[:18]


def valid_nickname(value: object) -> bool:
    return isinstance(value,str) and 2<=len(value)<=18 and clean_nickname(value)==value


def valid_save(data: object) -> bool:
    if not isinstance(data, dict):
        return False
    if "weekly_program_v1" in data and not valid_weekly_program(data["weekly_program_v1"]):
        return False
    if "scott_stack" in data and not valid_ez_stack(data["scott_stack"]):
        return False
    if "nickname" in data and not valid_nickname(data["nickname"]):
        return False
    if "_coop_revision" in data and (type(data["_coop_revision"]) is not int or not 0 <= data["_coop_revision"] <= 2**53-1):
        return False
    if "height_cm" in data and not valid_height(data["height_cm"]):
        return False
    for field in ("strength", "endurance"):
        a = data.get(field)
        if not isinstance(a, list) or len(a) != 6 or not all(number(v, 0.001, 1e6) for v in a):
            return False
    for field in ("fatigue", "growth", "recent_dose"):
        if field in data:
            a = data[field]
            if not isinstance(a, list) or len(a) != 6 or not all(number(v, 0, 1e6) for v in a):
                return False
    for field in ("training", "deaths", "bench_weight", "grip_strength", "grip_endurance",
                  "grip_fatigue", "explosive_power", "power_fatigue", "recent_grip", "recent_power"):
        if field in data and not number(data[field], 0, 1e9):
            return False
    if "mastery" in data:
        a = data["mastery"]
        if not isinstance(a, list) or len(a) not in (10, 17, 20, 22, 23, EXERCISE_COUNT) or not all(number(v, 0, 100) for v in a):
            return False
    # Current capture_progress stores 4 summary values + 6 strength + 6
    # endurance + EXERCISE_COUNT mastery values. Keep both historical widths
    # accepted by the actual game journal; no arbitrary new row lengths.
    for field, limit, widths in (("progress_history", 180, (38, 39, 16 + EXERCISE_COUNT)), ("record_history", 300, (5,))):
        history = data.get(field, [])
        if not isinstance(history, list) or len(history) > limit or not all(isinstance(row, list) and len(row) in widths and all(number(v, 0, 1e9) for v in row) for row in history):
            return False
    if "physique" in data and not valid_physique(data["physique"]):
        return False
    if "face_damage" in data and not valid_face_damage(data["face_damage"]):
        return False
    details = data.get("record_details", {})
    if not isinstance(details, dict) or len(details) > EXERCISE_COUNT:
        return False
    if not all(isinstance(k, str) and k.isdigit() and len(k) <= 2 and int(k) < EXERCISE_COUNT and isinstance(v, dict) and len(v) <= 11 and all(isinstance(field, str) and len(field) <= 20 and number(n, 0, 1e9) for field, n in v.items()) for k, v in details.items()):
        return False
    records = data.get("records", {})
    return isinstance(records, dict) and len(records) <= 1500 and all(
        isinstance(k, str) and len(k) <= 40 and number(v, 0, 1e7) for k, v in records.items())


def body_mass_from_growth(growth: object) -> float:
    """Mirror training_balance.gd without exposing the full private save."""
    weights = (0.23, 0.20, 0.15, 0.11, 0.13, 0.18)
    total = 0.0
    if isinstance(growth, list):
        for index, weight in enumerate(weights):
            value = growth[index] if index < len(growth) else 0.0
            if isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value):
                total += max(0.0, min(1.6, float(value))) * weight
    return round(min(130.0, 50.0 + 50.0 * total), 2)


PLATE_VALUES = (1.25, 2.5, 5, 10, 15, 20, 25, 30, 35, 40, 50)
PLATE_WIDTH_MM = (14, 18, 24, 33, 42, 52, 60, 68, 75, 81, 88)
PLATE_GAP_MM = 4
PLATE_SLEEVE_MM = 480
MAX_PLATE_TOTAL = 525.0
MAX_PLATE_PAIRS = 26
IMPOSSIBLE_PLATE_WEIGHTS = (497.5, 507.5, 512.5, 515.0, 517.5)


def valid_bar_weight(weight: object) -> bool:
    return number(weight, 20, MAX_PLATE_TOTAL) and weight / 2.5 == int(weight / 2.5) and weight not in IMPOSSIBLE_PLATE_WEIGHTS


def plate_used_mm(value: list) -> int:
    return sum(PLATE_WIDTH_MM[PLATE_VALUES.index(v)] for v in value) + max(0,len(value)-1)*PLATE_GAP_MM


def valid_plate_stack(value: object) -> bool:
    return isinstance(value,list) and len(value)<=MAX_PLATE_PAIRS and all(type(v) in (int,float) and v in PLATE_VALUES for v in value) and plate_used_mm(value)<=PLATE_SLEEVE_MM


# Dedicated 1.22 m EZ implement: 246 mm from first disk to the end of
# each shaft, minus a 16 mm clamp and 2 mm air gap. Never use bench plates.
EZ_WIDTH_MM = {1.25:22, 2.5:24, 5:28, 10:36, 15:44}
EZ_SLEEVE_MM = 228
EZ_HOLES = (125.5, 135.5, 140.5, 143.0, 145.5)


def valid_ez_stack(value: object) -> bool:
    return (isinstance(value,list) and len(value)<=9 and
            all(type(v) in (int,float) and v in EZ_WIDTH_MM for v in value) and
            sum(EZ_WIDTH_MM[v] for v in value)+3*max(0,len(value)-1)<=EZ_SLEEVE_MM)


def valid_ez_weight(weight: object) -> bool:
    return number(weight,8,148) and (weight-8)%2.5==0 and weight not in EZ_HOLES


# Optional private weekly prescription. Mirror personal_training_program.gd
# exactly; it never enters the public profile or NPC/gameplay wire fields.
WEEKLY_KEY = "weekly_program_v1"
WEEKLY_TIMED = (3,4,9,10,11,12,13,14,15,16,20,33)
WEEKLY_DB = (2,4,6,8,10,12,14,16,18,20,22,24,26,28,30,32,36,40)
WEEKLY_IRON = (6,22,23,24,25,26,27,29)


def weekly_whole(v, lo, hi):
    return number(v,lo,hi) and int(v)==v


def weekly_load(ex, kg):
    if not number(kg,0,525):
        return False
    if ex in (6,22):
        return valid_bar_weight(kg)
    if ex==23:
        return valid_ez_weight(kg)
    if ex in (24,25,26,27):
        return kg in WEEKLY_DB
    if ex==29:
        return 2.5<=kg<=60 and kg%2.5==0
    if ex in (0,1,2,3,4,5):
        return kg<=(80 if ex in (0,2,5) else 50) and kg%2.5==0
    return kg==0


def weekly_row(ex,kg,target,sets,grip=0):
    return dict(ex=ex,kg=kg,grip=grip,target=target,sets=sets)


def weekly_template(name):
    r=weekly_row
    if name=="balanced":
        return [[r(9,0,6,2),r(1,0,3,2),r(22,20,3,2)],[r(23,8,5,2),r(24,6,5,2),r(25,6,5,2)],[r(22,20,4,2),r(1,0,4,2),r(9,0,8,2),r(26,2,5,1)]]
    if name=="gym":
        return [[r(22,20,5,2),r(6,25,5,2),r(25,6,5,2),r(26,2,6,1)],[r(22,20,5,2),r(24,6,5,2),r(23,8,5,2),r(27,4,5,1)],[r(6,25,5,2),r(25,6,5,2),r(23,8,5,2),r(9,0,8,1)]]
    if name=="street":
        return [[r(0,0,3,2),r(5,0,3,2),r(9,0,8,2)],[r(28,0,1,2),r(32,0,1,2),r(33,0,6,2)],[r(0,0,3,2,2),r(3,0,4,2),r(1,0,5,2),r(9,0,10,1)]]
    return []


def weekly_target(ex,t):
    if ex in WEEKLY_TIMED:
        return weekly_whole(t,2,120) and t%2==0
    return weekly_whole(t,1,1 if ex in (7,8) else 50)


def weekly_days(value):
    if not isinstance(value,list) or len(value)!=3:
        return False
    for day in value:
        if not isinstance(day,list) or not 1<=len(day)<=6:
            return False
        seen=set()
        for row in day:
            if not isinstance(row,dict) or set(row)!={"ex","kg","grip","target","sets"} or not weekly_whole(row["ex"],0,33):
                return False
            ex=row["ex"]
            if not weekly_load(ex,row["kg"]) or not weekly_whole(row["grip"],0,2 if ex==0 else 0) or not weekly_target(ex,row["target"]) or not weekly_whole(row["sets"],1,4):
                return False
            key=(ex,row["kg"],row["grip"],row["target"])
            if key in seen:
                return False
            seen.add(key)
    return True


def weekly_marks(value,days,session,phase):
    if not isinstance(value,list) or len(value)!=3:
        return False
    for day,(marks,rows) in enumerate(zip(value,days)):
        if not isinstance(marks,list) or len(marks)!=len(rows):
            return False
        full=True
        for vals,row in zip(marks,rows):
            if not isinstance(vals,list) or len(vals)>row["sets"] or (not full and vals):
                return False
            for v in vals:
                if not weekly_whole(v,row["target"],1e7) or (row["ex"] in WEEKLY_TIMED and v%2!=0) or (row["ex"] in (7,8) and v!=1):
                    return False
            full=full and len(vals)==row["sets"]
        if day<session and not full or day>session and any(marks) or day==session and full==(phase=="active"):
            return False
    return True


def weekly_recommend(days):
    result=[[dict(row) for row in day] for day in days]
    for day in result:
        for row in day:
            ex,kg,t=row["ex"],row["kg"],row["target"]
            if ex in WEEKLY_IRON and t>=8:
                if ex in (24,25,26,27):
                    loads=WEEKLY_DB
                else:
                    start=8. if ex==23 else (20. if ex in (6,22) else 2.5)
                    end=148. if ex==23 else (525. if ex in (6,22) else 60.)
                    loads=tuple(start+i*2.5 for i in range(int((end-start)/2.5)+1) if weekly_load(ex,start+i*2.5))
                idx=loads.index(kg)
                if idx+1<len(loads):
                    row.update(kg=loads[idx+1],target=max(6,min(8,t-2)))
                    continue
            row["target"]=min(120 if ex in WEEKLY_TIMED else (1 if ex in (7,8) else 50),t+(2 if ex in WEEKLY_TIMED else 1))
    return result if weekly_days(result) else days


def weekly_skeleton(a,b):
    return all(len(x)==len(y) and all(all(r[k]==s[k] for k in ("ex","grip","sets")) for r,s in zip(x,y)) for x,y in zip(a,b))


def valid_weekly_program(v):
    if not isinstance(v,dict) or set(v)!={"version","selected","cycle","session","phase","days","marks","previous"}:
        return False
    if not weekly_whole(v["version"],1,1) or v["selected"] not in ("balanced","gym","street","custom") or not weekly_whole(v["cycle"],1,9999) or not weekly_whole(v["session"],0,2):
        return False
    cycle,session,phase,days,marks,prev=(v[k] for k in ("cycle","session","phase","days","marks","previous"))
    if phase not in ("active","between","complete") or phase=="between" and session==2 or phase=="complete" and session!=2:
        return False
    if not weekly_days(days) or not weekly_marks(marks,days,session,phase):
        return False
    base=weekly_template(v["selected"])
    if cycle==1:
        return isinstance(prev,dict) and not prev and (not base or days==base)
    if not isinstance(prev,dict) or set(prev)!={"cycle","days","marks"} or not weekly_whole(prev["cycle"],cycle-1,cycle-1):
        return False
    old=prev["days"]
    return weekly_days(old) and weekly_marks(prev["marks"],old,2,"complete") and (days==old or days==weekly_recommend(old)) and (not base or weekly_skeleton(old,base) and (cycle!=2 or old==base))


def clean_plates(value: object, weight: float, exercise: int = 6) -> list | None:
    if exercise == 23:
        return value if valid_ez_stack(value) and 8+2*sum(value)==weight else None
    if exercise not in (6,22) or not valid_plate_stack(value):
        return None
    return value if 20 + 2 * sum(value) == weight else None


def clean_state(s: object) -> list | None:
    # x,y,z,yaw,mounted,exercise,height,sway,form,mass,grip,failed,mount,
    # growth,hairstyle,airborne,walk_speed,reps,hold_time
    if not isinstance(s, list) or len(s) != 19:
        return None
    # High pulls on the bar/pair of rings have extra measured travel. Other
    # poses retain their established 0..1 normalized range.
    max_height = 1.4 if s[4] == 1 and s[5] in (0, 28, 29) else 1
    bounds = {0: (-38, 38), 1: (-3, 5), 2: (-32, 36), 3: (-20, 20),
              4: (0, 1), 5: (0, EXERCISE_COUNT-1), 6: (0, max_height), 7: (0, 1),
              8: (0, 1), 9: (0, MAX_PLATE_TOTAL if s[5] in (6,22) else 300), 10: (0, 2), 11: (0, 1),
              12: (0, 1), 14: (0, 100), 15: (-1, 1), 16: (0, 4),
              17: (0, 100000), 18: (0, 100000)}
    if not all(number(s[i], *bound) for i, bound in bounds.items()):
        return None
    for i in (4, 5, 10, 11, 14, 17):
        if int(s[i]) != s[i]:
            return None
    if s[4] == 1 and s[5] == 23 and not valid_ez_weight(s[9]):
        return None
    if s[4] == 1 and s[5] in (6,22) and not valid_bar_weight(s[9]):
        return None
    growth = s[13]
    if not isinstance(growth, list) or len(growth) != 6 or not all(number(v, 0, 1.6) for v in growth):
        return None
    return s


def valid_npcs(value: object, legacy: bool = False) -> bool:
    if not isinstance(value, list) or len(value) not in ((5, NPC_COUNT) if legacy else (NPC_COUNT,)):
        return False
    for i, p in enumerate(value):
        if not isinstance(p, dict) or not number(p.get("style"),0,4) or int(p["style"]) != p["style"] or (i < 5 and p["style"] != i) or not isinstance(p.get("name"), str) or not 1 <= len(p["name"]) <= 32:
            return False
        if not resident_marks(p):
            return False
        if "height_cm" in p and not valid_height(p["height_cm"]):
            return False
        for key in ("strength", "endurance", "growth", "fatigue", "recent"):
            a = p.get(key)
            limit = 1.6 if key == "growth" else 100 if key == "fatigue" else 48 if key == "recent" else 1e6
            if not isinstance(a, list) or len(a) != 6 or not all(number(v, 0, limit) for v in a):
                return False
        for key in ("grip", "grip_endurance", "grip_fatigue", "power", "training", "cursor", "sets", "hair"):
            if not number(p.get(key), 0, 100 if key == "grip_fatigue" else 10 if key == "hair" else 1e9):
                return False
        for key in ("power_fatigue", "recent_grip", "recent_power", "failures", "deaths"):
            if key in p and not number(p[key], 0, 100 if key == "power_fatigue" else 48 if key.startswith("recent") else 1e9):
                return False
        mastery = p.get("mastery")
        if mastery is not None and (not isinstance(mastery, list) or len(mastery) not in (17, 20, 22, 23, EXERCISE_COUNT) or not all(number(v, 0, 100) for v in mastery)):
            return False
        relations=p.get("relations",{})
        if not isinstance(relations,dict) or not set(relations).issubset({"solo","host","guest"}):
            return False
        for rel in relations.values():
            if not isinstance(rel,dict) or not set(rel).issubset({"trust","respect","rivalry","meetings","wins","losses","draws","shared"}) or not all(number(v,0,100 if k in ("trust","respect","rivalry") else 100000) for k,v in rel.items()):
                return False
        if "physique" in p and not valid_physique(p["physique"]):
            return False
        if "local_pump" in p and (not isinstance(p["local_pump"],list) or len(p["local_pump"])!=6 or not all(number(v,0,1) for v in p["local_pump"])):
            return False
        if "face_damage" in p and not valid_face_damage(p["face_damage"]):
            return False
        neighbors=p.get("neighbors",{})
        if not isinstance(neighbors,dict) or len(neighbors)>NPC_COUNT or any(k not in {str(i) for i in range(NPC_COUNT)} or not number(v,0,10000) or int(v)!=v for k,v in neighbors.items()):
            return False
        records = p.get("records")
        if not isinstance(records, dict) or len(records) > 1500 or not all(isinstance(k, str) and len(k) <= 40 and number(v, 0, 1e7) for k,v in records.items()):
            return False
    return True

def plates_for(weight: float) -> list:
    target = min(int((MAX_PLATE_TOTAL-20)/2.5),max(0,int(round((weight-20)/2.5))))
    while not valid_bar_weight(20+2.5*target):
        target -= 1
    by_count = {0: []}
    by_width = {0: []}
    for n in range(1,target+1):
        prior = [(n-int(v/1.25),v) for v in reversed(PLATE_VALUES) if n-int(v/1.25)>=0]
        by_count[n]=min((by_count[k]+[v] for k,v in prior),key=len)
        by_width[n]=min((by_width[k]+[v] for k,v in prior),key=plate_used_mm)
    out=by_count[target]
    if plate_used_mm(out)>PLATE_SLEEVE_MM:out=by_width[target]
    return sorted(out,reverse=True)


def station_for(state: list, requested: object = None) -> int:
    if state[4] != 1:
        return -1
    ex = int(state[5])
    kind = 0 if ex in (0,2,3,4,7,8,9,10,11,12,13,17,18,19,20,21) else ex if ex in (5,6,22,23) else 24 if 24 <= ex <= 27 else 28 if 28 <= ex <= 33 else -1
    if kind < 0:
        return -1
    if number(requested, 0, len(STATION_TYPES)-1) and int(requested) == requested:
        sid = int(requested)
        x,z = STATION_CENTERS[sid]
        if STATION_TYPES[sid] == kind and math.hypot(state[0]-x,state[2]-z) <= 3.2:
            return sid
    distances = [(math.hypot(state[0]-x,state[2]-z), i) for i,(x,z) in enumerate(STATION_CENTERS) if STATION_TYPES[i] == kind]
    distance, sid = min(distances)
    return sid if distance <= 1.65 else -1


def _clean_motion_base(value: object) -> dict:
    if not isinstance(value, dict):
        return {}
    result = {}
    for key, low, high in (("fall", -1, 1), ("slip", -1, 1), ("collision_fall", -1, 3), ("walk_phase", 0, 1), ("idle_clock", 0, 60), ("gait_fatigue", 0, 1), ("walk_style", 0, 7), ("run_style", 0, 4), ("equipment_entry_style", 0, 3), ("bench_entry_style", 0, 3), ("height_cm", 167, 195), ("strength_ratio", 0, 4)):
        v = value.get(key)
        if number(v, low, high) and (key != "height_cm" or valid_height(v)):
            result[key] = int(v) if key in ("walk_style", "run_style", "equipment_entry_style", "bench_entry_style", "height_cm") else v
    # Replicate a normalized local travel vector so remote peers animate
    # backpedals and side-steps instead of assuming every stride is forward.
    direction = value.get("gait_direction")
    if isinstance(direction, list) and len(direction) == 2 and all(number(v, -1, 1) for v in direction):
        magnitude = math.hypot(float(direction[0]), float(direction[1]))
        if 0.001 <= magnitude <= math.sqrt(2.0):
            result["gait_direction"] = [float(direction[0]) / magnitude, float(direction[1]) / magnitude]
    collision_direction = value.get("collision_direction")
    if isinstance(collision_direction, list) and len(collision_direction) == 2 and all(number(v, -1, 1) for v in collision_direction):
        magnitude = math.hypot(float(collision_direction[0]), float(collision_direction[1]))
        if magnitude <= math.sqrt(2.0):
            result["collision_direction"] = [float(collision_direction[0]) / magnitude, float(collision_direction[1]) / magnitude] if magnitude > 0.001 else [0.0, 0.0]
    if isinstance(value, dict) and type(value.get("collision_heavy")) is bool:
        result["collision_heavy"] = value["collision_heavy"]
    return result


def clean_public_profile(value: object) -> dict | None:
    if not isinstance(value,dict) or not valid_nickname(value.get("nickname")) or not valid_height(value.get("height_cm")):
        return None
    result={"nickname":value["nickname"],"height_cm":int(value["height_cm"]),"role":"Игрок","style":0}
    for key,low,high in (("strength",0.001,1e6),("endurance",0.001,1e6),("growth",0,1.6),("fatigue",0,100)):
        values=value.get(key)
        if not isinstance(values,list) or len(values)!=6 or not all(number(v,low,high) for v in values):
            return None
        result[key]=[float(v) for v in values]
    for key,low,high in (("grip",0,1000),("grip_endurance",0,1000),("grip_fatigue",0,100),("power",0,1000),("power_fatigue",0,100),("deaths",0,1e9)):
        number_value=value.get(key)
        if not number(number_value,low,high):
            return None
        result[key]=int(number_value) if key=="deaths" else float(number_value)
    mastery=value.get("mastery")
    if not isinstance(mastery,list) or len(mastery) not in (17,20,22,23,EXERCISE_COUNT) or not all(number(v,0,100) for v in mastery):
        return None
    result["mastery"]=[float(v) for v in mastery]
    return result


def clean_motion(value: object) -> dict:
    result=_clean_motion_base(value)
    if isinstance(value,dict) and valid_face_damage(value.get("face_damage")):
        result["face_damage"]=value["face_damage"]
    if isinstance(value,dict) and valid_physique_packet(value.get("physique")):
        result["physique"]=value["physique"]
    if isinstance(value,dict):
        profile=clean_public_profile(value.get("profile"))
        if profile is not None:
            result["profile"]=profile
    return result

def valid_checkpoint(value: object, legacy: bool = False) -> bool:
    # Full simulation checkpoint: path, timers, earned work and current set.
    # Only accept finite JSON and the expected vector/phase structure.
    if not isinstance(value, list) or len(value) not in ((5, NPC_COUNT) if legacy else (NPC_COUNT,)):
        return False
    def vec(v):
        return isinstance(v,list) and len(v)==3 and all(number(n,-100,100) for n in v)
    for a in value:
        if not isinstance(a,dict) or len(a)>100:
            return False
        if not resident_checkpoint(a):
            return False
        if any(key.startswith(("arena_", "gang_")) for key in a):
            return False
        if a.get("phase") not in ("rest","walk","mount","train","exit","failed","fall","social","social_walk","away"):
            return False
        if not all(vec(a.get(k)) for k in ("pos","exit_from","exit_to")):
            return False
        path = a.get("path")
        if not isinstance(path,list) or len(path)>450 or not all(vec(v) for v in path):
            return False
        for key in ("yaw","timer","station","ex","kg","reps","hold","height","air","blend","speed","intensity","grip","target"):
            if not number(a.get(key),-100,1e7):
                return False
        if not number(a["station"],-1,len(STATION_TYPES)-1) or int(a["station"]) != a["station"]:
            return False
        for key,lo,hi in (("visit_left",0,10000),("social_time",0,10000),("social_duration",0,10000),("social_target",-1,NPC_COUNT-1),("seat",-1,21),("speech_left",0,10),("invite_left",0,10000),("rest_count",0,1e9),("social_cooldown",0,10000),("collision_fall",-1,3),("collision_cooldown",0,10)):
            if key in a and not number(a[key],lo,hi):
                return False
        if a.get("effort_mode","balanced") not in ("easy","balanced","failure"):
            return False
        if "walk_stall" in a and not number(a["walk_stall"],0,4.1):
            return False
        if "collision_direction" in a and not vec(a["collision_direction"]):
            return False
        if "collision_velocity" in a:
            velocity=a["collision_velocity"]
            if not vec(velocity) or sum(float(v)*float(v) for v in velocity)>2.25:
                return False
        if "collision_heavy" in a and type(a["collision_heavy"]) is not bool:
            return False
        if "social_kind" in a and a["social_kind"] not in ("","warmup","water","phone","sit","chat","watch","wait","invite","arrive","leave","stroll","patrol","stretch","coach","spectate","lookaround","chat_wait","greet","breathe","player_chat"):
            return False
        if a.get("talk_role","") not in ("","solo","host","guest"):
            return False
        for key,lo,hi in (("chat_topic",-1,31),("chat_next",0,70),("talk_lease",0,10)):
            if key in a and not number(a[key],lo,hi):
                return False
        if "speech" in a and (not isinstance(a["speech"],str) or len(a["speech"])>180):
            return False
        if "population_target" in a and (not number(a["population_target"],1,NPC_COUNT) or a["population_target"]!=int(a["population_target"])):
            return False
        if "population_absent" in a and (type(a["population_absent"]) is not bool or (a["population_absent"] and (a.get("away") is not True or a.get("phase")!="away" or a.get("station")!=-1))):
            return False
        if "away" in a and type(a["away"]) is not bool:
            return False
        life=a.get("life",{})
        if not isinstance(life,dict) or len(life)>16:
            return False
        for key,lo,hi in (("rng",1,2147483646),("attempts",0,1e9),("breaks",0,1e9),("last_partner",-1,NPC_COUNT-1),("chat_turn",-1,6),("chat_count",0,1e9),("notice_left",0,10000),("look_left",0,10),("elapsed",0,100000),("observed",-1,NPC_COUNT-1),("next_comment",0,10000),("leisure_left",0,3),("record_before",0,1e7),("training_left",0,10000)):
            if key in life and not number(life[key],lo,hi):
                return False
        if life.get("look_role","") not in ("","solo","host","guest") or not isinstance(life.get("last_kind",""),str) or len(life.get("last_kind",""))>32:
            return False
        event=a.get("district_event")
        if event is not None:
            if not isinstance(event,dict) or set(event)!={"serial","kind","stage","left","ids","scores","line"}:
                return False
            if event["kind"] not in ("","strong","shared","record","district") or event["stage"] not in ("idle","sets","invite","result"):
                return False
            if not number(event["serial"],0,1e9) or not number(event["left"],0,600) or not isinstance(event["line"],str) or len(event["line"])>220:
                return False
            ids,scores=event["ids"],event["scores"]
            if not isinstance(ids,list) or len(ids)>4 or not all(number(i,0,NPC_COUNT-1) and int(i)==i for i in ids) or len(set(ids))!=len(ids):
                return False
            if not isinstance(scores,list) or len(scores)>4 or not all(number(s,-1,1000) for s in scores):
                return False
            if event["stage"]=="sets" and (not ids or len(scores)!=len(ids)):
                return False
        duel=a.get("duel_state",{})
        if not isinstance(duel,dict) or len(json.dumps(duel))>2000:
            return False
        if duel and (duel.get("role") not in ("host","guest","solo") or duel.get("phase") not in ("npc","exit","ready","player","done","cancelled") or not number(duel.get("station"),0,len(STATION_TYPES)-1) or not number(duel.get("id"),0,NPC_COUNT-1) or duel.get("ex") not in (0,4,6) or not (valid_bar_weight(duel.get("kg")) if duel.get("ex")==6 else duel.get("kg")==0)):
            return False
        for key in ("pending_s","pending_e","pending_g","earned_s","earned_e","earned_g"):
            v=a.get(key)
            if not isinstance(v,list) or len(v)!=6 or not all(number(n,0,1e7) for n in v):
                return False
    try:
        return len(json.dumps(value,allow_nan=False)) < 600000
    except (ValueError,TypeError):
        return False
