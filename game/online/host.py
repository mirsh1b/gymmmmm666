"""Single private two-player world. Run only on the host's computer."""
from __future__ import annotations

import argparse
import asyncio
import base64
import gzip
import zlib
import contextlib
import hmac
import json
import math
import os
from pathlib import Path
import re
import secrets
import shutil
import sys
import time

from aiohttp import web, WSMsgType

ROOT = Path(__file__).resolve().parent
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


def atomic_json(path: Path, data: object) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    with tmp.open("w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, allow_nan=False, separators=(",", ":"))
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)


def load_json(path: Path, default: object) -> object:
    if not path.exists():
        return default
    return json.loads(path.read_text(encoding="utf-8"))


def read_profile(path: Path) -> dict | None:
    # A backup is only used when the primary is present but corrupt.
    # A deliberate deletion must never resurrect a profile.
    if not path.exists():
        return None
    try:
        data=load_json(path,None)
        if valid_save(data):
            return data
    except (OSError,ValueError):
        pass
    backup=load_json(path.with_suffix(".json.bak"),None)
    if not valid_save(backup):
        raise ValueError(f"Corrupt save: {path.name}")
    return backup


def write_profile(path: Path, data: dict) -> None:
    # Keep one verified previous revision, including league experience.
    if path.exists():
        try:
            previous=load_json(path,None)
        except (OSError,ValueError):
            previous=None
        if valid_save(previous):
            # Replay of a committed save must preserve the last distinct backup.
            if previous == data:
                return
            atomic_json(path.with_suffix(".json.bak"),previous)
    atomic_json(path,data)


def same_profile(a: dict | None, b: dict | None) -> bool:
    if not isinstance(a,dict) or not isinstance(b,dict):
        return a is b
    left=dict(a)
    right=dict(b)
    left.pop("saved_at",None)
    return left==right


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
    for field, limit, width in (("progress_history", 180, 39), ("record_history", 300, 5)):
        history = data.get(field, [])
        if not isinstance(history, list) or len(history) > limit or not all(isinstance(row, list) and (len(row) == width or field == "progress_history" and len(row) == width-1) and all(number(v, 0, 1e9) for v in row) for row in history):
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


def clean_plates(value: object, weight: float, exercise: int = 6) -> list | None:
    if exercise == 23:
        if not isinstance(value, list) or len(value) > 4 or not all(type(v) in (int,float) and v in (1.25,2.5,5,10,15) for v in value):
            return None
        return value if 8 + 2 * sum(value) == weight and weight <= 68 else None
    if exercise != 6:
        return None
    if not isinstance(value, list) or len(value) > 5:
        return None
    if not all(type(v) in (int, float) and v in PLATE_VALUES for v in value):
        return None
    return value if 20 + 2 * sum(value) == weight and weight <= 300 else None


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
              8: (0, 1), 9: (0, 300), 10: (0, 2), 11: (0, 1),
              12: (0, 1), 14: (0, 100), 15: (-1, 1), 16: (0, 4),
              17: (0, 100000), 18: (0, 100000)}
    if not all(number(s[i], *bound) for i, bound in bounds.items()):
        return None
    for i in (4, 5, 10, 11, 14, 17):
        if int(s[i]) != s[i]:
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
    target = min(112,max(0,int(round((weight-20)/2.5))))
    best = {0: []}
    for n in range(1,target+1):
        choices = [best[n-int(v/1.25)]+[v] for v in reversed(PLATE_VALUES) if n-int(v/1.25) in best]
        if choices:
            best[n]=min(choices,key=len)
    return sorted(best.get(target,[]),reverse=True)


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
        if duel and (duel.get("role") not in ("host","guest","solo") or duel.get("phase") not in ("npc","exit","ready","player","done","cancelled") or not number(duel.get("station"),0,len(STATION_TYPES)-1) or not number(duel.get("id"),0,NPC_COUNT-1) or duel.get("ex") not in (0,4,6) or not number(duel.get("kg"),0,300)):
            return False
        for key in ("pending_s","pending_e","pending_g","earned_s","earned_e","earned_g"):
            v=a.get(key)
            if not isinstance(v,list) or len(v)!=6 or not all(number(n,0,1e7) for n in v):
                return False
    try:
        return len(json.dumps(value,allow_nan=False)) < 600000
    except (ValueError,TypeError):
        return False


