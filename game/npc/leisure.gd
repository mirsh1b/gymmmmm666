extends RefCounted
const Crowd = preload("res://npc_crowd.gd")
const Itinerary=preload("res://npc/resident_itinerary_adapter.gd")

static func social_route(crowd: Crowd, i: int,destination: Vector3,kind: String,duration: float) -> bool:
	var a: Dictionary=crowd.agents[i]
	destination=crowd.safe_destination(destination)
	# Leave room for other residents on the south exercise court.
	if Crowd.on_south_court(destination) and kind in ["stroll","water","lookaround","coach","spectate"]:
		var available: Variant=crowd.open_court_destination(i,destination)
		if available==null: return false
		destination=available
	var points: Array=crowd.route(a.pos,destination)
	if points.is_empty():
		return false
	a.station=-1
	a.path=points
	a.phase="social_walk"
	a.social_kind=kind
	a.social_duration=duration
	a.social_time=0.0
	a.speed=0.0
	return true

static func take_seat(crowd: Crowd, i: int,duration: float) -> bool:
	var a: Dictionary=crowd.agents[i]
	var zone:=Crowd.District.zone_at(a.pos)
	var options: Array=[]
	for seat in range(Crowd.BENCHES.size()):
		var bench: Vector3=Crowd.BENCHES[seat]
		if Crowd.District.zone_at(bench)!=zone:
			continue
		var taken:=false
		for other in crowd.agents:
			if int(other.get("seat",-1))==seat:
				taken=true
				break
		if not taken:
			options.append([Vector3(a.pos).distance_to(bench),seat])
	options.sort_custom(func(x,y): return x[0]<y[0])
	for option in options:
		var seat:=int(option[1])
		var target: Vector3=Crowd.BENCHES[seat]+Vector3(0,0,0.68)
		if crowd.social_route(i,target,"sit",duration):
			a.seat=seat
			return true
	return false

static func can_chat(crowd: Crowd, i: int) -> bool:
	if Crowd.Meet.protected(crowd,i):return false
	if i<0 or i>=crowd.agents.size() or Crowd.Events.reserved(crowd,i):
		return false
	var a: Dictionary=crowd.agents[i]
	if crowd.world_duel_active() and int(crowd.world_duel.id)==i:
		return false
	if not str(a.get("talk_role","")).is_empty():
		return false
	var available:=str(a.phase)=="rest" or (str(a.phase)=="social" and str(a.social_kind) in ["lookaround","stroll","breathe"])
	return available and not bool(a.away) and int(a.station)<0 and float(a.get("collision_fall",-1.0))<0.0 and float(a.life.look_left)<=0.0 and float(a.speech_left)<=0.0

static func seek_chat(crowd: Crowd, i: int) -> bool:
	var a: Dictionary=crowd.agents[i]
	var p: Dictionary=crowd.profiles[i]
	if float(a.social_cooldown)>0.0 or Crowd.Life.fatigue(p)>55.0:
		return false
	var candidates: Array=[]
	for j in range(crowd.agents.size()):
		if j==i or not crowd.can_chat(j) or float(crowd.agents[j].social_cooldown)>0.0 or Crowd.Life.fatigue(crowd.profiles[j])>55.0:
			continue
		var distance:=Vector3(a.pos).distance_to(Vector3(crowd.agents[j].pos))
		if distance<0.4 or distance>6.5 or not crowd.clear_view(a.pos,crowd.agents[j].pos):
			continue
		candidates.append([Crowd.Life.match_score(p,crowd.profiles[j],a.life,j,distance),j])
	candidates.sort_custom(func(x,y): return x[0]<y[0])
	for candidate in candidates:
		var j:=int(candidate[1])
		var other: Dictionary=crowd.agents[j]
		var direction: Vector3=(Vector3(a.pos)-Vector3(other.pos)).normalized()
		var destination:=crowd.safe_destination(Vector3(other.pos)+direction*1.15)
		if destination.distance_to(Vector3(other.pos))<0.7 or destination.distance_to(Vector3(other.pos))>1.8:
			continue
		var length:=Crowd.Life.duration("chat",a.life,p)
		if not crowd.social_route(i,destination,"chat",length):
			continue
		a.social_target=j
		a.life.chat_turn=0
		other.social_target=i
		other.social_kind="chat_wait"
		other.social_time=0.0
		other.social_duration=14.0
		other.phase="social"
		other.speed=0.0
		other.life.chat_turn=-1
		return true
	return false

