extends RefCounted
## Local career tournament cards. Only exercises with actual player and NPC
## controllers plus at least two apparatus stations enter this first format.
const Progress=preload("res://progression.gd")
const POOLS=[[0,5,6,9],[0,5,6,9,3,17],[0,5,6,9,3,2,18]]
const TITLES={0:"Подтягивания",2:"Выход на две силой",3:"Уголок в висе",5:"Брусья",6:"Жим лёжа",9:"Вис",17:"Выход через одну",18:"Выход с раскачкой",21:"Подтягивания в переднем висе"}
const BENCH=[35.0,70.0,120.0]
const ROUND_COUNT=3
const MAX_EVENT=333333332
const WAIT_SECONDS=90.0
const ROUND_SECONDS=120.0
const MAX_SCORE=10000.0

static func integer(v:Variant,lo:int,hi:int)->bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)==floorf(float(v)) and float(v)>=lo and float(v)<=hi
static func is_hold(ex:int)->bool:return ex in [3,9]
static func kg(tier:int,ex:int)->float:return float(BENCH[tier]) if ex==6 and tier>=0 and tier<3 else 0.0
static func threshold(tier:int,ex:int)->int:
	if tier==0:return 0
	match ex:
		0:return 10 if tier==1 else 22
		5:return 10 if tier==1 else 20
		6:return 5
		9:return 15 if tier==1 else 30
		3:return 5 if tier==1 else 12
		17:return 1
		2:return 4
		18:return 3
		21:return 2
	return 100000

static func card(tier:int,ex:int)->Dictionary:
	return {"exercise":ex,"name":str(TITLES.get(ex,"")),"kg":kg(tier,ex),"format":"hold" if is_hold(ex) else "reps","units":"с" if is_hold(ex) else "повт.","required":threshold(tier,ex)}

static func cards(seed_key:String,event_id:int,tier:int)->Array:
	if tier<0 or tier>=POOLS.size() or event_id<1:return []
	var pool:Array=POOLS[tier].duplicate()
	# Independent deterministic stream: never use the live movement/NPC RNG.
	var rng:=RandomNumberGenerator.new()
	rng.seed=(seed_key+":"+str(event_id)+":"+str(tier)+":series1").sha256_text().substr(0,8).hex_to_int()
	for i in range(pool.size()-1,0,-1):
		var j:=rng.randi_range(0,i);var temp:Variant=pool[i];pool[i]=pool[j];pool[j]=temp
	var out:Array=[]
	for i in range(ROUND_COUNT):out.append(card(tier,int(pool[i])))
	return out

static func valid_card(raw:Variant,tier:int)->bool:
	return tier>=0 and tier<3 and raw is Dictionary and integer(raw.get("exercise"),0,21) and int(raw.exercise) in POOLS[tier] and (raw.get("kg") is int or raw.get("kg") is float) and float(raw.kg)==kg(tier,int(raw.exercise)) and raw.get("format","")==("hold" if is_hold(int(raw.exercise)) else "reps")
static func clean_cards(raw:Variant,tier:int)->Array:
	if not raw is Array or raw.size()!=ROUND_COUNT:return []
	var out:Array=[];var seen:Array=[]
	for row in raw:
		if not valid_card(row,tier) or int(row.exercise) in seen:return []
		seen.append(int(row.exercise));out.append(card(tier,int(row.exercise)))
	return out
static func eligible(plan:Array,records:Dictionary)->bool:
	return plan.size()==ROUND_COUNT and plan.all(func(s):return Progress.best(records,int(s.exercise),float(s.kg))>=float(s.required))
static func caption(spec:Dictionary)->String:
	var load:float=float(spec.get("kg",0.))
	return str(spec.get("name",""))+(" · %d кг"%int(load) if load>0 else "")+(" · макс. удержание" if spec.get("format","")=="hold" else " · макс. повторы")
static func requirement(plan:Array)->String:
	if plan.is_empty() or int(plan[0].required)==0:return "Открыто всем"
	var lines:PackedStringArray=[]
	for s in plan:lines.append("%s%s: %d %s"%[s.name," %d кг"%int(s.kg) if float(s.kg)>0 else "",int(s.required),s.units])
	return "Рекорды: "+", ".join(lines)
static func score(ex:int,reps:int,hold:float)->float:
	if is_hold(ex):
		return floorf(clampf(hold,0.0,MAX_SCORE)*10.0+0.00001)/10.0 if is_finite(hold) and hold>=2.0 else 0.0
	return float(clampi(reps,0,int(MAX_SCORE)))
static func heat_id(event_id:int,round_index:int)->int:return event_id*3+round_index+1