class World:

    def __init__(self, data: Path, builds: Path, native_revision: str = ""):
        if native_revision and not SHA.fullmatch(native_revision):
            raise ValueError("Native version must be the exact 40-character build SHA")
        self.native_revision = native_revision
        self.data = data
        self.builds = builds
        self.data.mkdir(parents=True, exist_ok=True)
        self.builds.mkdir(parents=True, exist_ok=True)
        key_path = data / "keys.json"
        if not key_path.exists():
            atomic_json(key_path, {role: secrets.token_urlsafe(24) for role in ROLES})
        self.keys = load_json(key_path, {})
        if not isinstance(self.keys, dict) or set(self.keys) != set(ROLES) or not all(
            isinstance(k, str) and len(k) >= 24 for k in self.keys.values()
        ) or self.keys["host"] == self.keys["guest"]:
            raise RuntimeError("Invalid keys.json; restore it rather than overwriting profiles")
        self.peers: dict[str, web.WebSocketResponse] = {}
        # One bounded save ledger per private role, retained across reconnects.
        # A fresh client session may restart its operation counter at one.
        self.save_sessions: dict[str, tuple[str, dict[int, int]]] = {}
        self.peer_transports: dict[str, asyncio.Transport] = {}
        self.snapshot_pending: dict[str, dict[str, str]] = {}
        self.compressed_peers: set[str] = set()
        self.npc_ack_peers: set[str] = set()
        self.npc_alive_at = -1e9
        self.snapshot_tasks: dict[str, asyncio.Task] = {}
        self.player_sample_ms: dict[str, int] = {}
        self.npc_sample_ms = -1
        self.states: dict[str, list] = {}
        self.outfits: dict[str, list] = {}
        self.player_plates: dict[str, list] = {}
        self.npc_members: set[str] = set()
        self.player_revision = {role: 0 for role in ROLES}
        self.record_board_revision = 0
        self.rack_revision = 0
        self.weather_revision = 0
        self.npc_owner = ""
        profile_path = data / "npc_profiles.json"
        world_path = data / "world_sync.json"
        damaged_snapshots = []
        try:
            self.npc_profiles = load_json(profile_path, [])
        except (OSError, ValueError):
            damaged_snapshots.append(profile_path)
            self.npc_profiles = []
        self.npc_states: list = []
        self.npc_saved_at = 0.0
        self.npc_epoch = 0
        self.npc_sequence = 0
        self.npc_sample_ms = -1
        self.npc_last_update = 0.0
        self.player_last_state: dict[str, float] = {}
        self.npc_checkpoint: list = []
        self.npc_stations: list = []
        self.player_stations: dict[str, int] = {}
        self.player_motion: dict[str, dict] = {}
        self.rack_stacks = [[15],[15],[15]]
        try:
            saved_world = load_json(world_path, {})
        except (OSError, ValueError):
            damaged_snapshots.append(world_path)
            saved_world = {}
        # An independent play clock; changing the time-of-day lighting never advances tournaments.
        self.meet_stamp = time.monotonic()
        old_clock = saved_world.get("meet_clock",0) if isinstance(saved_world,dict) else 0
        self.meet_seconds = float(old_clock) if number(old_clock,0,1.1e11) else 0.0
        old_key = saved_world.get("meet_key",0) if isinstance(saved_world,dict) else 0
        self.meet_key = int(old_key) if type(old_key) is int and 0<old_key<1e15 else int(time.time()*1000)
        self.weather = int(saved_world.get("weather", 0)) if isinstance(saved_world,dict) and number(saved_world.get("weather",0),0,2) else 0
        saved_time = saved_world.get("weather_time_mode", 0) if isinstance(saved_world, dict) else 0
        saved_hour = saved_world.get("weather_hour", 12.0) if isinstance(saved_world, dict) else 12.0
        self.weather_time_mode = int(saved_time) if number(saved_time, 0, 4) and int(saved_time) == saved_time else 0
        self.weather_hour_anchor = float(saved_hour) % 24.0 if number(saved_hour, 0, 24) else 12.0
        if self.weather_time_mode:
            self.weather_hour_anchor = WEATHER_TIME_HOURS[self.weather_time_mode]
        self.weather_clock_anchor = time.monotonic()
        racks = saved_world.get("racks") if isinstance(saved_world,dict) else None
        if isinstance(racks,list) and len(racks) in (2,3) and all(isinstance(v,list) and len(v)<=5 and all(type(n) in (int,float) and n in PLATE_VALUES for n in v) and sum(v)<=140 for v in racks):
            self.rack_stacks=racks+[[15] for _ in range(3-len(racks))]
        if isinstance(saved_world,dict) and valid_npcs(saved_world.get("profiles"), True) and valid_checkpoint(saved_world.get("checkpoint"), True):
            states = saved_world.get("states")
            if isinstance(states,list) and len(states)==len(saved_world["profiles"])==len(saved_world["checkpoint"]) and all(clean_state(v) is not None for v in states):
                self.npc_profiles = saved_world["profiles"]
                self.npc_states = states
                self.npc_checkpoint = saved_world["checkpoint"]
                self.npc_stations = sorted({int(a["station"]) for a in self.npc_checkpoint
                                            if a["station"] >= 0 and a["phase"] in ("mount","train","exit","failed","fall")})
        if damaged_snapshots:
            if not valid_npcs(self.npc_profiles, True):
                raise ValueError("NPC world snapshots are corrupt; restore server data before continuing.")
            for damaged in damaged_snapshots:
                # Do not silently overwrite the only evidence of a damaged file.
                recovery = damaged.with_name(f"{damaged.stem}.corrupt-{time.time_ns()}.json")
                shutil.copy2(damaged, recovery)
                print("Recovered NPC roster; preserved damaged snapshot:", recovery.name, flush=True)
        self.current = ""
        pointer = builds / "current.txt"
        if pointer.exists():
            candidate = pointer.read_text().strip()
            if self.build_ok(candidate) and self.build_compatible(candidate):
                self.current = candidate
        if self.native_revision:
            self.current = self.native_revision
        self.last_http = 0.0

    def build_ok(self, sha: str) -> bool:
        return bool(SHA.fullmatch(sha)) and all((self.builds / sha / n).is_file()
            for n in ("index.html", "index.js", "index.wasm", "index.pck", VERSION_FILE))

    def build_compatible(self, sha: str) -> bool:
        requirement=self.builds / sha / "world-sync.txt"
        try:
            return not requirement.is_file() or 1 <= int(requirement.read_text().strip()) <= WORLD_SYNC
        except (OSError,ValueError):
            return False

    def role_for(self, key: object) -> str | None:
        if not isinstance(key, str) or len(key) > 128:
            return None
        return next((role for role in ROLES if hmac.compare_digest(key, self.keys[role])), None)

    def profile_path(self, role: str, slot: int) -> Path:
        return self.data / role / f"slot_{slot+1}.json"

    def save_state_path(self, role: str, slot: int) -> Path:
        return self.data / role / f"slot_{slot+1}.state.json"

    def save_state(self, role: str, slot: int) -> dict:
        path=self.save_state_path(role,slot)
        # The backup is written before the primary. A process can die in that
        # narrow window while the old primary is still valid. Select the newest
        # valid revision across BOTH files, otherwise a committed delete could
        # be forgotten and an old profile resurrected on the next launch.
        candidates=[]
        for candidate in (path,path.with_suffix(path.suffix+".bak")):
            try:
                value=load_json(candidate,None)
            except (OSError,ValueError):
                continue
            if valid_save_state(value):
                candidates.append(value)
        if candidates:
            value=max(candidates,key=lambda item:(item["revision"],bool(item["deleted"])))
            if value["deleted"]:
                return value
            # A crash can happen after the atomic profile write but before
            # its manifest update. The profile revision is also durable.
            try:
                profile=read_profile(self.profile_path(role,slot))
            except (OSError,ValueError):
                profile=None
            profile_revision=profile.get("_coop_revision",0) if isinstance(profile,dict) else 0
            if type(profile_revision) is int and profile_revision>value["revision"]:
                return {"revision":profile_revision,"deleted":False}
            return value
        # Migrate old server profiles that predate the durable revision ledger.
        try:
            profile=read_profile(self.profile_path(role,slot))
        except (OSError,ValueError):
            profile=None
        revision=profile.get("_coop_revision",0) if isinstance(profile,dict) else 0
        if type(revision) is not int or revision<0:
            revision=0
        return {"revision":revision,"deleted":False}

    def save_states(self, role: str) -> list:
        return [self.save_state(role,slot) for slot in range(SAVE_SLOT_COUNT)]

    def write_save_state(self, role: str, slot: int, revision: int, deleted: bool) -> None:
        path=self.save_state_path(role,slot)
        state={"revision":revision,"deleted":deleted}
        # Write the recovery copy first so deletion tombstones survive damage.
        atomic_json(path.with_suffix(path.suffix+".bak"),state)
        atomic_json(path,state)

    def profiles(self, role: str) -> list:
        result = []
        for slot in range(SAVE_SLOT_COUNT):
            state=self.save_state(role,slot)
            if state["deleted"]:
                result.append(None)
                continue
            try:
                result.append(read_profile(self.profile_path(role,slot)))
            except (OSError,ValueError) as exc:
                # One damaged profile must not prevent other slots or local recovery.
                print("Preserving unreadable profile:",role,slot+1,type(exc).__name__,flush=True)
                result.append(None)
        return result

    async def deliver(self, role: str, ws: web.WebSocketResponse, payload: str, replaceable: bool = False) -> None:
        # Never build up a queue of obsolete world/pose frames for a slow peer.
        # Reliable events (leases, authority changes, replies) are not dropped.
        if ws.closed or self.peers.get(role) is not ws:
            return
        transport = self.peer_transports.get(role)
        if transport is not None:
            if transport.is_closing():
                return
            if replaceable and transport.get_write_buffer_size() >= SNAPSHOT_BACKLOG_BYTES:
                return
        try:
            await asyncio.wait_for(ws.send_str(payload),
                                   SNAPSHOT_SEND_TIMEOUT if replaceable else CONTROL_SEND_TIMEOUT)
        except asyncio.TimeoutError:
            # Compression is disabled: aiohttp writes an entire uncompressed frame
            # before awaiting drain. A slow drain is not a broken connection.
            # Drop future replaceable snapshots via the backlog check, not the peer.
            if not replaceable:
                print("Control send timed out:", role, flush=True)
                if transport is not None and not transport.is_closing():
                    transport.abort()
        except (ConnectionError, RuntimeError, OSError) as exc:
            print("Peer send failed:", role, type(exc).__name__, flush=True)
            if transport is not None and not transport.is_closing():
                transport.abort()

    async def broadcast(self, data: dict, skip: str = "", *, replaceable: bool = False) -> None:
        payload = compact_json(data)
        # Keep reliable control notifications inline, including disconnect cleanup.
        targets = [(role, ws) for role, ws in list(self.peers.items()) if role != skip]
        compressed = encode_npc_packet(payload) if data.get("type")=="npc_roster" and self.compressed_peers else payload
        if replaceable:
            await asyncio.gather(*(self.deliver(role, ws, compressed if role in self.compressed_peers else payload, True) for role, ws in targets))
        else:
            for role, ws in targets:
                await self.deliver(role, ws, compressed if role in self.compressed_peers else payload)

    def queue_snapshot(self, data: dict, skip: str = "") -> None:
        # One latest frame per stream and peer, independent of the receive loop.
        # Reliable events continue through broadcast/send_to with revisions.
        key = str(data["type"]) + ":" + str(data.get("role", ""))
        payload = compact_json(data)
        compressed = encode_npc_packet(payload) if data.get("type")=="npc_roster" and self.compressed_peers else payload
        for role, ws in list(self.peers.items()):
            if role == skip or ws.closed:
                continue
            self.snapshot_pending.setdefault(role, {})[key] = compressed if role in self.compressed_peers else payload
            task = self.snapshot_tasks.get(role)
            if task is None or task.done():
                self.snapshot_tasks[role] = asyncio.create_task(self.drain_snapshots(role, ws))

    async def drain_snapshots(self, role: str, ws: web.WebSocketResponse) -> None:
        try:
            while self.peers.get(role) is ws and not ws.closed:
                pending = self.snapshot_pending.get(role, {})
                if not pending:
                    return
                transport = self.peer_transports.get(role)
                if transport is not None:
                    if transport.is_closing():
                        return
                    if transport.get_write_buffer_size() >= SNAPSHOT_BACKLOG_BYTES:
                        await asyncio.sleep(.025)
                        continue
                # A player pose is small and should not sit behind the world checkpoint.
                key = min(pending, key=lambda k: 0 if k.startswith("state:") else 1)
                payload = pending.pop(key)
                await self.deliver(role, ws, payload, True)
                await asyncio.sleep(0)
        finally:
            if self.snapshot_tasks.get(role) is asyncio.current_task():
                self.snapshot_tasks.pop(role, None)

    async def stop_snapshots(self, role: str) -> None:
        self.snapshot_pending.pop(role, None)
        task = self.snapshot_tasks.pop(role, None)
        if task is not None:
            task.cancel()
            await asyncio.gather(task, return_exceptions=True)

    @staticmethod
    def sample_stamp(data: dict) -> int:
        value = data.get("sample_ms")
        return int(value) if number(value, 0, 1e15) and int(value)==value else -1

    async def send_to(self, role: str, data: dict) -> None:
        ws = self.peers.get(role)
        if ws is not None:
            await self.deliver(role, ws, compact_json(data))

    def record_board_entries(self, role: str) -> list:
        # Competition data is public to the co-op partner; private save fields,
        # economy, keys and progression internals never leave the host.
        other = "guest" if role == "host" else "host"
        label = "Друг" if other == "guest" else "Хозяин"
        try:
            profiles = self.profiles(other)
        except (OSError, ValueError):
            profiles = []
        entries = []
        for slot, saved in enumerate(profiles):
            if not valid_save(saved):
                continue
            entries.append({
                "name": f"{label} · слот {slot+1}",
                "records": saved.get("records", {}),
                "mass": body_mass_from_growth(saved.get("growth", [])),
                "human": True,
            })
        return entries

    async def send_record_board(self, role: str) -> None:
        self.record_board_revision += 1
        await self.send_to(role, {
            "type": "record_board",
            "revision": self.record_board_revision,
            "entries": self.record_board_entries(role),
        })

    def npc_packet(self) -> dict:
        return {"type": "npc_roster", "owner": self.npc_owner,
                "profiles": self.npc_profiles, "states": self.npc_states,
                "epoch": self.npc_epoch, "sequence": self.npc_sequence, "sample_ms":self.npc_sample_ms,
                "checkpoint": self.npc_checkpoint, "stations": self.npc_stations, "racks":self.rack_stacks,
                "rack_revision":self.rack_revision}

    def weather_hour(self, now: float | None = None) -> float:
        if self.weather_time_mode:
            return WEATHER_TIME_HOURS[self.weather_time_mode]
        now = time.monotonic() if now is None else now
        return (self.weather_hour_anchor + max(0.0, now - self.weather_clock_anchor) / WEATHER_SECONDS_PER_HOUR) % 24.0

    def weather_state(self) -> dict:
        now = time.monotonic()
        return {"mode": self.weather, "revision": self.weather_revision,
                "time_mode": self.weather_time_mode, "hour": self.weather_hour(now), "sample": now}

    async def change_weather(self, role: str, data: dict) -> None:
        # Either athlete can change the common environment. Only the server
        # advances the clock; clients cannot submit arbitrary hours.
        mode = data.get("mode", self.weather)
        time_mode = data.get("time_mode", self.weather_time_mode)
        valid = (role in self.npc_members and ("mode" in data or "time_mode" in data)
                 and number(mode, 0, 2) and int(mode) == mode
                 and number(time_mode, 0, 4) and int(time_mode) == time_mode)
        if not valid or (mode == self.weather and time_mode == self.weather_time_mode):
            await self.send_to(role, {"type": "weather", **self.weather_state()})
            return
        now = time.monotonic()
        current_hour = self.weather_hour(now)
        self.weather = int(mode)
        self.weather_time_mode = int(time_mode)
        self.weather_hour_anchor = WEATHER_TIME_HOURS[self.weather_time_mode] if self.weather_time_mode else current_hour
        self.weather_clock_anchor = now
        self.weather_revision += 1
        try:
            self.save_npcs()
        except OSError as exc:
            print("Weather checkpoint save failed:", exc, flush=True)
        await self.broadcast({"type": "weather", **self.weather_state()})

    def save_npcs(self) -> None:
        if valid_npcs(self.npc_profiles, True):
            atomic_json(self.data / "npc_profiles.json", self.npc_profiles)
            self.npc_saved_at = time.monotonic()
        atomic_json(self.data / "world_sync.json", {"weather":self.weather,"weather_time_mode":self.weather_time_mode,
            "meet_clock":self.meet_time(),"meet_key":self.meet_key,"weather_hour":self.weather_hour(),"profiles":self.npc_profiles,
            "states":self.npc_states,"checkpoint":self.npc_checkpoint,"stations":self.npc_stations,"racks":self.rack_stacks})

    def set_rack(self, row: int, plates: list) -> None:
        if self.rack_stacks[row] != plates:
            self.rack_stacks[row] = plates.copy()
            self.rack_revision += 1

    def forget_player(self, role: str) -> dict:
        self.player_last_state.pop(role, None)
        self.player_sample_ms.pop(role, None)
        self.states.pop(role, None)
        self.outfits.pop(role, None)
        self.player_plates.pop(role, None)
        self.player_stations.pop(role, None)
        self.player_motion.pop(role, None)
        self.player_revision[role] += 1
        return {"type":"left", "role":role, "revision":self.player_revision[role]}

    async def expire_player_states(self, active_role: str, now: float) -> None:
        for role, seen in list(self.player_last_state.items()):
            # Recheck after a prior broadcast yielded to another socket.
            if role == active_role or now-self.player_last_state.get(role, now) < PLAYER_LEASE_SECONDS:
                continue
            await self.broadcast(self.forget_player(role), role)

    async def maintain_world(self, role: str, now: float) -> None:
        await self.expire_player_states("", now)
        if role in self.npc_members and now-self.player_last_state.get(role, -1e9) < PLAYER_LEASE_SECONDS:
            await self.refresh_authority(role, now)

    async def refresh_authority(self, active_role: str, now: float) -> None:
        if active_role not in self.npc_members or not self.npc_owner or active_role == self.npc_owner:
            return
        if now-self.npc_last_update < NPC_LEASE_SECONDS:
            return
        # A live simulator with a congested checkpoint channel gets a bounded
        # grace period, not an immediate world-authority migration.
        if self.npc_owner in self.npc_ack_peers and now-self.npc_alive_at < NPC_ALIVE_WINDOW and now-self.npc_last_update < NPC_CONGESTION_GRACE:
            return
        # The other tab is active but the leader stopped sending valid frames.
        # Preserve its last checkpoint; old epoch packets can never resume it.
        old = self.npc_owner
        self.npc_owner = active_role
        self.npc_epoch += 1
        self.npc_alive_at = -1e9
        self.npc_sequence = 0
        self.npc_sample_ms = -1
        self.npc_last_update = now
        print("NPC authority transferred after timeout:",old,"->",active_role,flush=True)
        await self.broadcast(self.npc_packet())

    def meet_time(self):
        now=time.monotonic()
        if self.peers:
            self.meet_seconds+=max(0.0,now-self.meet_stamp)
        self.meet_stamp=now
        return self.meet_seconds

    def route_meet(self,role,data):
        event,tier,ex,kg,sid=(data.get(k) for k in ("id","tier","exercise","kg","station"))
        pos=self.states.get(role)
        if role not in self.npc_members or not self.npc_owner or role==self.npc_owner or data.get("epoch")!=self.npc_epoch or not pos:
            return None
        clock=self.meet_time()
        if type(event) is not int or event!=1+int(clock//120) or type(tier) is not int or tier not in (0,1,2) or type(sid) is not int or not 0<=sid<len(STATION_TYPES):return None
        expected=6 if event%2==0 else 0
        if type(ex) is not int or ex!=expected or STATION_TYPES[sid]!=ex or not number(kg,0,120) or kg!=((35,70,120)[tier] if ex==6 else 0):return None
        if pos[4]!=0 or math.hypot(pos[0]-15.9,pos[2]-4)>1.65:return None
        return self.npc_owner,{"type":"npc_meet_request","epoch":self.npc_epoch,"id":event,"tier":tier,"exercise":ex,"kg":kg,"station":sid,"role":role}

    def route_population(self, role: str, data: dict):
        """Only the host can tell the current simulator to resize the courtyard."""
        n=data.get("count")
        if role=="host" and role in self.npc_members and self.npc_owner=="guest" and data.get("epoch")==self.npc_epoch and type(n) is int and 1<=n<=NPC_COUNT:
            return self.npc_owner,{"type":"npc_population_request","epoch":self.npc_epoch,"count":n}
        return None

    async def npc_join(self, role: str) -> None:
        self.npc_members.add(role)
        if not self.npc_owner:
            self.npc_owner = role
            self.npc_epoch += 1
            self.npc_alive_at = -1e9
            self.npc_sequence = 0
            self.npc_sample_ms = -1
            self.npc_last_update = time.monotonic()
        await self.broadcast(self.npc_packet())

    async def npc_leave(self, role: str) -> None:
        self.npc_members.discard(role)
        owner_changed = self.npc_owner == role
        if owner_changed:
            try:
                self.save_npcs()
            except OSError as exc:
                print("World checkpoint save failed:",exc,flush=True)
            self.npc_owner = next((r for r in ROLES if r in self.npc_members), "")
            self.npc_epoch += 1
            self.npc_alive_at = -1e9
            self.npc_sequence = 0
            self.npc_sample_ms = -1
            self.npc_last_update = time.monotonic()
        if owner_changed:
            await self.broadcast(self.npc_packet())

    async def socket(self, request: web.Request) -> web.WebSocketResponse:
        ws = web.WebSocketResponse(heartbeat=30, max_msg_size=MAX_WIRE_BYTES, compress=False)
        await ws.prepare(request)
        role = None
        claimed = False
        try:
            first = await asyncio.wait_for(ws.receive(), 8)
            if first.type != WSMsgType.TEXT:
                return ws
            hello = json.loads(first.data)
            if not isinstance(hello, dict):
                return ws
            role = self.role_for(hello.get("key"))
            if not role or hello.get("type") != "hello" or hello.get("protocol") != PROTOCOL:
                await ws.send_json({"type": "error", "message": "Неверная ссылка или версия клиента."})
                return ws
            if role in self.peers:
                await ws.send_json({"type": "error", "message": "Этот профиль уже подключён. Закрой предыдущую вкладку."})
                return ws
            if not self.current or hello.get("build") != self.current:
                message = "Несовместимая ПК-сборка. Используй ту же версию, что хозяин сервера." if self.native_revision else "Обновление игры. Открой исходную ссылку снова."
                await ws.send_json({"type": "error", "message": message})
                return ws
            try:
                profiles = self.profiles(role)
            except (OSError, ValueError):
                await ws.send_json({"type": "error", "message": "Ошибка чтения серверного сохранения. Обратись к хозяину."})
                return ws
            session = hello.get("save_session")
            if session is not None and (not isinstance(session, str) or not re.fullmatch(r"[a-f0-9]{32}", session)):
                await ws.send_json({"type":"error","message":"Неверный идентификатор сессии сохранения."})
                return ws
            if session is None:
                # Legacy clients get ordering for their current socket only.
                session = secrets.token_hex(16)
            if role not in self.save_sessions or self.save_sessions[role][0] != session:
                self.save_sessions[role] = (session, {})
            save_marks = self.save_sessions[role][1]
            self.meet_time()
            self.peers[role] = ws
            if hello.get("compressed_world") is True:
                self.compressed_peers.add(role)
            if hello.get("npc_ack") is True:
                self.npc_ack_peers.add(role)
            if request.transport is not None:
                self.peer_transports[role] = request.transport
            claimed = True
            await ws.send_json({"type": "welcome", "role": role, "saves": profiles, "save_states": self.save_states(role),
                                "players": self.states, "outfits": self.outfits, "player_plates": self.player_plates,
                                "player_stations":self.player_stations,"player_motion":self.player_motion,"player_sample_ms":self.player_sample_ms,
                                "meet_clock":self.meet_time(),"meet_key":self.meet_key,"world_sync":WORLD_SYNC,"heartbeat":True,"compressed_world":True,"npc_ack":role in self.npc_ack_peers,"weather":self.weather,"racks":self.rack_stacks,"count": len(self.peers),
                                "player_revision":self.player_revision,"rack_revision":self.rack_revision,
                                "weather_revision":self.weather_revision,"weather_state":self.weather_state()})
            await self.broadcast({"type": "count", "count": len(self.peers)})
            await self.send_record_board(role)
            other_role = "guest" if role == "host" else "host"
            if other_role in self.peers:
                await self.send_record_board(other_role)
            last_state = 0.0
            last_social = 0.0
            last_duel = 0.0
            last_talk = 0.0
            last_world_error = 0.0
            last_ping = 0.0
            async for msg in ws:
                if msg.type != WSMsgType.TEXT:
                    if msg.type in (WSMsgType.CLOSE, WSMsgType.ERROR):
                        break
                    continue
                data = None
                try:
                    data = json.loads(msg.data)
                    if not isinstance(data, dict):
                        continue
                    if data.get("type") == "npc_zip":
                        if role not in self.compressed_peers or role != self.npc_owner or role not in self.npc_members:
                            continue
                        data = decode_npc_packet(data)
                    kind = data.get("type")
                    # Reject actions queued for a previous authority epoch.
                    # Legacy clients omitted epoch; exact-build native clients stamp it.
                    if kind in ("npc_talk_action","npc_talk_reply","npc_duel_action","npc_duel_reply","npc_social_event","npc_population_request","npc_meet_request") and data.get("epoch", self.npc_epoch) != self.npc_epoch:
                        continue
                    if kind == "ping":
                        now = time.monotonic()
                        if now - last_ping >= 0.5:
                            last_ping = now
                            pong = {"type":"pong","weather_state":self.weather_state()}
                            echo = data.get("echo_ms")
                            if number(echo, 0, 1e15) and int(echo) == echo:
                                pong["echo_ms"] = int(echo)
                            await ws.send_json(pong)
                            await self.maintain_world(role, now)
                    elif kind == "npc_alive":
                        if role in self.npc_ack_peers and role == self.npc_owner and role in self.npc_members and data.get("epoch")==self.npc_epoch:
                            self.npc_alive_at = time.monotonic()
                    elif kind == "state":
                        now = time.monotonic()
                        if now - last_state < 0.035:
                            continue
                        state = clean_state(data.get("state"))
                        if state is not None:
                            last_state = now
                            self.player_last_state[role] = now
                            await self.expire_player_states(role,now)
                            await self.refresh_authority(role,now)
                            station = station_for(state,data.get("station"))
                            prior_station = self.player_stations.get(role,-1)
                            contest=self.npc_checkpoint[0].get("duel_state",{}) if len(self.npc_checkpoint)==NPC_COUNT else {}
                            reserved=contest.get("phase") in ("ready","player") and contest.get("station")==station and contest.get("role")!=role
                            if station >= 0 and (reserved or station in (sid for other,sid in self.player_stations.items() if other != role) or (station != self.player_stations.get(role,-1) and station in self.npc_stations)):
                                # A rejected switch must release the previous apparatus.
                                if self.player_stations.get(role,-1)>=0 and self.player_stations[role]!=station:
                                    await self.broadcast(self.forget_player(role), role)
                                await ws.send_json({"type":"station_denied","station":station})
                                continue
                            self.player_stations[role] = station
                            self.player_motion[role] = clean_motion(data.get("motion"))
                            self.states[role] = state
                            plates = clean_plates(data.get("plates"), state[9], int(state[5])) if state[4] == 1 else None
                            if plates is None:
                                self.player_plates.pop(role, None)
                            else:
                                self.player_plates[role] = plates
                                if station in (2,5,8):
                                    self.set_rack(station//3, plates)
                            self.outfits[role] = clean_outfit(data.get("outfit"))
                            self.player_revision[role] += 1
                            self.player_sample_ms[role] = self.sample_stamp(data)
                            packet = {"type": "state", "role": role, "sample_ms":self.player_sample_ms[role], "revision":self.player_revision[role], "rack_revision":self.rack_revision, "state": state, "plates": plates, "outfit": self.outfits[role], "station":station,"motion":self.player_motion[role],"racks":self.rack_stacks}
                            if prior_station == station:
                                self.queue_snapshot(packet, skip=role)
                            else:
                                await self.broadcast(packet, skip=role)
                    elif kind == "record_board":
                        await self.send_record_board(role)
                    elif kind == "npc_duel_action" and role in self.npc_members and role != self.npc_owner:
                        action=data.get("action")
                        now=time.monotonic()
                        state=self.states.get(role)
                        packet={"type":"npc_duel_action","epoch":self.npc_epoch,"role":role,"action":action,"pos":state[:3] if state else []}
                        valid=False
                        if action=="request":
                            ident,ex,kg=data.get("id"),data.get("ex"),data.get("kg")
                            valid=type(ident) is int and 0<=ident<NPC_COUNT and type(ex) is int and ex in (0,4,6) and number(kg,0,300) and type(data.get("shared",False)) is bool and state is not None
                            packet.update(id=ident,ex=ex,kg=kg,shared=data.get("shared",False))
                        elif action=="begin":
                            station=data.get("station")
                            valid=type(station) is int and 0<=station<len(STATION_TYPES) and state is not None
                            packet["station"]=station
                        elif action=="submit":
                            ex,kg,grip,reps,hold=(data.get(k) for k in ("ex","kg","grip","reps","hold"))
                            valid=type(ex) is int and ex in (0,4,6) and number(kg,0,300) and type(grip) is int and 0<=grip<=2 and type(reps) is int and 0<=reps<=100000 and number(hold,0,100000)
                            packet.update(ex=ex,kg=kg,grip=grip,reps=reps,hold=hold)
                        elif action in ("cancel","dismiss"):
                            valid=True
                        if valid and (action!="request" or now-last_duel>=0.5):
                            last_duel=now
                            leader=self.peers.get(self.npc_owner)
                            if leader and not leader.closed:
                                await self.send_to(self.npc_owner, packet)
                    elif kind == "npc_duel_reply" and role == self.npc_owner:
                        recipient=data.get("recipient")
                        error=data.get("error")
                        duel=data.get("duel")
                        if recipient in self.npc_members and recipient!=role and isinstance(error,str) and len(error)<=240 and isinstance(duel,dict) and len(json.dumps(duel))<2000:
                            peer=self.peers.get(recipient)
                            if peer and not peer.closed:
                                await self.send_to(recipient, {"type":"npc_duel_reply","epoch":self.npc_epoch,"error":error,"duel":duel})
                    elif kind == "npc_meet_request":
                        routed=self.route_meet(role,data)
                        if routed:await self.send_to(*routed)
                    elif kind == "npc_population_request":
                        routed=self.route_population(role,data)
                        if routed:await self.send_to(*routed)
                    elif kind == "npc_talk_action" and role in self.npc_members and role != self.npc_owner:
                        action,ident=data.get("action"),data.get("id")
                        now=time.monotonic()
                        state=self.states.get(role)
                        if (action in ("begin","keep","end") and type(ident) is int and 0<=ident<NPC_COUNT
                                and state is not None
                                and (action in ("keep","end") or now-last_talk>=0.25)):
                            if action=="begin":
                                last_talk=now
                            leader=self.peers.get(self.npc_owner)
                            if leader and not leader.closed:
                                await self.send_to(self.npc_owner, {"type":"npc_talk_action","epoch":self.npc_epoch,"role":role,"action":action,"id":ident,"pos":state[:3]})
                    elif kind == "npc_talk_reply" and role == self.npc_owner:
                        recipient,ident,error=data.get("recipient"),data.get("id"),data.get("error")
                        if recipient in self.npc_members and recipient!=role and type(ident) is int and 0<=ident<NPC_COUNT and isinstance(error,str) and len(error)<=240:
                            target=self.peers.get(recipient)
                            if target and not target.closed:
                                await self.send_to(recipient, {"type":"npc_talk_reply","epoch":self.npc_epoch,"id":ident,"error":error})
                    elif kind == "npc_social_event" and role in self.npc_members:
                        event_kind=data.get("kind")
                        state=self.states.get(role)
                        fields=[data.get(k) for k in ("id","ex","kg","grip","value")]
                        now=time.monotonic()
                        if now-last_social>=0.5 and event_kind in ("hello","record","fall","collision") and state and all(number(v,lo,hi) for v,(lo,hi) in zip(fields,((-1,NPC_COUNT-1),(0,EXERCISE_COUNT-1),(0,300),(0,2),(0,1e7)))) and all(int(fields[i])==fields[i] for i in (0,1,3)):
                            last_social=now
                            leader=self.peers.get(self.npc_owner)
                            if leader and not leader.closed:
                                await self.send_to(self.npc_owner, {"type":"npc_social_event","epoch":self.npc_epoch,"role":role,"kind":event_kind,"pos":state[:3],**dict(zip(("id","ex","kg","grip","value"),fields))})
                    elif kind == "npc_join":
                        await self.npc_join(role)
                    elif kind == "npc_update" and role == self.npc_owner and role in self.npc_members:
                        profiles, states = data.get("profiles"), data.get("states")
                        checkpoint = data.get("checkpoint")
                        seq = data.get("sequence")
                        if data.get("epoch") != self.npc_epoch or not number(seq,1,1e12) or int(seq)!=seq or seq<=self.npc_sequence:
                            continue
                        profiles_ok = valid_npcs(profiles)
                        states_ok = isinstance(states,list) and len(states)==NPC_COUNT and all(clean_state(s) is not None for s in states)
                        checkpoint_ok = valid_checkpoint(checkpoint)
                        if profiles_ok and states_ok and checkpoint_ok:
                            self.npc_profiles, self.npc_states = profiles, states
                            self.npc_checkpoint = checkpoint
                            self.npc_sequence = int(seq)
                            self.npc_sample_ms = self.sample_stamp(data)
                            self.npc_last_update = time.monotonic()
                            self.npc_stations = sorted({int(a["station"]) for a in checkpoint if number(a["station"],0,len(STATION_TYPES)-1) and a["phase"] in ("mount","train","exit","failed","fall")})
                            for a,state in zip(checkpoint,states):
                                sid=int(a["station"])
                                if sid in (2,5,8) and sid in self.npc_stations and sid not in self.player_stations.values() and int(state[5])==6:
                                    self.set_rack(sid//3, plates_for(state[9]))
                            if time.monotonic() - self.npc_saved_at >= 5.0:
                                try:
                                    self.save_npcs()
                                except OSError as exc:
                                    # Storage failure must not stop live world delivery.
                                    self.npc_saved_at = time.monotonic()
                                    print("World checkpoint save failed:", exc, flush=True)
                            # The simulator already has the full world locally. Echo only
                            # an acknowledgement and authoritative equipment revisions.
                            if role in self.npc_ack_peers:
                                self.queue_snapshot(self.npc_packet(), skip=role)
                                self.queue_snapshot({"type":"npc_ack","epoch":self.npc_epoch,"sequence":self.npc_sequence,"rack_revision":self.rack_revision,"racks":self.rack_stacks}, skip="guest" if role=="host" else "host")
                            else:
                                self.queue_snapshot(self.npc_packet())
                        elif time.monotonic()-last_world_error>=5.0:
                            last_world_error=time.monotonic()
                            parts = ", ".join(label for label, ok in (("profiles", profiles_ok), ("states", states_ok), ("checkpoint", checkpoint_ok)) if not ok)
                            print("Rejected NPC snapshot:", role, "epoch", self.npc_epoch, "fields", parts, flush=True)
                            await ws.send_json({"type":"world_error","message":"Сервер отклонил состояние NPC: "+parts+". Проверь версии игры и сервера."})
                    elif kind == "weather":
                        await self.change_weather(role, data)
                    elif kind == "leave_world":
                        left = self.forget_player(role)
                        await self.npc_leave(role)
                        await self.broadcast(left, role)
                    elif kind in ("save", "delete"):
                        slot = data.get("slot")
                        if type(slot) is not int or not 0 <= slot < SAVE_SLOT_COUNT:
                            await ws.send_json({"type":"save_error","op":data.get("op"),"slot":slot,"message":"Неверный слот."})
                            continue
                        op = data.get("op")
                        if op is not None and (type(op) is not int or not 1 <= op <= 2**53-1):
                            await ws.send_json({"type":"save_error","op":op,"slot":slot,"message":"Неверный номер операции."})
                            continue
                        if op is not None and op <= save_marks.get(slot, 0):
                            # A later full-slot write/delete already supersedes this one.
                            # Acknowledge without touching either primary or backup.
                            await ws.send_json({"type":"saved","slot":slot,"op":op})
                            continue
                        path = self.profile_path(role, slot)
                        state = self.save_state(role,slot)
                        try:
                            current = None if state["deleted"] else read_profile(path)
                        except (OSError,ValueError):
                            current = None
                        if kind == "save":
                            snapshot = data.get("data")
                            if len(msg.data.encode("utf-8")) > MAX_SAVE_BYTES or not valid_save(snapshot):
                                print("Rejected save:", role, "slot", slot, "bytes", len(msg.data.encode("utf-8")), flush=True)
                                await ws.send_json({"type": "save_error", "op":data.get("op"),"slot":slot,"save_state":state,"save":current,"message": "Сейв отклонён сервером: неверные данные или размер."})
                                continue
                            requested = snapshot.get("_coop_revision")
                            if requested is not None and (type(requested) is not int or not 0 <= requested <= 2**53-1):
                                await ws.send_json({"type":"save_error","op":op,"slot":slot,"save_state":state,"save":current,"message":"Неверная версия локального сохранения."})
                                continue
                            if same_profile(current,snapshot) and not state["deleted"]:
                                revision = state["revision"]
                            else:
                                if requested is not None and requested <= state["revision"]:
                                    await ws.send_json({"type":"save_error","op":op,"slot":slot,"save_state":state,"save":current,"message":"На сервере уже есть более новая версия. Локальная копия оставлена на этом компьютере."})
                                    continue
                                revision = requested if requested is not None else state["revision"]+1
                                if path.exists() and current is None:
                                    damaged=path.with_name(f"{path.stem}.corrupt-{time.time_ns()}.json")
                                    shutil.copy2(path,damaged)
                                await asyncio.to_thread(write_profile, path, snapshot)
                                await asyncio.to_thread(self.write_save_state, role, slot, revision, False)
                        else:
                            requested = data.get("revision")
                            if requested is not None and (type(requested) is not int or not 0 <= requested <= 2**53-1):
                                await ws.send_json({"type":"save_error","op":op,"slot":slot,"save_state":state,"save":current,"message":"Неверная версия удаления."})
                                continue
                            revision = requested if requested is not None else state["revision"]+1
                            if revision < state["revision"] or (revision == state["revision"] and not state["deleted"]):
                                await ws.send_json({"type":"save_error","op":op,"slot":slot,"save_state":state,"save":current,"message":"На сервере уже есть более новая версия. Локальная копия оставлена на этом компьютере."})
                                continue
                            if revision > state["revision"]:
                                await asyncio.to_thread(self.write_save_state, role, slot, revision, True)
                            # Tombstone is durable before removing both profile copies.
                            path.with_suffix(".json.bak").unlink(missing_ok=True)
                            path.unlink(missing_ok=True)
                            path.with_suffix(".json.tmp").unlink(missing_ok=True)
                        if op is not None:
                            save_marks[slot] = op
                        await ws.send_json({"type": "saved", "slot": slot, "op": op, "revision":revision, "deleted":kind=="delete"})
                        other_role = "guest" if role == "host" else "host"
                        if other_role in self.peers:
                            await self.send_record_board(other_role)
                except (ValueError, TypeError, OSError, OverflowError) as exc:
                    print("Rejected message:",role,type(exc).__name__,flush=True)
                    if isinstance(data,dict) and data.get("type") in ("save","delete"):
                        await ws.send_json({"type":"save_error","op":data.get("op"),"slot":data.get("slot"),"message":"Сервер не смог записать сохранение."})
        except (asyncio.TimeoutError, ValueError, ConnectionError):
            pass
        finally:
            if claimed and self.peers.get(role) is ws:
                await self.stop_snapshots(role)
                self.compressed_peers.discard(role)
                self.npc_ack_peers.discard(role)
                # Reserve the role until its old socket has released all leases.
                left = self.forget_player(role)
                try:
                    await self.npc_leave(role)
                    await self.broadcast(left, role)
                finally:
                    self.peers.pop(role, None)
                    self.peer_transports.pop(role, None)
                await self.broadcast({"type": "count", "count": len(self.peers)})
            await ws.close()
        return ws

    async def home(self, request: web.Request) -> web.StreamResponse:
        self.last_http = time.monotonic()
        if self.native_revision:
            return web.Response(text="DVOR PC server. Open the private link inside the Windows game, not a browser.", headers={"Cache-Control": "no-store"})
        if not self.current:
            return web.Response(text="Web build is not ready. Ask the host to check the console.", status=503)
        # Browsers preserve the invitation fragment when redirect has none.
        raise web.HTTPFound(f"/build/{self.current}/index.html", headers={"Cache-Control": "no-store"})

    async def asset(self, request: web.Request) -> web.StreamResponse:
        version, name = request.match_info["version"], request.match_info["name"]
        if not SHA.fullmatch(version) or not ASSET.fullmatch(name) or name in (".", ".."):
            raise web.HTTPNotFound()
        path = self.builds / version / name
        if not path.is_file() or path.is_symlink():
            raise web.HTTPNotFound()
        self.last_http = time.monotonic()
        return web.FileResponse(path, headers={"Cache-Control": "public, max-age=31536000, immutable"})

    async def command(self, *args: str) -> str:
        proc = await asyncio.create_subprocess_exec(*args, stdout=asyncio.subprocess.PIPE,
                                                     stderr=asyncio.subprocess.PIPE)
        try:
            stdout, stderr = await asyncio.wait_for(proc.communicate(), 180)
        except asyncio.TimeoutError:
            proc.kill()
            await proc.wait()
            raise RuntimeError("GitHub download timed out")
        if proc.returncode:
            raise RuntimeError(stderr.decode(errors="replace").strip())
        return stdout.decode(errors="replace")

    async def update(self, repo: str) -> None:
        raw = await self.command("gh", "run", "list", "--repo", repo, "--workflow", "web-build.yml",
                                 "--branch", "main", "--status", "success", "--limit", "1",
                                 "--json", "databaseId,headSha")
        runs = json.loads(raw)
        if not runs:
            return
        sha = runs[0]["headSha"]
        if not SHA.fullmatch(sha) or sha == self.current:
            return
        if not self.build_ok(sha):
            temp = self.builds / (sha + ".partial")
            shutil.rmtree(temp, ignore_errors=True)
            temp.mkdir()
            await self.command("gh", "run", "download", str(runs[0]["databaseId"]), "--repo", repo,
                               "--name", "workout-web", "--dir", str(temp))
            if (temp / VERSION_FILE).read_text().strip() != sha or not all(
                (temp / n).is_file() for n in ("index.html", "index.js", "index.wasm", "index.pck")
            ):
                raise RuntimeError("Incomplete web artifact")
            shutil.rmtree(self.builds / sha, ignore_errors=True)
            temp.rename(self.builds / sha)
        if not self.build_compatible(sha):
            raise RuntimeError("New browser build requires updated online/host.py; keeping current compatible build")
        if self.peers or time.monotonic() - self.last_http < 15:
            return
        pointer = self.builds / "current.txt"
        tmp = pointer.with_suffix(".tmp")
        tmp.write_text(sha)
        os.replace(tmp, pointer)
        self.current = sha
        print("Web game updated:", sha[:12], flush=True)

    async def updater(self, repo: str) -> None:
        while True:
            try:
                await self.update(repo)
            except Exception as exc:
                print("Update unavailable; keeping current build:", exc, flush=True)
            await asyncio.sleep(60)

    def app(self) -> web.Application:
        app = web.Application(client_max_size=128_000)
        app.router.add_get("/", self.home)
        app.router.add_get("/ws", self.socket)
        app.router.add_get("/build/{version}/{name}", self.asset)
        return app


async def run(args: argparse.Namespace) -> None:
    native_revision = ""
    if args.native_version_file:
        try:
            native_revision = Path(args.native_version_file).read_text(encoding="utf-8").strip()
        except OSError as exc:
            raise SystemExit(f"Cannot read native version.txt: {exc}")
        if not SHA.fullmatch(native_revision):
            raise SystemExit("Invalid native version.txt; use the file from the Windows artifact.")
    world = World(Path(args.data).resolve(), Path(args.builds).resolve(), native_revision)
    runner = web.AppRunner(world.app(), access_log=None)
    await runner.setup()
    try:
        # Binding first ensures only one local server owns this port.
        await web.TCPSite(runner, "127.0.0.1", args.port).start()
    except OSError:
        await runner.cleanup()
        raise SystemExit("Port already occupied: a server may already be running.")
    local = f"http://127.0.0.1:{args.port}"
    print(f"HOST: {local}/#key={world.keys['host']}", flush=True)
    print("Keep this window open. Only share the GUEST link.", flush=True)
    if native_revision:
        print(f"Native PC mode: {native_revision}. Browser updater disabled.", flush=True)
    update = None if native_revision else asyncio.create_task(world.updater(args.repo))
    tunnel = None
    try:
        if not args.local_only and shutil.which("cloudflared"):
            tunnel = await asyncio.create_subprocess_exec("cloudflared", "tunnel", "--url", local,
                stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT)
            async def tunnel_output():
                async for line in tunnel.stdout:
                    text = line.decode(errors="replace").strip()
                    url = re.search(r"https://[a-z0-9-]+\.trycloudflare\.com", text)
                    if url:
                        print(f"GUEST: {url.group(0)}/#key={world.keys['guest']}", flush=True)
            asyncio.create_task(tunnel_output())
        else:
            print("Local only. Install cloudflared for a free external link.", flush=True)
        await asyncio.Event().wait()
    finally:
        if update is not None:
            update.cancel()
            with contextlib.suppress(asyncio.CancelledError):
                await update
        if tunnel and tunnel.returncode is None:
            tunnel.terminate()
            await tunnel.wait()
        await runner.cleanup()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--repo", default="mirsh1b/gymmmmm666")
    parser.add_argument("--data", default=str(ROOT / "data"))
    parser.add_argument("--builds", default=str(ROOT / "builds"))
    parser.add_argument("--local-only", action="store_true")
    parser.add_argument("--native-version-file", help="Path to version.txt bundled with the Windows build. Pin clients to this exact revision without downloading a browser build.")
    try:
        asyncio.run(run(parser.parse_args()))
    except KeyboardInterrupt:
        pass