static func pair_valid(crowd: Crowd, i: int,j: int) -> bool:
	return j>=0 and j<crowd.agents.size() and j!=i and int(crowd.agents[j].social_target)==i and str(crowd.agents[j].phase) in ["social","social_walk"] and str(crowd.agents[j].social_kind) in ["chat","chat_wait"]

static func release_pair(crowd: Crowd, i: int) -> void:
	var a: Dictionary=crowd.agents[i]
	var j:=int(a.social_target)
	if crowd.pair_valid(i,j):
		var other: Dictionary=crowd.agents[j]
		other.social_target=-1
		other.social_kind=""
		other.phase="rest"
		other.timer=1.5
		other.speed=0.0
		other.life.chat_turn=0
		other.social_cooldown=maxf(float(other.social_cooldown),24.0)
		other.speech_left=0.0
		other.erase("chat_next")
	if j>=0:
		a.social_cooldown=maxf(float(a.social_cooldown),24.0)
	a.social_target=-1
	a.life.chat_turn=0
	a.speech_left=0.0
	a.erase("chat_next")

static func arrive_chat(crowd: Crowd, i: int) -> bool:
	var a: Dictionary=crowd.agents[i]
	var j:=int(a.social_target)
	if not crowd.pair_valid(i,j) or Vector3(a.pos).distance_to(Vector3(crowd.agents[j].pos))>2.0:
		crowd.release_pair(i)
		return false
	var other: Dictionary=crowd.agents[j]
	var length:=65.0
	other.social_kind="chat"
	other.social_duration=length
	other.social_time=0.0
	other.life.chat_turn=-1
	a.social_duration=length
	a.life.chat_turn=1
	a.life.last_partner=j
	other.life.last_partner=i
	a.life.chat_count=int(a.life.chat_count)+1
	other.life.chat_count=int(other.life.chat_count)+1
	Crowd.Life.remember(crowd.profiles[i],j)
	Crowd.Life.remember(crowd.profiles[j],i)
	var topic:=Crowd.Conversation.pick_topic(crowd.profiles[i],crowd.profiles[j],Crowd.Life.roll(a.life),int(a.get("chat_topic",-1)))
	a.chat_topic=topic
	other.chat_topic=topic
	a.social_time=0.0
	other.speech_left=0.0
	var line:=Crowd.Conversation.paired_line(topic,0,crowd.profiles[i],crowd.profiles[j],int(a.life.chat_count),Crowd.Life.roll(a.life))
	if Crowd.Life.familiar(crowd.profiles[i],j)<=1:
		line=str(crowd.profiles[j].name)+", привет! "+line
	var hold:=Crowd.Conversation.duration(line)
	crowd.say(i,line,hold)
	a.chat_next=hold+0.38
	return true

static func seek_observation(crowd: Crowd, i: int,kind: String,duration: float) -> bool:
	var a: Dictionary=crowd.agents[i]
	var best:=-1
	var distance:=8.0
	for j in range(crowd.agents.size()):
		if i==j or str(crowd.agents[j].phase) not in ["train","social"]:
			continue
		var other: Dictionary=crowd.agents[j]
		if Crowd.District.zone_at(other.pos)!=Crowd.District.zone_at(a.pos) or (str(other.phase)=="social" and str(other.social_kind)!="stretch"):
			continue
		var d:=Vector3(a.pos).distance_to(Vector3(crowd.agents[j].pos))
		if d<distance and d>0.5 and crowd.clear_view(a.pos,crowd.agents[j].pos):
			distance=d
			best=j
	if best<0:
		return false
	var toward: Vector3=(Vector3(a.pos)-Vector3(crowd.agents[best].pos)).normalized()
	var dest:=crowd.safe_destination(Vector3(crowd.agents[best].pos)+toward*2.0)
	if dest.distance_to(Vector3(crowd.agents[best].pos))<1.6:
		return false
	if not crowd.social_route(i,dest,kind,duration):
		return false
	a.life.observed=best
	a.life.next_comment=2.0
	return true

