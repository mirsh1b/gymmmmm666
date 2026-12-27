extends "res://sport_meet.gd"
## Local versioned three-round event. Legacy single heat remains the exact
## network contract. The schedule continues while a registered series finishes.
const Rules=preload("res://sport_series_rules.gd")
var seed_key:=""
var event_id:=0
var round_index:=0
var plan:Array=[]
var roster:Array=[]
var results:Array=[]
var wait_deadline:=-1.0
var round_deadline:=-1.0
var actual_score:=0.0

func schedule_id()->int:return 1+floori(clock/CYCLE)
func id()->int:return event_id if event_id>0 else schedule_id()
func is_gym()->bool:return ex()==6
func heat_id()->int:return Rules.heat_id(event_id,round_index) if event_id>0 and round_index<Rules.ROUND_COUNT else 0
func current()->Dictionary:return plan[round_index] if round_index>=0 and round_index<plan.size() else {}
func ex()->int:return int(current().get("exercise",-1))
func kg()->float:return float(current().get("kg",0.0))
func live()->bool:return registered>=0 and event_id>0 and clock>=float(event_id-1)*CYCLE+REGISTRATION and not finalized
func can_join(tier:int,records:Dictionary)->bool:return Rules.eligible(Rules.cards(seed_key,schedule_id(),tier),records)
func enroll(tier:int,records:Dictionary,_sid:int)->bool:
	if registered>=0 or finalized or local_time()>=REGISTRATION or schedule_id()>Rules.MAX_EVENT or not can_join(tier,records):return false
	event_id=schedule_id();registered=tier;plan=Rules.cards(seed_key,event_id,tier);station=-1;round_index=0
	return true
func can_attempt()->bool:return live() and station>=0 and not field.is_empty() and not entered and not submitted and round_deadline>=clock
func start_attempt(sid:int)->bool:
	if sid!=station or not can_attempt():return false
	entered=true;return true
func record_set(sid:int,movement:int,weight:float,grip:int,clean:int)->bool:
	return record_result(sid,movement,weight,grip,clean,0.0)
func record_result(sid:int,movement:int,weight:float,grip:int,clean:int,hold:float)->bool:
	if not entered or submitted or finalized or sid!=station or movement!=ex() or not is_equal_approx(weight,kg()) or grip!=0:return false
	submitted=true;actual_score=Rules.score(movement,clean,hold);player_score=int(actual_score)
	return true

func begin_wait()->void:
	if wait_deadline<0.0:wait_deadline=clock+Rules.WAIT_SECONDS
func accept_field(sid:int,rows:Array)->bool:
	if not live() or station>=0 or rows.is_empty():return false
	var seen:Array=[];var next:Array=[]
	for row in rows:
		if not row is Dictionary or not Rules.integer(row.get("id"),0,29) or int(row.id) in seen:return false
		seen.append(int(row.id));next.append({"id":int(row.id),"name":str(row.get("name","Спортсмен")).left(48)})
	if not roster.is_empty():
		var own:Array=[]
		for r in roster:own.append(int(r.id))
		if own!=seen:return false
	else:roster=next
	station=sid;round_deadline=clock+Rules.ROUND_SECONDS;wait_deadline=-1.0
	observe(rows)
	return field.size()==roster.size()

func observe(rows:Array)->void:
	if roster.is_empty():return
	var expected:Array=[]
	for who in roster:expected.append(int(who.id))
	var filtered:Array=[];var seen:Array=[]
	for row in rows:
		if not row is Dictionary or not Rules.integer(row.get("id"),0,29) or int(row.id) not in expected or int(row.id) in seen:continue
		var raw:Variant=row.get("score")
		if not (raw is int or raw is float) or not is_finite(float(raw)) or float(raw)<0. or float(raw)>Rules.MAX_SCORE or not row.get("done") is bool or not row.get("attempted") is bool:continue
		seen.append(int(row.id))
		filtered.append({"id":int(row.id),"name":str(row.get("name","Спортсмен")).left(48),"score":float(raw),"done":bool(row.done),"attempted":bool(row.attempted),"player":false})
	if filtered.size()==expected.size():field=filtered

static func ranked(rows:Array)->Array:
	var out:Array=rows.duplicate(true)
	out.sort_custom(func(a,b):return float(a.score)>float(b.score) or (float(a.score)==float(b.score) and int(a.id)<int(b.id)))
	var previous:=-1.0;var place:=0
	for i in range(out.size()):
		if not is_equal_approx(previous,float(out[i].score)):place=i+1
		out[i].place=place;previous=float(out[i].score)
	return out
