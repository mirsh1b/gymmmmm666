extends RefCounted
## Pure v1 set-sport cards and exact ranking. No live controller or rewards.
const PlateLoad = preload("res://plate_load.gd")
const VERSION := 1
const EXERCISES := [0, 3, 5, 6, 9, 22]
const REST_MS := 8000
const READY_MS := 90000
const START_GRACE_MS := 2000
const ACTIVE_MS := 180000
const EXIT_MS := 10000
const MAX_LCM := 167961600000000
const MAX_CLOCK := 8000000000000000
const CARD_KEYS := ["v","mode","rows","sets_required","rest_ms","ready_ms","start_grace_ms","active_ms","exit_ms"]
const ROW_KEYS := ["ex","kg2","grip","kind","target","sets"]

static func integer(v: Variant, lo: int, hi: int) -> bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v) == floorf(float(v)) and float(v) >= float(lo) and float(v) <= float(hi)

static func exact_keys(raw: Dictionary, keys: Array) -> bool:
	if raw.size() != keys.size(): return false
	for key in keys:
		if not raw.has(key): return false
	return true

static func hold(ex: int) -> bool:
	return ex in [3, 9]

static func legal_load(ex: int, kg2: int) -> bool:
	if ex not in EXERCISES: return false
	if ex not in [6, 22]: return kg2 == 0
	if ex == 6 and kg2 not in [70,140,240]: return false
	if ex == 22 and kg2 not in [40,80,120]: return false
	var kg: float = float(kg2) * 0.5
	return PlateLoad.representable(kg) and PlateLoad.matches(PlateLoad.for_weight(kg),kg)

static func clean_card(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not exact_keys(raw,CARD_KEYS): return {}
	if not integer(raw.v,VERSION,VERSION) or raw.mode not in ["volume","mixed"]: return {}
	for pair in [["rest_ms",REST_MS],["ready_ms",READY_MS],["start_grace_ms",START_GRACE_MS],["active_ms",ACTIVE_MS],["exit_ms",EXIT_MS]]:
		if not integer(raw.get(pair[0]),int(pair[1]),int(pair[1])): return {}
	if not raw.rows is Array: return {}
	var mode: String = raw.mode
	if mode == "volume" and raw.rows.size() != 1: return {}
	if mode == "mixed" and raw.rows.size() not in [2,3]: return {}
	var rows: Array = []
	var seen: Array = []
	var total := 0
	for row in raw.rows:
		if not row is Dictionary or not exact_keys(row,ROW_KEYS): return {}
		if not integer(row.ex,0,33) or int(row.ex) not in EXERCISES or int(row.ex) in seen: return {}
		if not integer(row.kg2,0,1050) or not legal_load(int(row.ex),int(row.kg2)): return {}
		if not integer(row.grip,0,0) or row.kind != ("hold2" if hold(int(row.ex)) else "reps"): return {}
		if not integer(row.target,1,60) or not integer(row.sets,1,3): return {}
		if mode == "volume" and int(row.sets) != 3: return {}
		total += int(row.sets)
		if total > 8: return {}
		seen.append(int(row.ex))
		rows.append({"ex":int(row.ex),"kg2":int(row.kg2),"grip":0,"kind":str(row.kind),"target":int(row.target),"sets":int(row.sets)})
	if not integer(raw.sets_required,total,total): return {}
	return {"v":VERSION,"mode":mode,"rows":rows,"sets_required":total,"rest_ms":REST_MS,"ready_ms":READY_MS,"start_grace_ms":START_GRACE_MS,"active_ms":ACTIVE_MS,"exit_ms":EXIT_MS}

static func card_hash(raw: Variant) -> String:
	var c := clean_card(raw)
	if c.is_empty(): return ""
	var rows: Array = []
	for r in c.rows: rows.append([r.ex,r.kg2,r.grip,r.kind,r.target,r.sets])
	return JSON.stringify([VERSION,c.mode,c.sets_required,REST_MS,READY_MS,START_GRACE_MS,ACTIVE_MS,EXIT_MS,rows]).sha256_text()

static func flatten(raw: Variant) -> Array:
	var c := clean_card(raw)
	if c.is_empty(): return []
	var out: Array = []
	for ri in range(c.rows.size()):
		var r: Dictionary = c.rows[ri]
		for si in range(int(r.sets)):
			out.append({"row":ri,"set":si,"ordinal":out.size(),"ex":r.ex,"kg2":r.kg2,"grip":r.grip,"kind":r.kind,"target":r.target})
	return out

static func gcd(a: int, b: int) -> int:
	while b != 0:
		var r := a % b
		a = b
		b = r
	return a

static func denominator(raw: Variant) -> int:
	var steps := flatten(raw)
	if steps.is_empty(): return 0
	var d := 1
	for spec in steps:
		var target: int = spec.target
		@warning_ignore("integer_division")
		var reduced: int = d / gcd(d,target)
		if reduced > MAX_LCM: return 0
		# d <= 60^8, target <= 60; even the intermediate product is below int64.
		d = reduced * target
		if d > MAX_LCM: return 0
	return d

static func score_key(raw: Variant, units: Array) -> Array:
	var c := clean_card(raw)
	var steps := flatten(c)
	if c.is_empty() or units.size() != steps.size(): return []
	var d := denominator(c)
	if d <= 0: return []
	var completed := 0
	var score := 0
	for i in range(steps.size()):
		var target: int = steps[i].target
		if not integer(units[i],0,target): return []
		var n: int = int(units[i])
		if n == target: completed += 1
		if c.mode == "volume":
			score += n
		else:
			@warning_ignore("integer_division")
			var scale: int = d / target
			score += n * scale
	return [score,0] if c.mode == "volume" else [completed,score]

static func better(a: Array, b: Array) -> bool:
	return int(a[0]) > int(b[0]) or (int(a[0]) == int(b[0]) and int(a[1]) > int(b[1]))

static func rank(raw: Variant, completed: Array) -> Array:
	# Adapter supplies only fully settled non-DNF participants. Never synthesize rows.
	if completed.size() < 2 or completed.size() > 3: return []
	var rows: Array = []
	var seen: Array = []
	for r in completed:
		if not r is Dictionary or not integer(r.get("pid"),-1,29) or int(r.pid) in seen or not r.get("units") is Array: return []
		var key := score_key(raw,r.units)
		if key.is_empty(): return []
		var pid: int = int(r.pid)
		seen.append(pid)
		var index := rows.size()
		while index > 0 and (better(key,rows[index-1].key) or (key == rows[index-1].key and pid < int(rows[index-1].pid))):
			index -= 1
		rows.insert(index,{"pid":pid,"key":key,"place":0})
	for i in range(rows.size()):
		rows[i].place = rows[i-1].place if i > 0 and rows[i].key == rows[i-1].key else i+1
	return rows