static func begin_social(crowd: Crowd, i: int,humans: Array=[]) -> bool:
	var a: Dictionary=crowd.agents[i]
	var p: Dictionary=crowd.profiles[i]
	var l: Dictionary=a.life
	var home:=Crowd.Life.home(p)
	var zone:=Crowd.District.zone_at(a.pos)
	var regular:=Crowd.Life.training_regular(p)
	var itinerary_mode:=not crowd.online
	if itinerary_mode:
		var handled:Variant=Itinerary.boundary(crowd,i,humans)
		if handled!=null:return bool(handled)
	# Non-sport residents return to their district after a real training trip.
	if not itinerary_mode and not regular and zone!=home:
		if crowd.social_route(i,crowd.local_point(i,false),"stroll",2.0):
			return true
		a.timer=3.0
		return false
	if not itinerary_mode and not regular and float(l.training_left)<=0.0 and Crowd.Life.fatigue(p)<35.0:
		crowd.begin_plan(i,humans)
		if str(a.phase)=="walk":
			l.training_left=Crowd.Life.training_interval(p,l)
			return true
		l.training_left=18.0
	if not itinerary_mode and regular and float(a.visit_left)<=0.0:
		a.visit_left=100.0+float((i*37+int(l.breaks)*13)%95)
		a.rest_count=0
		p.visits=int(p.visits)+1
		if crowd.social_route(i,crowd.stroll_point(i),"water",6.0):
			return true
	if regular and Crowd.Life.training_zone(zone) and crowd.world_duel_active() and int(crowd.world_duel.id)!=i and str(crowd.world_duel.phase) in ["npc","player"] and Vector3(a.pos).distance_to(Crowd.Layout.center(int(crowd.world_duel.station)))<9.0 and Crowd.Life.roll(l)<0.25:
		var pos: Vector3=Crowd.Layout.center(int(crowd.world_duel.station))+Vector3(-1.6+float(i%5)*0.7,0,2.1)
		if crowd.social_route(i,pos,"watch",10.0):
			return true
	if not itinerary_mode and regular and int(l.leisure_left)<=0 and int(l.attempts)<Crowd.Life.quota(p,i) and Crowd.Life.fatigue(p)<48.0:
		crowd.begin_plan(i,humans)
		return true
	if not itinerary_mode and regular:
		if int(l.leisure_left)<=0:
			l.attempts=0
			l.leisure_left=Crowd.Life.leisure_count(p,l)
		l.leisure_left=maxi(0,int(l.leisure_left)-1)
	a.rest_count=int(a.rest_count)+1
	var kind:=Crowd.Life.next_break(p,l,zone)
	var duration:=Crowd.Life.duration(kind,l,p)
	if preload("res://weather/resident_response.gd").try_break(crowd,i,duration): return true
	if kind=="chat":
		if crowd.seek_chat(i):
			return true
		kind="lookaround"
	if kind in ["coach","spectate"]:
		if crowd.seek_observation(i,kind,duration):
			return true
		kind="stretch" if zone=="mobility_walk" else "lookaround"
	if kind=="stroll":
		if crowd.social_route(i,crowd.stroll_point(i),kind,duration):
			return true
		kind="lookaround"
	if kind=="stretch" and zone=="mobility_walk" and Vector3(a.pos).distance_to(crowd.local_point(i,false))>1.0:
		if crowd.social_route(i,crowd.local_point(i,false),kind,duration):
			return true
	if kind=="sit" or (kind=="phone" and zone in Crowd.Life.SPORT and Crowd.Life.roll(l)<0.5):
		if crowd.take_seat(i,duration+5.0):
			return true
		kind="phone"
	if not Crowd.Life.allows(kind,zone):
		kind="lookaround"
	a.social_kind=kind
	a.social_duration=duration
	a.phase="social"
	a.social_time=0.0
	a.speed=0.0
	return true

