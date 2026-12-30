extends RefCounted
## Club qualifications are a read-only projection of the player's best clean sets.
## No claim ledger, clock, payout, save migration or per-frame updates.

const Plates=preload("res://plate_load.gd")
const Iron=preload("res://free_weights.gd")
const LEVELS=["Дебют","База","Универсал","Мастер двора"]
const REQUIRED=[2,3,3,4]
const FAMILIES=["Удержание","Жим","Тяга","Ноги"]
# exercise, family index, short name, minimum kg at each level, minimum
# repetitions/continuous seconds. A family counts once even if both routes pass.
# Array order breaks ties between untried routes with the simpler park option.
const ROUTES=[
	[9,0,"Вис",[0,0,0,0],[2,8,20,45]],
	[1,1,"Отжимания",[0,0,0,0],[3,8,15,30]],
	[0,2,"Подтягивания",[0,0,0,0],[1,3,8,15]],
	[22,3,"Присед",[20,20,40,80],[1,3,5,5]],
	[33,0,"Упор на кольцах",[0,0,0,0],[2,5,10,15]],
	[6,1,"Жим лёжа",[20,30,50,80],[3,5,5,5]],
	[25,2,"Тяга гантелей",[6,12,18,28],[3,5,8,8]],
]
const ROUTE_FOR_EX={9:0,1:1,0:2,22:3,33:4,6:5,25:6}
const ZERO_LABEL="пока без ступени"

static func _unsigned(s:String)->bool:
	return not s.is_empty() and s.length()<=7 and s.is_valid_int() and str(int(s))==s and int(s)>=0

# Validate the actual apparatus, not just the spelling of the record. Don't
# create progress from a weighted pull-up, an impossible stack, a fragment
# of a repetition, a boolean, a fabricated grip or two sets added together.
static func _witness(key:Variant,value:Variant)->Array:
	if not key is String or not (value is int or value is float):return []
	var v:=float(value)
	if not is_finite(v) or v<=0.0 or v>1.e7:return []
	var s:String=key
	if s.length()>16:return []
	var p:=s.split(":",true)
	if p.size()<2 or p.size()>3 or not _unsigned(p[0]) or not _unsigned(p[1]):return []
	var ex:=int(p[0])
	if not ROUTE_FOR_EX.has(ex):return []
	if p.size()==3 and (ex!=0 or not _unsigned(p[2]) or int(p[2])>2):return []
	var kg:=0.5*float(p[1])
	if ex==6 or ex==22:
		if not Plates.representable(kg):return []
	elif ex==25:
		if not Iron.DB_LOADS.has(kg):return []
	elif kg!=0.0:return []
	if ex==9 or ex==33:
		if v<2.0:return []
	elif v!=floorf(v):return []
	return [int(ROUTE_FOR_EX[ex]),kg,v]

static func _matrix(records:Dictionary,override_key:String="",old_value:float=0.0,with_loads:bool=false)->Dictionary:
	var best:Array=[];var loads:Array=[]
	for _route in ROUTES:
		best.append([0.,0.,0.,0.])
		if with_loads:loads.append({})
	for k in records:
		if not k is String:continue
		var w:=_witness(k,old_value if k==override_key else records[k])
		if w.is_empty():continue
		var r:int=w[0]
		if with_loads:
			var by_kg:Dictionary=loads[r]
			by_kg[w[1]]=maxf(float(by_kg.get(w[1],0.)),float(w[2]))
		for level in range(LEVELS.size()):
			if float(w[1])>=float(ROUTES[r][3][level]):
				best[r][level]=maxf(float(best[r][level]),float(w[2]))
	return {"best":best,"loads":loads}

static func _families(best:Array,level:int,loads:Array=[])->Array:
	var rows:Array=[]
	for _family in FAMILIES:rows.append({"route":-1,"best":0.0,"fraction":-1.0,"below":0.0,"lower_kg":0.0,"lower_pb":0.0,"done":false})
	for r in range(ROUTES.size()):
		var route:Array=ROUTES[r]
		var row:Dictionary=rows[int(route[1])]
		var target:float=float(route[4][level])
		var observed:float=float(best[r][level])
		var fraction:=minf(1.,observed/target)
		# A lower weight can help choose an OPTIONAL practice step but never
		# contributes to achieved families, the ratio at target or a promotion.
		var target_kg:=float(route[3][level])
		var lower_kg:=0.;var lower_pb:=0.
		if not loads.is_empty() and observed==0. and target_kg>0.:
			for previous_kg in loads[r]:
				var kg:=float(previous_kg)
				if kg>lower_kg and kg<target_kg:
					lower_kg=kg;lower_pb=float(loads[r][previous_kg])
		var below:=lower_kg/target_kg if target_kg>0. else 0.
		if fraction>float(row.fraction) or (fraction==float(row.fraction) and below>float(row.below)):
			row.route=r;row.best=observed;row.fraction=fraction;row.done=observed>=target
			row.below=below;row.lower_kg=lower_kg;row.lower_pb=lower_pb
	return rows

