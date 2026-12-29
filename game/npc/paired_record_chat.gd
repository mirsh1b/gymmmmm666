extends RefCounted
## Ambient NPC-to-NPC records are read-only and use the exact same conditions.
## Both residents are resting in the existing reserved conversation. During
## its six turns neither can train; no extra per-pair state or RNG is needed.
const Journal=preload("res://journal/record_data.gd")
const Plates=preload("res://plate_load.gd")
const Train=preload("res://npc_training.gd")

static func rows(profile:Dictionary)->Array:
	var records:Variant=profile.get("records")
	if not records is Dictionary or records.size()>1500:return []
	var result:Array=[]
	for row:Dictionary in Journal.record_rows(records):
		var ex:int=row.ex
		var kg:float=row.kg
		var value:float=row.value
		# The journal accepts older legacy keys. An NPC must not speak a
		# nonexistent weight, fractional dynamic rep or too-short hold as a fact.
		if value>1.e7 or (value<2. if Train.is_hold(ex) else value!=floorf(value)):continue
		if ex==6 and not Plates.representable(kg):continue
		if ex<6 and not is_equal_approx(kg/2.5,roundf(kg/2.5)):continue
		if ex>=7 and ex<22 and kg!=0.:continue
		result.append(row)
	return result

static func key(row:Dictionary)->String:
	return "%d:%d:%d"%[int(row.ex),roundi(float(row.kg)*2.),int(row.grip)]

static func common(initiator:Dictionary,partner:Dictionary,chat_count:int)->Dictionary:
	# Journal's canonical rows have a deterministic exercise/grip/load order.
	# chat_count changes only on a newly arrived conversation, not during it.
	# Exact intersection avoids comparing a mixed grip or heavier apparatus.
	var mine:=rows(initiator)
	var theirs:=rows(partner)
	var other:Dictionary={}
	for row:Dictionary in theirs:other[key(row)]=row
	var shared:Array=[]
	for row:Dictionary in mine:
		var id:=key(row)
		if other.has(id):shared.append({"condition":row,"a":float(row.value),"b":float(other[id].value)})
	return shared[posmod(chat_count-1,shared.size())] if not shared.is_empty() else {}

static func kg_text(value:float)->String:
	return String.num(value,1).trim_suffix(".0").replace(".",",")

static func condition_text(row:Dictionary)->String:
	var ex:int=row.ex
	var kg:float=row.kg
	var detail:String
	match ex:
		6,22,23:detail=kg_text(kg)+" кг всего"
		24,25,26:detail="по "+kg_text(kg)+" кг на гантель"
		27:detail="одна гантель "+kg_text(kg)+" кг"
		_:detail="свой вес" if kg==0. else "доп. вес +"+kg_text(kg)+" кг"
	if ex==0:detail+=", "+str(Journal.GRIPS[int(row.grip)]).to_lower()
	return str(Journal.EXERCISES[ex])+" ("+detail+")"

static func result_text(ex:int,value:float)->String:
	if Train.is_hold(ex):return String.num(floorf(value*10.)/10.,1).replace(".",",")+" с"
	return "%d повт."%int(value)

# Empty means the original authored generic line remains the only available
# answer. Inputs are fiction-only resident profiles supplied by world owner.
static func line(turn:int,initiator:Dictionary,partner:Dictionary,chat_count:int,random:float)->String:
	if turn<0 or turn>3:return ""
	var fact:=common(initiator,partner,chat_count)
	if fact.is_empty():return ""
	var ex:int=fact.condition.ex
	var index:=mini(2,int(clampf(random,0.,.99999)*3.))
	match turn:
		0:
			return ["%s. Какой у тебя лучший результат?","%s. Какой у тебя рекорд?","%s. Что у тебя в журнале?"][index]%condition_text(fact.condition)
		1:
			return ["Мой лучший зачтённый результат — %s.","В этих условиях у меня %s.","В моём журнале — %s."][index]%result_text(ex,fact.b)
		2:
			return ["А у меня в тех же условиях — %s.","В тех же записанных условиях у меня — %s.","У меня записано %s в этих же условиях."][index]%result_text(ex,fact.a)
		3:
			return ["Есть ориентир, буду следить за своим прогрессом.","Хорошо знать свою точку отсчёта.","Главное — чистый подход, а не гонка за цифрами."][index]
	return ""