static func social_tick(crowd: Crowd, i: int,dt: float,humans: Array) -> void:
	var a: Dictionary=crowd.agents[i]
	var p: Dictionary=crowd.profiles[i]
	var l: Dictionary=a.life
	Crowd.Train.recover(p,dt,str(a.phase)!="social_walk")
	if str(a.phase)=="away":
		a.away=false
		a.phase="rest"
		a.timer=1.0
		return
	if str(a.phase)=="social_walk":
		if str(a.social_kind)=="chat" and not crowd.pair_valid(i,int(a.social_target)):
			crowd.release_pair(i)
			a.phase="rest"
			a.timer=1.0
			a.speed=0.0
			return
		if not Itinerary.route_continue(crowd,i,dt):return
		var before:Vector3=a.pos
		var reached:=crowd.advance_path(i,dt,Crowd.Life.walk_speed(p,i,true))
		Itinerary.social_motion(crowd,i,before,dt)
		if not reached:return
		if not Itinerary.social_arrival(crowd,i):return
		a.speed=0.0
		a.phase="social"
		a.social_time=0.0
		if a.social_kind=="leave":
			a.away=false
			a.social_kind="water"
			a.social_duration=6.0
			a.seat=-1
		elif a.social_kind=="sit":
			if int(a.seat)>=0 and int(a.seat)<Crowd.BENCHES.size():
				a.yaw=PI
			else:
				a.social_kind="phone"
		elif not Crowd.Life.allows(str(a.social_kind),Crowd.District.zone_at(a.pos)):
			a.social_kind="lookaround"
			a.social_duration=2.0
		elif a.social_kind=="chat" and not crowd.arrive_chat(i):
			a.social_kind="lookaround"
			a.social_duration=2.0
		return
	a.social_time=float(a.social_time)+dt
	var kind:=str(a.social_kind)
	if kind=="sit" and int(a.seat)>=0 and int(a.seat)<Crowd.BENCHES.size():
		var bench: Vector3=Crowd.BENCHES[int(a.seat)]
		var seated:=smoothstep(0.0,0.9,float(a.social_time))*(1.0-smoothstep(float(a.social_duration)-0.9,float(a.social_duration),float(a.social_time)))
		a.pos=(bench+Vector3(0,0,0.68)).lerp(bench,seated)
	if kind in ["chat","chat_wait"]:
		var j:=int(a.social_target)
		if not crowd.pair_valid(i,j):
			a.social_time=a.social_duration
		else:
			crowd.face_point(a,crowd.agents[j].pos,dt)
			if kind=="chat":
				if Vector3(a.pos).distance_to(Vector3(crowd.agents[j].pos))>2.6:
					a.social_time=a.social_duration
				elif int(l.chat_turn)>=1 and float(a.social_time)>=float(a.get("chat_next",3.1)):
					var turn:=int(l.chat_turn)
					if turn>=6:
						a.social_time=a.social_duration
					else:
						var speaker:=i if turn%2==0 else j
						var listener:=j if speaker==i else i
						crowd.agents[listener].speech_left=0.0
						var line:=Crowd.Conversation.paired_line(int(a.get("chat_topic",0)),turn,crowd.profiles[i],crowd.profiles[j],int(l.chat_count),Crowd.Life.roll(crowd.agents[speaker].life))
						var hold:=Crowd.Conversation.duration(line)
						crowd.say(speaker,line,hold)
						a.chat_next=float(a.social_time)+hold+0.38
						l.chat_turn=turn+1
	elif kind in ["coach","spectate"]:
		var j:=int(l.observed)
		if j<0 or j>=crowd.agents.size() or (str(crowd.agents[j].phase) not in ["train","failed","fall"] and not (str(crowd.agents[j].phase)=="social" and str(crowd.agents[j].social_kind)=="stretch")) or Vector3(a.pos).distance_to(Vector3(crowd.agents[j].pos))>9.0:
			a.social_time=a.social_duration
		else:
			crowd.face_point(a,crowd.agents[j].pos,dt)
			if float(a.social_time)>=float(l.next_comment):
				var line:= "Тянись плавно, дыши ровно." if str(crowd.agents[j].social_kind)=="stretch" else Crowd.Life.observe_line(p,crowd.profiles[j],crowd.agents[j],l)
				if line!=str(a.speech) and float(a.speech_left)<=0.0:
					crowd.say(i,line)
				l.next_comment=float(a.social_time)+12.0+Crowd.Life.roll(l)*6.0
	elif kind=="watch" and crowd.world_duel_active():
		crowd.face_point(a,Crowd.Layout.center(int(crowd.world_duel.station)),dt)
	if float(a.social_time)>=float(a.social_duration):
		Itinerary.social_done(crowd,i,kind)
		if a.social_kind=="sit" and int(a.seat)>=0 and int(a.seat)<Crowd.BENCHES.size():
			a.pos=Crowd.BENCHES[int(a.seat)]+Vector3(0,0,0.68)
		crowd.release_pair(i)
		a.seat=-1
		a.social_kind=""
		a.phase="rest"
		a.timer=0.5
		l.observed=-1
		# Re-enter the shared quota/fatigue gate after any social action.
		a.timer=1.0+Crowd.Life.roll(l)*2.0

