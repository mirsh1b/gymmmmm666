extends RefCounted
## Variations use the original 34 exercise IDs. Variant 0 is always the legacy form.
## Unlocks and personal bests are checked locally; competition uses the regulation form.
const LABELS := {
	0:["Обычный хват","Узкий прямой хват"],
	1:["Классические","Алмазные","Широкие","С хлопком"],
	4:["Передний вис","Задний вис"],
	5:["Классические","С акцентом на грудь","С акцентом на трицепс","Уголок на брусьях","Статический упор"]
}
const DEMAND := {0:[1.0,1.03],1:[1.0,1.18,1.07,1.42],4:[1.0,1.08],5:[1.0,1.04,1.08,1.17,0.82]}
const LOADS := {
	"0:1":[0.83,0.02,0.22,0.98,0.03,0.24],
	"1:1":[0.02,0.63,0.28,0.02,1.0,0.37], "1:2":[0.02,1.0,0.38,0.02,0.52,0.32],
	"1:3":[0.03,1.0,0.49,0.02,0.88,0.44], "4:1":[0.65,0.47,1.0,0.58,0.22,0.9],
	"5:1":[0.06,1.0,0.51,0.04,0.7,0.32], "5:2":[0.05,0.58,0.37,0.04,1.0,0.32],
	"5:3":[0.09,0.26,0.55,0.04,0.66,1.0], "5:4":[0.08,0.27,0.47,0.04,0.72,0.37]
}

# Six historical force channels are not eight morphology goals. Tiny stabilizing
# costs remain fatigue only; there is no leg payout for an upper-body variant,
# and a forearm score still requires actual measured grip exposure.
static func regional_loads(ex: int, variation: int, regulation: Array) -> Array:
	if variation<=0 or clean(ex,variation)==0 or regulation.size()!=8: return regulation
	var w: Array=workload(ex,variation,[])
	if w.size()!=6: return regulation
	var result: Array=[]
	for index in [1,0,2,5,3,4]:
		var value:=float(w[index])
		result.append(value if value>=0.10 else 0.0)
	result.append(regulation[6])
	result.append(regulation[7])
	return result

static func clean(ex: int, variation: int) -> int:
	return variation if LABELS.has(ex) and variation >= 0 and variation < LABELS[ex].size() else 0

static func name_for(ex: int, variation: int) -> String:
	return LABELS[ex][clean(ex,variation)] if LABELS.has(ex) else ""

static func is_hold(ex: int, variation: int) -> bool:
	return ex == 5 and variation in [3,4]

static func workload(ex: int, variation: int, base: Array) -> Array:
	if variation == 0:
		return base
	return LOADS.get("%d:%d" % [ex,variation],base)

static func multiplier(ex: int, variation: int) -> float:
	return float(DEMAND[ex][clean(ex,variation)]) if variation != 0 and DEMAND.has(ex) else 1.0

static func gate(ex: int, variation: int, mastered: Array) -> String:
	var prereq := -1
	if ex == 1 and variation == 3:
		prereq = 1
	elif ex == 5 and variation == 3:
		prereq = 5
	elif ex == 4 and variation == 1:
		prereq = 4
	if prereq < 0 or (mastered.size() > prereq and bool(mastered[prereq])):
		return ""
	return {1:"Освой 10 чистых отжиманий для хлопка.",4:"Удержи передний вис 3 секунды для заднего виса.",5:"Сделай 5 чистых отжиманий на брусьях для уголка."}[prereq]

# Never relock an athlete with measured progress in an existing skill.
static func advanced_gate(ex: int, mastered: Array, records: Dictionary) -> String:
	if ex not in [4,15,16,20] or mastered.size() <= 20 or bool(mastered[ex]):
		return ""
	var row_prefix := "%d:" % ex
	for key in records:
		var value: Variant = records[key]
		if str(key).begins_with(row_prefix) and (value is int or value is float) and is_finite(float(value)) and float(value)>0.0:
			return ""
	match ex:
		4: return "" if bool(mastered[10]) or bool(mastered[11]) or bool(mastered[12]) or bool(mastered[13]) else "Освой передний вис в группировке, прежде чем выпрямлять ноги."
		15: return "" if bool(mastered[14]) else "Сначала освой горизонт в группировке."
		16: return "" if bool(mastered[1]) and bool(mastered[3]) else "Для стойки освой отжимания и уголок в висе."
		20: return "" if bool(mastered[10]) and bool(mastered[5]) else "Для флажка освой вис в группировке и брусья."
	return ""

# Feed the same muscle emphasis to the visual solver as to game progression.
# Elbow offsets are expressed in the actor's lateral frame and never move the palms.
static func pose_metadata(gait: Dictionary, ex: int, variation: int, clap_turn: float) -> Dictionary:
	gait["technique_effort"] = LOADS["%d:%d" % [ex,variation]]
	var elbow := 0.0
	if ex == 0: elbow = -0.10
	elif ex == 5: elbow = 0.23 if variation == 1 else (-0.10 if variation == 2 else 0.0)
	elif ex == 1:
		elbow = -0.16 if variation == 1 else (0.25 if variation == 2 else 0.0)
		if variation == 1:
			# Palms face the floor; index fingers rotate toward one another under the sternum.
			gait["tool_axes"] = [Vector3(0.56,-0.19,-0.81).normalized(),Vector3(-0.56,-0.19,-0.81).normalized()]
		elif variation == 3 and clap_turn > 0.0:
			gait["tool_palms"] = [Vector3.DOWN.slerp(Vector3.RIGHT,clap_turn),Vector3.DOWN.slerp(Vector3.LEFT,clap_turn)]
	gait["technique_elbow"] = elbow
	return gait

# Canonical records and rankings deliberately never consume this separate namespace.
static func journal_rows(records: Dictionary) -> Dictionary:
	var groups := {}
	for key in records:
		var parts := str(key).split(":")
		if parts.size()!=4 or parts[0]!="variation" or not parts[1].is_valid_int() or not parts[2].is_valid_int() or not parts[3].is_valid_int(): continue
		var ex:=int(parts[1])
		var id:=int(parts[2])
		var half_kg:=int(parts[3])
		var raw: Variant=records[key]
		if id<=0 or clean(ex,id)!=id or half_kg<0 or half_kg>400 or not (raw is int or raw is float) or not is_finite(float(raw)) or float(raw)<=0.0: continue
		if not groups.has(ex): groups[ex]=[]
		groups[ex].append({"id":id,"kg":float(half_kg)*0.5,"value":float(raw)})
	for ex in groups:
		groups[ex].sort_custom(func(a,b):return a.id<b.id if a.id!=b.id else a.kg<b.kg)
	return groups