static func _count(rows:Array)->int:
	var n:=0
	for row in rows:
		if row.done:n+=1
	return n

static func _rank(best:Array)->int:
	for lv in range(LEVELS.size()):
		if _count(_families(best,lv))<int(REQUIRED[lv]):return lv
	return LEVELS.size()

static func _caption(route:Array,level:int)->String:
	var ex:int=route[0];var kg:int=route[3][level];var target:int=route[4][level]
	if ex==9 or ex==33:return "%s %d с"%[route[2],target]
	if ex==25:return "%s по %d кг × %d"%[route[2],kg,target]
	if kg>0:return "%s %d кг × %d"%[route[2],kg,target]
	return "%s × %d"%[route[2],target]

# A suggestion is not an entitlement or a projection of capacity. Players can
# skip it and do the full standard; no practice steps are stored or required.
static func _practice(row:Dictionary,level:int)->Dictionary:
	var r:Array=ROUTES[int(row.route)]
	var ex:int=r[0];var kg:=float(r[3][level]);var target:=int(r[4][level])
	var amount:=1;var pb:float=float(row.best)
	var timed:bool=ex==9 or ex==33
	if timed:
		amount=mini(target,maxi(2,2*floori(pb/2.)+2))
	elif float(row.lower_kg)>0.:
		kg=float(row.lower_kg);pb=float(row.lower_pb)
		if pb>=target:
			if ex==25:
				var pos:=Iron.DB_LOADS.find(kg)
				kg=float(Iron.DB_LOADS[mini(pos+1,Iron.DB_LOADS.size()-1)])
			else:kg=Plates.next_weight(kg,1)
			kg=minf(kg,float(r[3][level]));amount=1
		else:amount=mini(target,floori(pb)+1)
	else:amount=mini(target,floori(pb)+1)
	var name:=str(r[2]).to_lower()
	var label:=name+" × "+str(amount)
	if timed:label="%s %d с"%[name,amount]
	elif kg>0.:
		var weight:=(str(int(kg)) if kg==floorf(kg) else ("%.1f"%kg).replace(".",","))
		label=("%s по %s кг × %d" if ex==25 else "%s %s кг × %d")%[name,weight,amount]
	return {"ex":ex,"kg":kg,"amount":amount,"label":label}

# Stable priority is by observed fraction only within the NEXT unearned level.
# Eligibility is determined from one set at the required or a heavier legal load,
# never by combining reps across loads, sets, grips, activities or people.
static func describe(records:Dictionary)->Dictionary:
	var matrix:=_matrix(records,"",0.,true);var best:Array=matrix.best;var rank:=_rank(best)
	var title:=ZERO_LABEL if rank==0 else str(LEVELS[rank-1])
	var out:={"rank":rank,"title":title,"next":"","have":0,"need":0,"hint":"","practice":{},"lines":PackedStringArray()}
	if rank==LEVELS.size():
		out.hint="Все четыре направления закрыты."
		return out
	var lv:=rank;var rows:=_families(best,lv,matrix.loads);var closest:Dictionary={}
	out.next=LEVELS[lv];out.have=_count(rows);out.need=REQUIRED[lv]
	var lines:=PackedStringArray()
	for f in range(FAMILIES.size()):
		var row:Dictionary=rows[f]
		var names:=PackedStringArray()
		for r in ROUTES:
			if int(r[1])==f:names.append(_caption(r,lv))
		lines.append(("%s · "%str(FAMILIES[f]))+("✓ " if row.done else "")+" или ".join(names))
		if not row.done and (closest.is_empty() or float(row.fraction)>float(closest.fraction) or (float(row.fraction)==float(closest.fraction) and float(row.below)>float(closest.below))):
			closest=row
	out.lines=lines
	if not closest.is_empty():
		var route:Array=ROUTES[int(closest.route)]
		out.hint=_caption(route,lv)
		out.practice=_practice(closest,lv)
	return out

# Only a real PB crossing a relevant threshold needs a before/after rank check.
# Looking at J, opening a save, an equal set or another grip cannot issue a title.
static func promotion(records:Dictionary,key:String,old_value:float)->String:
	if not records.has(key) or not is_finite(old_value) or old_value<0.0:return ""
	var w:=_witness(key,records[key])
	if w.is_empty():return ""
	var route:Array=ROUTES[int(w[0])]
	var crossed:=false
	for lv in range(LEVELS.size()):
		var t:float=float(route[4][lv])
		if float(w[1])>=float(route[3][lv]) and old_value<t and float(w[2])>=t:
			crossed=true
			break
	if not crossed:return ""
	var after:=_rank(_matrix(records).best)
	if after==0 or after<=_rank(_matrix(records,key,old_value).best):return ""
	return str(LEVELS[after-1])
