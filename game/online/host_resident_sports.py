"""Optional, bounded checkpoint fields for earned resident sporting events."""
import math

ROLES = {"solo", "host", "guest"}
KINDS = {"contest_result", "shared_workout", "mentored_rookie"}


def bounded(x, low, high, whole=False):
    return type(x) in (int, float) and math.isfinite(x) and low <= x <= high and (not whole or int(x) == x)


def key(s, limit=96):
    return isinstance(s, str) and 0 < len(s) <= limit


def marks(p):
    data = p.get("witnessed_marks", {})
    return isinstance(data, dict) and len(data) <= 48 and all(key(k, 40) and bounded(v, 0, 100000) for k, v in data.items())


def optional(a):
    if "resident_lesson" in a:
        d = a["resident_lesson"]
        if not (isinstance(d, dict) and set(d) == {"role", "ex", "left", "key"} and isinstance(d["role"], str) and d["role"] in ROLES and bounded(d["ex"], 0, 36, True) and bounded(d["left"], 0, 120) and key(d["key"])):
            return False
    if "resident_sport_v1" not in a:
        return True
    b = a["resident_sport_v1"]
    if not isinstance(b, dict) or set(b) != {"seq", "totals", "recent"} or not bounded(b["seq"], 0, 1_000_000_000, True):
        return False
    t, recent = b["totals"], b["recent"]
    allowed = {r + ":" + k for r in ROLES for k in KINDS}
    if not isinstance(t, dict) or not set(t) <= allowed or not all(bounded(v, 0, b["seq"], True) for v in t.values()):
        return False
    if not isinstance(recent, list) or len(recent) > 12:
        return False
    prev = 0
    for e in recent:
        if not isinstance(e, dict) or not isinstance(e.get("role"), str) or e["role"] not in ROLES or not isinstance(e.get("kind"), str) or e["kind"] not in KINDS:
            return False
        if not key(e.get("key")) or not bounded(e.get("id"), 0, 29, True) or not bounded(e.get("exercise"), 0, 36, True) or not bounded(e.get("seq"), prev + 1, b["seq"], True):
            return False
        prev = e["seq"]
        fields = {"seq", "kind", "role", "key", "id", "exercise", "npc_score"}
        if not bounded(e.get("npc_score"), 0, 100000):
            return False
        if e["kind"] != "mentored_rookie":
            fields.add("player_score")
            if not bounded(e.get("player_score"), 0, 100000):
                return False
        if e["kind"] == "contest_result":
            fields.update(("mode", "outcome", "final", "spectator"))
            if not isinstance(e.get("outcome"), str) or e["outcome"] not in ("win", "draw", "loss") or not bounded(e.get("mode"), 0, 99, True) or type(e.get("final")) is not bool or not bounded(e.get("spectator"), -1, 29, True):
                return False
        if set(e) != fields:
            return False
    return True