func round_ranks(nickname:String)->Array:
	var rows:Array=field.duplicate(true)
	if submitted:rows.append({"id":-1,"name":nickname,"score":actual_score,"done":true,"attempted":entered,"player":true})
	return ranked(rows)
func ranks(nickname:String)->Array:
	var totals:Dictionary={}
	for who in roster:totals[int(who.id)]={"id":int(who.id),"name":str(who.name),"score":0.0,"player":false,"done":false}
	totals[-1]={"id":-1,"name":nickname,"score":0.0,"player":true,"done":false}
	for result in results:
		var rows:Array=result.get("standings",[])
		for row in rows:
			var who:int=int(row.id)
			if not totals.has(who):continue
			if float(row.score)>0.:totals[who].score+=float(maxi(0,rows.size()+1-int(row.place)))
	for row in totals.values():row.done=results.size()==Rules.ROUND_COUNT
	return ranked(totals.values()) if not results.is_empty() else []

func all_done()->bool:return not field.is_empty() and field.size()==roster.size() and field.all(func(row):return bool(row.done))
func append_round(nickname:String)->bool:
	if not submitted or not all_done() or not field.all(func(row):return bool(row.attempted)) or results.size()!=round_index:return false
	var item:Dictionary=current().duplicate(true)
	item["standings"]=round_ranks(nickname);item["player_score"]=actual_score
	results.append(item)
	return true
func next_round()->void:
	round_index+=1;entered=false;submitted=false;actual_score=0.;player_score=0;station=-1;field=[];round_deadline=-1.;wait_deadline=clock+Rules.WAIT_SECONDS
func close_series(wallet:RefCounted,nickname:String,complete:bool)->bool:
	if finalized or registered<0:return false
	var scored:=complete and results.size()==Rules.ROUND_COUNT
	var overall:=ranks(nickname);var place:=0;var paid:=0
	if scored:
		for row in overall:
			if row.player:
				place=int(row.place)
				if results.all(func(r):return float(r.player_score)>0.):paid=wallet.award_competition(event_id,registered,place,float(row.score))
	if paid==0:wallet.retire_competition(event_id)
	last={"id":event_id,"discipline":"Три дисциплины","tier":registered,"place":place,"paid":paid,"units":"очк.","standings":overall,"rounds":results.duplicate(true),"plan":plan.duplicate(true),"completed":scored}
	finalized=true;return true
func settle(wallet:RefCounted,nickname:String,deadline:=false)->bool:
	return close_series(wallet,nickname,results.size()==Rules.ROUND_COUNT) if deadline or results.size()==Rules.ROUND_COUNT else false
func advance(dt:float,_wallet:RefCounted,_nickname:String)->bool:
	if not is_finite(dt) or dt<=0.0:return false
	var old:=schedule_id();clock=minf(clock+dt,CYCLE*Rules.MAX_EVENT)
	if not finalized and registered>=0:return false
	if schedule_id()==old:return false
	registered=-1;event_id=0;round_index=0;station=-1;entered=false;submitted=false;actual_score=0.;player_score=0;field=[];roster=[];plan=[];results=[];finalized=false;wait_deadline=-1.;round_deadline=-1.
	return true

func snapshot()->Dictionary:
	var out:=super.snapshot()
	out.merge({"series_version":1,"event_id":event_id,"round":round_index,"plan":plan.duplicate(true),"roster":roster.duplicate(true),"results":results.duplicate(true),"wait_deadline":wait_deadline,"round_deadline":round_deadline,"actual_score":actual_score},true)
	return out