static func tick_parties(crowd: Crowd, dt:float) -> void:
	crowd.party_clock-=dt
	var groups:Dictionary={}
	for i in range(crowd.agents.size()):
		var a:Dictionary=crowd.agents[i]
		var key:int=int(a.get("party_id",0))
		if key>0:
			if not groups.has(key): groups[key]=[]
			groups[key].append(i)
			crowd.party_serial=maxi(crowd.party_serial,key)
	for key in groups:
		var members:Array=groups[key]
		var valid:bool=members.size()>=2 and members.size()<=3
		for i in members:
			var a:Dictionary=crowd.agents[i]
			if str(a.phase)!="social_walk" or str(a.social_kind)!="stroll" or Crowd.Events.reserved(crowd,i) or crowd.talk_busy(i):
				valid=false
		if not valid:
			for i in members: crowd.agents[i].erase("party_id")
		else:
			return
	if crowd.party_clock>0.0: return
	crowd.party_clock=90.0+randf()*90.0
	for i in range(crowd.agents.size()):
		if not crowd.can_chat(i) or str(crowd.agents[i].phase)!="rest" or Crowd.on_south_court(crowd.agents[i].pos): continue
		var members:Array=[i]
		for j in range(i+1,crowd.agents.size()):
			if not crowd.can_chat(j) or str(crowd.agents[j].phase)!="rest" or Crowd.on_south_court(crowd.agents[j].pos): continue
			if Vector3(crowd.agents[i].pos).distance_to(crowd.agents[j].pos)>3.5: continue
			if Crowd.Life.match_score(crowd.profiles[i],crowd.profiles[j],crowd.agents[i].life,j,Vector3(crowd.agents[i].pos).distance_to(crowd.agents[j].pos))>6.0: continue
			members.append(j)
			if members.size()>=3: break
		if members.size()<2: continue
		if members.size()==3 and randf()<0.65: members.pop_back()
		var destination:Vector3=crowd.stroll_point(i)
		if Crowd.on_south_court(destination): continue
		var plans:Array=[]
		for k in range(members.size()):
			var goal:Vector3=crowd.safe_destination(destination+Vector3(float(k)*1.25,0,0))
			if Crowd.on_south_court(goal): break
			var path_points:Array=crowd.route(crowd.agents[members[k]].pos,goal)
			if path_points.is_empty(): break
			plans.append(path_points)
		if plans.size()!=members.size(): continue
		crowd.party_serial+=1
		for k in range(members.size()):
			var a:Dictionary=crowd.agents[members[k]]
			a.party_id=crowd.party_serial
			a.path=plans[k]
			a.station=-1
			a.phase="social_walk"
			a.social_kind="stroll"
			a.social_duration=3.0
			a.social_time=0.0
			a.speed=0.0
		return
