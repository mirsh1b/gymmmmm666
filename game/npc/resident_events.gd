extends RefCounted
## Confirmed sporting facts, not remote requests, planned workouts or chat choices.
## Existing authoritative checkpoint carries this bounded optional ledger on row 0.
const ROLES=["solo","host","guest"]
const KINDS=["contest_result","shared_workout","mentored_rookie"]
const MAX_EVENTS=12
const MAX_COUNT=1000000000

static func count(v:Variant)->int:
	if not (v is int or v is float) or not is_finite(float(v)):return 0
	return clampi(int(v),0,MAX_COUNT)

static func source(c)->Array:
	if c.authority:return c.agents
	if not c.online or not is_instance_valid(c.owner_game):return []
	var net=c.owner_game.online_connection
	if not is_instance_valid(net) or not net.ready_online or str(net.npc_owner).is_empty():return []
	return net.npc_checkpoint

static func ledger(rows:Array)->Dictionary:
	if rows.size()!=30 or not rows[0] is Dictionary:return {}
	var b:Variant=rows[0].get("resident_sport_v1",{})
	return b if b is Dictionary else {}

static func total(c,role:String,kind:String)->int:
	if role not in ROLES or kind not in KINDS:return -1
	var rows:=source(c)
	if rows.size()!=30 or not rows[0] is Dictionary:return -1
	var counts:Variant=ledger(rows).get("totals",{})
	return count(counts.get(role+":"+kind,0)) if counts is Dictionary else 0

static func positive(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>0.0

static func collect(c,id:int,kind:String,details:Dictionary)->bool:
	if not c.authority or c.agents.size()!=30 or id<0 or id>=30 or kind not in KINDS:return false
	var role:=str(details.get("role",c.role_key()))
	var ex:=int(details.get("exercise",-1))
	if role not in ROLES or ex<0 or ex>=preload("res://training_balance.gd").EXERCISE_COUNT:return false
	# There is intentionally no network command granting any of these facts.
	var key:=str(details.get("event_key","")).strip_edges().left(96)
	if key.is_empty():return false
	var b:=ledger(c.agents)
	var recent:Variant=b.get("recent",[])
	var sums:Variant=b.get("totals",{})
	if not recent is Array:recent=[]
	if not sums is Dictionary:sums={}
	for entry in recent:
		if entry is Dictionary and str(entry.get("key",""))==key and str(entry.get("role",""))==role and str(entry.get("kind",""))==kind:return false
	var e:={"key":key,"id":id,"kind":kind,"role":role,"exercise":ex,"seq":count(b.get("seq",0))+1}
	if kind=="contest_result":
		var outcome:=str(details.get("outcome",""))
		if outcome not in ["win","draw","loss"]:return false
		for field in ["npc_score","player_score"]:
			var v:Variant=details.get(field)
			if not (v is int or v is float) or not is_finite(float(v)) or float(v)<0.0:return false
			e[field]=clampf(float(v),0.0,100000.0)
		e.outcome=outcome;e.mode=int(details.get("mode",0));e.final=bool(details.get("final",false))
		e.spectator=clampi(int(details.get("spectator",-1)),-1,29)
	elif kind=="shared_workout":
		if not positive(details.get("player_score")) or not positive(details.get("npc_score")):return false
		e.player_score=float(details.player_score);e.npc_score=float(details.npc_score)
	elif not positive(details.get("npc_score")):return false
	else:e.npc_score=float(details.npc_score)
	var k:=role+":"+kind;sums[k]=mini(MAX_COUNT,count(sums.get(k,0))+1)
	recent.append(e)
	while recent.size()>MAX_EVENTS:recent.pop_front()
	c.agents[0].resident_sport_v1={"seq":e.seq,"totals":sums,"recent":recent}
	c.network_clock=c.NETWORK_INTERVAL
	c.resident_sport_event.emit(id,kind,e.duplicate(true))
	return true

static func replica(c,rows:Array)->void:
	if rows.size()!=30 or not rows[0] is Dictionary:return
	var b:=ledger(rows);var serial:=count(b.get("seq",0))
	# New join, reconnect or reset: latch historical values without awarding
	# another participant's past work. Later fresh official facts may emit.
	if c.sport_replica_seq<0 or serial<c.sport_replica_seq:
		c.sport_replica_seq=serial;return
	if serial==c.sport_replica_seq:return
	var recent:Variant=b.get("recent",[])
	if recent is Array:
		for e in recent.slice(-MAX_EVENTS):
			if not e is Dictionary:continue
			var n:=count(e.get("seq",0));var id:=int(e.get("id",-1));var kind:=str(e.get("kind",""))
			if n>c.sport_replica_seq and n<=serial and id>=0 and id<30 and kind in KINDS and str(e.get("role","")) in ROLES:
				c.resident_sport_event.emit(id,kind,e.duplicate(true))
	c.sport_replica_seq=serial

static func rookie(p:Dictionary,ex:int)->bool:
	const Origins=preload("res://npc_origins.gd")
	var row:=Origins.entry(p)
	var m:Variant=p.get("mastery",[])
	return not row.is_empty() and int(row[1])<=12 and m is Array and ex>=0 and ex<m.size() and float(m[ex])<30

static func witness(c,id:int,role:String,ex:int,kg:float,grip:int,score:float)->void:
	if role not in ROLES or not positive(score) or not rookie(c.profiles[id],ex):return
	var a:Dictionary=c.agents[id]
	# The caller already proved distance and a clear line from this resident.
	# Monotone witnessed PB per exercise/load/grip prevents replay farming.
	var p:Dictionary=c.profiles[id]
	var key:="%s:%d:%d:%d"%[role,ex,roundi(kg*2),grip]
	var pb:Dictionary=p.get("witnessed_marks",{}) if p.get("witnessed_marks",{}) is Dictionary else {}
	if score<=float(pb.get(key,0.0)) or (not pb.has(key) and pb.size()>=48):return
	pb[key]=score;p.witnessed_marks=pb
	a.resident_lesson={"role":role,"ex":ex,"left":120.0,"key":"mentor:%d:%s:%s"%[id,key,str(score)]}

static func finish_lesson(c,id:int,a:Dictionary,p:Dictionary)->void:
	var lesson:Variant=a.get("resident_lesson")
	if not lesson is Dictionary or float(lesson.get("left",0))<=0.0 or int(lesson.get("ex",-1))!=int(a.ex):return
	var role:=str(lesson.get("role",""));var ex:=int(a.ex)
	if not c.human_points.has(role) or not rookie(p,ex):return
	var point:Vector3=c.human_points[role]
	if Vector3(a.pos).distance_to(point)>6.0 or not c.clear_view(a.pos,point):return
	var score:float=c.score(ex,int(a.reps),float(a.hold))
	if not positive(score) or (c.Train.is_hold(ex) and score<2.0):return
	# Only credited repetitions count; approach, mount, failed first rep or
	# an expired invitation cannot manufacture this outcome.
	if str(a.phase) not in ["train","failed"]:return
	if collect(c,id,"mentored_rookie",{"exercise":ex,"role":role,"event_key":lesson.key,"npc_score":score}):
		var rel:Dictionary=c.Social.relationship(p,role)
		rel.trust=minf(100.0,float(rel.trust)+2.0);rel.respect=minf(100.0,float(rel.respect)+1.0)
	a.erase("resident_lesson")
