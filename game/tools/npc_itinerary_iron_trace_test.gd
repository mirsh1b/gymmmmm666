extends "res://tools/npc_iron_routines_test.gd"
## QA-only read-only observer. Inherits exact seed, private Game construction,
## and original daily test; never edits a resident, path, RNG or record.
const TRACE_IDS := [2,3,4]
var trace_prior: Dictionary = {}

func _trace(c:Crowd,i:int,frame:int,force:bool=false)->void:
	var p:Dictionary=c.profiles[i]
	var a:Dictionary=c.agents[i]
	var s:Dictionary=a.get("itinerary_v1",{})
	var w:Dictionary=s.get("work",{})
	var signature: Array=[p.cursor,p.goal_cursor,p.sets,a.life.attempts,a.phase,a.ex,a.station,a.failed,s.get("stage",""),s.get("session",-1),s.get("serial",-1),s.get("retries",-1),s.get("last_result",""),w.get("source",""),w.get("kg2",-1),s.get("visited",false),a.get("social_kind","")]
	if not force and frame%300!=0 and trace_prior.get(i,[])==signature:return
	trace_prior[i]=signature
	var program:Array=Train.Origins.plan(p)
	var authored:int=int(program[int(p.cursor)%program.size()]) if not program.is_empty() else -1
	var authored_min:float=Train.minimum_load(authored) if authored>=0 else 0.0
	var goal:Array=Crowd.Social.goal(p)
	var lanes:Array=[]
	if authored>=0:
		var family:=Layout.family(authored)
		for j in range(c.agents.size()):
			var other:Dictionary=c.agents[j]
			var sid:int=int(other.station)
			if sid>=0 and Layout.station_type(sid)==family:
				lanes.append([j,sid,str(other.phase),int(other.ex),float(other.kg)])
	var data:Dictionary={
		"frame":frame,"id":i,"cursor":p.cursor,"goal_cursor":p.goal_cursor,
		"authored":authored,"authored_min":authored_min,
		"authored_reserve":Train.reserve(p,authored,authored_min) if authored>=0 else -1.0,
		"goal":goal,"goal_reserve":Train.reserve(p,int(goal[0]),float(goal[1])),
		"sets":p.sets,"attempts":a.life.attempts,"fatigue":Crowd.Life.fatigue(p),
		"phase":a.phase,"ex":a.ex,"kg":a.kg,"grip":a.grip,"station":a.station,
		"reps":a.reps,"credited_hold":a.credited_hold,"failed":a.failed,"bad_unit":a.bad_unit,
		"effort":a.get("effort_mode",""),"intensity":a.intensity,"target":a.target,
		"timer":a.timer,"visit_left":a.visit_left,"training_left":a.life.training_left,
		"leisure_left":a.life.leisure_left,"pos":[a.pos.x,a.pos.y,a.pos.z],
		"route_left":a.path.size(),"social":a.get("social_kind",""),
		"stage":s.get("stage",""),"session":s.get("session",-1),
		"serial":s.get("serial",-1),"retries":s.get("retries",-1),
		"quota":s.get("quota",-1),"started":s.get("started",-1),"credited":s.get("credited",-1),
		"visited":s.get("visited",false),"last":s.get("last_result",""),
		"source":w.get("source",""),"work":w,"lanes":lanes}
	print("NPC_IRON_TRACE ",JSON.stringify(data))

func daily(g:Game,c:Crowd)->void:
	# Same controller, seed, step, witness sampling, horizon and gate as the
	# inherited production regression. The only extra call is the observer.
	var target:={2:22,3:23,4:25}
	var witnessed:={}
	c.collect_humans()
	for frame in range(60*1800):
		c.simulate(Crowd.MAX_STEP,[])
		for i:int in TRACE_IDS:_trace(c,i,frame)
		if frame%30!=0:continue
		for i:int in target:
			if witnessed.has(i):continue
			var a:Dictionary=c.agents[i];var p:Dictionary=c.profiles[i]
			if int(a.ex)!=int(target[i]) or a.reps<=0:continue
			var key:="%d:%d"%[a.ex,roundi(a.kg*2.)]
			if float(p.records.get(key,0))<=0.0:continue
			ck(Train.actual_load(a.ex,a.kg) and float(p.mastery_work_seconds[a.ex])>0.0,"Daily scheduler completed genuine canonical-load rep")
			witnessed[i]={"at":frame/60.,"kg":a.kg,"reps":a.reps,"sets":p.sets,"pb":key}
			print("AUTO_IRON ",p.name," ",witnessed[i])
		if witnessed.size()==3:break
		if frame%7200==0:print("DAILY t=",frame/60.," cursor=",[c.profiles[2].cursor,c.profiles[3].cursor,c.profiles[4].cursor])
	for i:int in TRACE_IDS:
		var p:Dictionary=c.profiles[i]
		var a:Dictionary=c.agents[i]
		print("NPC_IRON_TRACE_FINAL ",JSON.stringify({"id":i,"cursor":p.cursor,"goal_cursor":p.goal_cursor,"sets":p.sets,"strength":p.strength,"fatigue":p.fatigue,"records":p.records,"mastery":p.mastery_work_seconds,"phase":a.phase,"itinerary":a.get("itinerary_v1",{})}))
	ck(witnessed.size()==3,"Ordinary full crowd independently entered and performed all three programs")
	g.free();print("Autonomous NPC iron: ",witnessed," failures=",errors);quit(1 if errors else 0)
