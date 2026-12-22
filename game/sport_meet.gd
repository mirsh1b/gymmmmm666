extends RefCounted
# One in-game hour takes 60 seconds of play. A paused or closed solo slot earns no time or prizes.
const Progress=preload("res://progression.gd")
const Wallet=preload("res://economy.gd")
const CYCLE:=120.0
const REGISTRATION:=36.0
const NAMES:=["Начинающие","Средний уровень","Сильнейшие"]
const WEIGHTS:=[35.0,70.0,120.0]
const PULL_GATES:=[0,10,22]
var contest_career:=preload("res://competition/career.gd").new()
var clock:=0.0
var registered:=-1
var station:=-1
var entered:=false
var submitted:=false
var player_score:=0
var last:Dictionary={}
var field:Array=[]
var finalized:=false

func id()->int:return 1+floori(clock/CYCLE)
func local_time()->float:return fposmod(clock,CYCLE)
func is_gym()->bool:return id()%2==0
func ex()->int:return 6 if is_gym() else 0
func kg()->float:return float(WEIGHTS[maxi(0,registered)]) if is_gym() else 0.0
func can_join(tier:int,records:Dictionary)->bool:
	if tier<0 or tier>2:return false
	if tier==0:return true
	if is_gym():return Progress.best(records,6,WEIGHTS[tier])>=5
	return Progress.best(records,0,0)>=PULL_GATES[tier]
func enroll(tier:int,records:Dictionary,sid:int)->bool:
	if registered>=0 or sid<0 or local_time()>=REGISTRATION or finalized or not can_join(tier,records):return false
	registered=tier;station=sid;return true
func can_attempt()->bool:return registered>=0 and local_time()>=REGISTRATION and not entered and not finalized
func start_attempt(sid:int)->bool:
	if not can_attempt() or sid!=station:return false
	entered=true;return true
func record_set(sid:int,movement:int,weight:float,grip:int,clean:int)->bool:
	if not entered or submitted or finalized or sid!=station or movement!=ex() or not is_equal_approx(weight,kg()) or (movement==0 and grip!=0):return false
	submitted=true;player_score=clampi(clean,0,100000)
	return true
func observe(rows:Array)->void:
	var clean:Array=[];var ids:={}
	for raw in rows:
		if not raw is Dictionary or not raw.get("id") is int and not raw.get("id") is float:continue
		var who:=int(raw.id);var score:Variant=raw.get("score")
		if who<0 or who>=30 or ids.has(who) or not (score is float or score is int) or not is_finite(float(score)) or float(score)<0 or not raw.get("done") is bool:continue
		ids[who]=true;clean.append({"id":who,"name":str(raw.get("name","Спортсмен")).left(48),"score":minf(100000.0,float(score)),"done":bool(raw.done),"player":false})
		if clean.size()==3:break
	if not clean.is_empty():field=clean
func ranks(nickname:String)->Array:
	var rows:=field.duplicate(true)
	if submitted:rows.append({"id":-1,"name":nickname,"score":float(player_score),"player":true,"done":true})
	rows.sort_custom(func(a,b):return float(a.score)>float(b.score) or (float(a.score)==float(b.score) and int(a.id)<int(b.id)))
	var previous:=-1.0;var place:=0
	for i in range(rows.size()):
		if not is_equal_approx(previous,float(rows[i].score)):place=i+1
		rows[i].place=place;previous=float(rows[i].score)
	return rows
func settle(wallet:RefCounted,nickname:String,deadline:=false)->bool:
	if finalized or registered<0:return false
	if not deadline and (not submitted or field.is_empty() or not field.all(func(row):return bool(row.done))):return false
	# At the bell, freeze actual completed repetitions, never fill missing scores.
	var result:=ranks(nickname);var place:=0;var paid:=0
	if submitted and not field.is_empty():
		for row in result:
			if row.player:
				place=int(row.place)
				if player_score>0:paid=wallet.award_competition(id(),registered,place,float(player_score))
	last={"id":id(),"discipline":"Зал" if is_gym() else "Воркаут","tier":registered,"place":place,"paid":paid,"units":"повт.","standings":result,"completed":submitted and not field.is_empty()}
	finalized=true;return true
func advance(dt:float,wallet:RefCounted,nickname:String)->bool:
	if not is_finite(dt) or dt<=0.0:return false
	var next:=minf(clock+dt,CYCLE*999999998)
	if floori(next/CYCLE)==floori(clock/CYCLE):clock=next;return false
	if registered>=0 and not finalized:settle(wallet,nickname,true)
	clock=next;registered=-1;station=-1;entered=false;submitted=false;player_score=0;field=[];finalized=false
	return true
func snapshot()->Dictionary:
	return {"contest_career":contest_career.snapshot(),"clock":clock,"registered":registered,"station":station,"entered":entered,"submitted":submitted,"score":player_score,"last":last.duplicate(true),"field":field.duplicate(true),"finalized":finalized}
func restore(value:Variant)->void:
	if not value is Dictionary:return
	var time:Variant=value.get("clock",0.0)
	if not (time is int or time is float) or not is_finite(float(time)) or float(time)<0 or float(time)>CYCLE*999999998:return
	clock=float(time)
	contest_career.restore(value.get("contest_career",{}))
	var tier:Variant=value.get("registered",-1);var slot:Variant=value.get("station",-1)
	if (tier is int or tier is float) and tier in [0,1,2] and (slot is int or slot is float) and int(slot)==slot and int(slot)>=0 and int(slot)<19:registered=int(tier);station=int(slot)
	entered=registered>=0 and value.get("entered",false)==true
	submitted=entered and value.get("submitted",false)==true
	var score:Variant=value.get("score",0);player_score=clampi(int(score),0,100000) if submitted and (score is int or score is float) else 0
	# Unsettled body pose is not restored: one started attempt cannot be restarted by reloading.
	if entered and not submitted:submitted=true;player_score=0
	if value.get("field") is Array:observe(value.field)
	if value.get("last") is Dictionary:last=value.last.duplicate(true)
	finalized=bool(value.get("finalized",false)) and registered>=0
func display(records:Dictionary,entry:bool,nickname:String)->Dictionary:
	var tiers:Array=[]
	for i in range(3):
		var requirement:="Открыто всем" if i==0 else ("Личный рекорд: 5 × %d кг в жиме"%int(WEIGHTS[i]) if is_gym() else "Личный рекорд: %d подтягиваний"%PULL_GATES[i])
		tiers.append({"id":i,"name":NAMES[i],"eligible":can_join(i,records),"requirement":requirement,"rewards":Wallet.PURSES[i]})
	var phase:="complete" if finalized else ("registration" if local_time()<REGISTRATION else ("live" if registered>=0 else "missed"))
	return {"id":id(),"discipline":"Зал" if is_gym() else "Воркаут","phase":phase,"seconds_left":maxf(0,(REGISTRATION if phase=="registration" else CYCLE)-local_time()),"next_in":CYCLE-local_time(),"entry":entry,"registered":registered,"attempt_available":can_attempt(),"exercise_name":"Жим лёжа" if is_gym() else "Подтягивания","exercise":ex(),"kg":kg(),"station":station,"units":"повт.","tiers":tiers,"standings":ranks(nickname),"last":last.duplicate(true),"paid":int(last.get("paid",0)) if int(last.get("id",-1))==id() else 0,"notice":"Один чистый подход. На равном результате место общее. За финиш ниже подиума: 12 ₽."}