func restore(value:Variant)->void:
	# New/legacy unentered careers inherit the calendar and last receipt only.
	if not value is Dictionary:return
	var time:Variant=value.get("clock",0.)
	if not (time is int or time is float) or not is_finite(float(time)) or float(time)<0.:return
	clock=clampf(float(time),0.,CYCLE*Rules.MAX_EVENT)
	if value.get("last") is Dictionary:last=value.last.duplicate(true)
	if value.get("series_version",0)!=1:return
	if not Rules.integer(value.get("registered"),0,2) or not Rules.integer(value.get("event_id"),1,schedule_id()) or not Rules.integer(value.get("round"),0,2):return
	var tier:=int(value.registered);var restored_plan:=Rules.clean_cards(value.get("plan"),tier)
	if restored_plan.size()!=Rules.ROUND_COUNT:return
	var saved_roster:Variant=value.get("roster",[]);var saved_results:Variant=value.get("results",[])
	if not saved_roster is Array or saved_roster.size()>3 or not saved_results is Array or saved_results.size()>3:return
	var ids:Array=[];var clean_roster:Array=[]
	for r in saved_roster:
		if not r is Dictionary or not Rules.integer(r.get("id"),0,29) or int(r.id) in ids:return
		ids.append(int(r.id));clean_roster.append({"id":int(r.id),"name":str(r.get("name","Спортсмен")).left(48)})
	var clean_results:Array=[]
	for i in range(saved_results.size()):
		var r:Variant=saved_results[i]
		if not Rules.valid_card(r,tier) or int(r.exercise)!=int(restored_plan[i].exercise) or not r.get("standings") is Array or r.standings.size()!=clean_roster.size()+1:return
		var seen:Array=[];var clean_rows:Array=[]
		for row in r.standings:
			if not row is Dictionary or not Rules.integer(row.get("id"),-1,29) or int(row.id) in seen or int(row.id)!=-1 and int(row.id) not in ids:return
			var raw:Variant=row.get("score")
			if not (raw is int or raw is float) or not is_finite(float(raw)) or float(raw)<0. or float(raw)>Rules.MAX_SCORE:return
			seen.append(int(row.id));clean_rows.append({"id":int(row.id),"name":str(row.get("name","Спортсмен")).left(48),"score":float(raw),"done":true,"attempted":bool(row.get("attempted",false)),"player":int(row.id)==-1})
		var item:Dictionary=restored_plan[i].duplicate(true);item["standings"]=ranked(clean_rows);item["player_score"]=0.
		for row in clean_rows:
			if row.player:item.player_score=row.score
		clean_results.append(item)
	var finished:bool=value.get("finalized",false)==true
	if clean_results.size()!=int(value.round) and not finished:return
	registered=tier;event_id=int(value.event_id);round_index=int(value.round);plan=restored_plan;roster=clean_roster;results=clean_results;finalized=finished
	var raw_station:Variant=value.get("station",-1)
	station=int(raw_station) if Rules.integer(raw_station,-1,18) else -1
	entered=station>=0 and value.get("entered",false)==true
	submitted=entered and value.get("submitted",false)==true
	var score:Variant=value.get("actual_score",0.)
	actual_score=clampf(float(score),0.,Rules.MAX_SCORE) if submitted and (score is int or score is float) and is_finite(float(score)) else 0.
	# In-flight player poses are not restored. Reopening cannot offer a second
	# attempt after a partially played round.
	if entered and not submitted:submitted=true;actual_score=0.
	player_score=int(actual_score)
	for key in ["wait_deadline","round_deadline"]:
		var x:Variant=value.get(key,-1.)
		set(key,float(x) if (x is int or x is float) and is_finite(float(x)) and float(x)>=-1.0 and float(x)<=clock+Rules.ROUND_SECONDS else -1.)
	if value.get("field") is Array:observe(value.field)

func display(records:Dictionary,entry:bool,nickname:String)->Dictionary:
	var tiers:Array=[]
	for i in range(3):
		var cards:=plan if registered==i and not plan.is_empty() else Rules.cards(seed_key,id(),i)
		tiers.append({"id":i,"name":NAMES[i],"eligible":Rules.eligible(cards,records),"requirement":Rules.requirement(cards),"rewards":Wallet.PURSES[i],"plan":cards})
	var phase:="complete" if finalized else ("live" if live() else ("registration" if local_time()<REGISTRATION else "missed"))
	var seconds:=maxf(0.,REGISTRATION-local_time()) if phase=="registration" else (maxf(0.,round_deadline-clock) if round_deadline>=0. else maxf(0.,wait_deadline-clock))
	var note:="Три разных упражнения. Один подход на максимум чистых повторов или секунд. Очки по месту (ничьи дают общее место); приз только после трёх положительных результатов и трёх реальных попыток соперников."
	if live() and station<0:note+=" Ждём свободный снаряд и тех же соперников."
	if live() and field.any(func(row):return bool(row.done) and not bool(row.attempted)):note+=" Соперник ещё не начал упражнение; восстанавливаем только путь к снаряду."
	if live() and entered and not submitted:note+=" Для зачёта заверши подход обычным способом."
	return {"id":id(),"discipline":"Три дисциплины","phase":phase,"seconds_left":seconds,"next_in":CYCLE-local_time(),"entry":entry,"registered":registered,"attempt_available":can_attempt(),"exercise_name":str(current().get("name","Три упражнения")),"exercise":ex(),"kg":kg(),"station":station,"units":"очк.","tiers":tiers,"standings":ranks(nickname),"last":last.duplicate(true),"paid":int(last.get("paid",0)) if int(last.get("id",-1))==id() else 0,"notice":note,"series":true,"round":round_index+1,"plan":plan.duplicate(true),"rounds":results.duplicate(true),"round_standings":round_ranks(nickname),"round_units":str(current().get("units",""))}
