extends Node3D
const Origins = preload("res://npc_origins.gd")
const Wire=preload("res://arena_wire.gd")
const District = preload("res://district_map.gd")
const Population=preload("res://district_population.gd")
const Relations=preload("res://arena_relationships.gd")
const Life=preload("res://npc_life.gd")
const Conflict=preload("res://npc_conflict.gd")
const Events=preload("res://district_events.gd")
const Gangs=preload("res://gang_system.gd")
const Bout=preload("res://arena_bout.gd")
const Athlete=preload("res://athlete.gd")
const Cosmetics=preload("res://cosmetic_catalog.gd")
const Audio=preload("res://combat_audio.gd")
const FightFX=preload("res://combat_fx.gd")
const CENTERS=Wire.CENTERS
const CAPACITY=2
const SEATS=10
const SEAT_RADIUS=1.0
var game: Node
var slots: Array=[{},{}]
var bouts: Dictionary={}
var cup_slots: Dictionary={}
var proxies: Dictionary={}
var proxy_effects: Array=[null,null]
var pending: Dictionary={}
# Ignore obsolete server echoes of a lease we have already released.
var released_tokens: Dictionary={}
var bout_tokens: Dictionary={}
var serial:=0
var request_clock:=0.0
var schedule_clock:=3.0
var network_clock:=0.0
var audience_clock:=0.0
var signs: Array[Label3D]=[]
var rng:=RandomNumberGenerator.new()
var audio: Audio
var last_events: Dictionary={}
var audience_counts: Array=[0,0]
var automatic:=true
var previous_authority:=false
var travel_pair: Array=[]
var travel_left:=0.0
var travel_reason:=-1
var travel_ranked:=false
const RANKED_REST_MIN=150.0
const RANKED_REST_MAX=240.0
var argument: Dictionary={}
var conflict_clock:=12.0

func setup(owner: Node) -> void:
	game=owner
	rng.randomize()
	audio=Audio.new()
	add_child(audio)
	for i in range(CAPACITY):
		var label:=Label3D.new()
		label.layers = District.GUIDE_LAYER
		label.position=CENTERS[i]+Vector3(0,2.65,-2.8)
		label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size=42
		label.pixel_size=0.005
		label.outline_size=8
		add_child(label)
		signs.append(label)
		var ring:=MeshInstance3D.new()
		var mesh:=ImmediateMesh.new()
		var mat:=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color=Color("#ece9db")
		mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP,mat)
		for j in range(65):
			var angle:=TAU*float(j)/64.0
			mesh.surface_add_vertex(Vector3(cos(angle)*Wire.RADIUS,0.055,sin(angle)*Wire.RADIUS))
		mesh.surface_end()
		ring.mesh=mesh
		ring.position=CENTERS[i]
		ring.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)

func online() -> bool:
	return is_instance_valid(game.online_connection)

func role() -> String:
	return str(game.online_connection.role) if online() else "solo"

func occupied() -> int:
	return int(not slots[0].is_empty())+int(not slots[1].is_empty())

func free_slot() -> int:
	for i in range(CAPACITY):
		if slots[i].is_empty():
			return i
	return -1

func npc_slot(id: int) -> int:
	for i in range(CAPACITY):
		if id in slots[i].get("ids",[]):
			return i
	return -1

func player_slot(who: String) -> int:
	for i in range(CAPACITY):
		if (str(slots[i].get("owner",""))==who and str(slots[i].get("kind",""))=="player") or (str(slots[i].get("kind",""))=="party" and who in slots[i].get("members",[])):
			return i
	return -1

func request(kind: String,ids: Array,mode: String="practice") -> int:
	if kind not in ["player","npc","cup"] or ids.size()!=(1 if kind=="player" else 2) or (ids.size()==2 and ids[0]==ids[1]):
		return -1
	if not pending.is_empty() or free_slot()<0:
		return -1
	for id in ids:
		if int(id)<0 or int(id)>=Population.COUNT or npc_slot(int(id))>=0 or game.npc_crowd.talk_busy(int(id)) or id in Gangs.view(game.npc_crowd).get("ids",[]):
			return -1
	if kind=="player" and player_slot(role())>=0:
		return -1
	serial+=1
	if online():
		pending={"request":serial,"kind":kind,"ids":ids.duplicate(),"mode":mode}
		request_clock=5.0
		if game.online_connection.send({"type":"arena_claim","request":serial,"kind":kind,"ids":ids,"mode":mode})!=OK:
			pending.clear()
			return -1
		return -2
	var slot:=free_slot()
	slots[slot]={"owner":role(),"kind":kind,"mode":mode,"ids":ids.duplicate(),"token":str(serial),"frame":[],"event":0,"pulse":0}
	return slot

func request_player(id: int,mode: String) -> int:
	if id in travel_pair or id in Gangs.view(game.npc_crowd).get("ids",[]): return -1
	return request("player",[id],mode)

func release(slot: int) -> void:
	if slot<0 or slot>=CAPACITY or slots[slot].is_empty():
		return
	if online() and str(slots[slot].get("owner",""))!=role():
		return
	if online():
		var token:=str(slots[slot].token)
		released_tokens[token]=true
		game.online_connection.send({"type":"arena_release","slot":slot,"token":token})
	slots[slot]={}
	if is_instance_valid(proxy_effects[slot]):
		proxy_effects[slot].queue_free()
	proxy_effects[slot]=null
	if game.npc_crowd.authority:
		for id in range(game.npc_crowd.agents.size()):
			if int(game.npc_crowd.agents[id].get("arena_ring",-1))==slot:
				game.npc_crowd.clear_arena_spectator(id)
	if bouts.has(slot):
		bouts[slot].dispose()
		bouts.erase(slot)
	bout_tokens.erase(slot)
	cup_slots.erase(slot)

func publish(slot: int,frame: Array,event: int,impact: Array=[]) -> void:
	if slot<0 or slot>=CAPACITY or slots[slot].is_empty():
		return
	var state: Dictionary=slots[slot]
	state.frame=frame
	state.impact=impact.duplicate()
	if event>0:
		state.event=event
		state.pulse=int(state.get("pulse",0))+1
	if online():
		var packet: Dictionary={"type":"arena_frame","slot":slot,"token":str(state.token),"frame":frame,"event":event}
		if event>0 and not impact.is_empty():
			packet.impact=impact
		game.online_connection.send(packet)

func begin_npc(slot: int,pair: Array,kind: String="npc") -> void:
	var reason: int=travel_reason if kind=="npc" and pair==travel_pair else -1
	if kind=="npc":
		clear_travel(false)
	var roster: Array=game.combat.roster()
	if roster.size()!=30:
		release(slot)
		return
	var bout:=Bout.new()
	bout.setup(self,slot,pair,roster,rng.randi(),game.fight_league.rival_skills if kind=="cup" else [])
	bout.dispute_reason=reason
	bout.ranked=kind=="npc" and str(slots[slot].get("mode","practice"))=="ranked"
	bouts[slot]=bout
	bout_tokens[slot]=str(slots[slot].get("token",""))
	if kind=="cup":
		cup_slots[slot]=true
	publish(slot,bout.frame(),0)

func process_replies(dt: float) -> void:
	if not online():
		return
	var net=game.online_connection
	if not net.ready_online:
		for key in bouts.keys():
			bouts[key].dispose()
		bouts.clear()
		bout_tokens.clear()
		released_tokens.clear()
		cup_slots.clear()
		slots=[{},{}]
		pending.clear()
		return
	slots=net.arena_slots.duplicate(true)
	var echoed: Dictionary={}
	for i in range(CAPACITY):
		var token:=str(slots[i].get("token",""))
		if released_tokens.has(token):
			echoed[token]=true
			slots[i]={}
	for token in released_tokens.keys():
		if not echoed.has(token):
			released_tokens.erase(token)
	for reply in net.arena_replies:
		var slot:=int(reply.get("slot",-1))
		if pending.is_empty() or int(reply.get("request",-1))!=int(pending.request):
			if slot>=0 and slot<CAPACITY:
				var token:=str(reply.get("token",""))
				released_tokens[token]=true
				net.send({"type":"arena_release","slot":slot,"token":token})
				if str(slots[slot].get("token",""))==token:
					slots[slot]={}
			continue
		var action:=pending.duplicate(true)
		pending.clear()
		if slot<0 or slot>=CAPACITY:
			if str(action.kind)=="npc":
				clear_travel()
			game.combat.tell("Арена занята или соперник уже в бою.")
			continue
		var accepted: Dictionary=reply.get("state",{})
		var token:=str(accepted.get("token",""))
		var revision:=int(reply.get("revision",-1))
		# A reply can arrive behind a newer lease snapshot (timeout/reassignment).
		# Never start a bout from an already released or replaced token.
		if token.is_empty() or str(accepted.get("owner",""))!=role() or (revision>=0 and net.arena_revision>=revision and str(net.arena_slots[slot].get("token",""))!=token):
			if str(action.kind)=="npc":
				clear_travel()
			game.combat.tell("Ринг уже освобождён. Повтори вызов.")
			continue
		slots[slot]=accepted.duplicate(true)
		# A reply is itself authoritative up to its revision, even if the
		# following arena_state has not been consumed in this render frame.
		if not reply.has("slots") and revision>=net.arena_revision:
			net.arena_slots[slot]=accepted.duplicate(true)
		if str(action.kind)=="player":
			if not game.combat.start(int(action.ids[0]),str(action.mode),slot):
				release(slot)
		else:
			begin_npc(slot,action.ids,str(action.kind))
	net.arena_replies.clear()
	if not pending.is_empty():
		request_clock-=dt
		if request_clock<=0.0:
			if str(pending.get("kind",""))=="npc":
				clear_travel()
			pending.clear()
			game.combat.tell("Не удалось забронировать ринг.")
	for key in bouts.keys():
		if slots[int(key)].is_empty() or str(slots[int(key)].get("owner"))!=role() or str(slots[int(key)].get("token",""))!=str(bout_tokens.get(key,"")):
			bouts[key].dispose()
			bouts.erase(key)
			bout_tokens.erase(key)
			cup_slots.erase(key)

func npc_candidates() -> Array:
	var crowd=game.npc_crowd
	var pool: Array=[]
	for i in range(crowd.agents.size()):
		var a: Dictionary=crowd.agents[i]
		var p: Dictionary=crowd.profiles[i]
		if Events.reserved(crowd,i) or Gangs.reserved(crowd,i) or Gangs.due(crowd,i) or npc_slot(i)>=0 or crowd.talk_busy(i) or bool(a.get("away",false)) or int(a.get("station",-1))>=0 or int(a.get("arena_ring",-1))>=0 or str(a.phase) not in ["rest","social","social_walk"] or str(a.social_kind) in ["sit","chat","chat_wait"]:
			continue
		if crowd.world_duel_active() and int(crowd.world_duel.id)==i:
			continue
		var interested: bool=str(p.get("home","")) in ["boxing","west_gang","east_gang","arena"] or i in [1,2,4]
		if interested and Life.fatigue(p)<42.0 and float(a.get("arena_cooldown",0.0))<=0.0 and str(a.social_kind) not in ["arena_prepare","argument"] and Vector3(a.pos).distance_to(Vector3(0,0,48))<38.0:
			pool.append(i)
	pool.sort_custom(func(a,b):
		return Vector3(crowd.agents[int(a)].pos).distance_to(Vector3(0,0,48))<Vector3(crowd.agents[int(b)].pos).distance_to(Vector3(0,0,48)))
	return pool

func schedule() -> void:
	if not pending.is_empty() or free_slot()<0:
		return
	if game.fight_league.waiting_for_pairs():
		for pair in game.fight_league.live_pairs():
			if npc_slot(int(pair[0]))>=0 or npc_slot(int(pair[1]))>=0 or game.npc_crowd.talk_busy(int(pair[0])) or game.npc_crowd.talk_busy(int(pair[1])):
				continue
			var slot:=request("cup",pair)
			if slot>=0:
				begin_npc(slot,pair,"cup")
			return
		return
	if not automatic or not game.npc_crowd.authority or Events.cup_active(game.npc_crowd) or Gangs.active(game.npc_crowd):
		return
	var pool:=npc_candidates()
	if pool.size()<2:
		return
	if not travel_pair.is_empty() or not argument.is_empty():
		return
	# Occasional sign-up, rather than a constant fight factory.
	if rng.randf()>0.55:
		return
	var first: int=int(pool[rng.randi_range(0,pool.size()-1)])
	var rival: int=-1
	var best: float=INF
	var roster: Array=game.npc_crowd.profiles
	for candidate in pool:
		var id:=int(candidate)
		if id==first:
			continue
		var distance:=Vector3(game.npc_crowd.agents[id].pos).distance_to(Vector3(0,0,48))
		var gap:=absi(Relations.elo(roster[first])-Relations.elo(roster[id]))
		var score: float=float(gap)*0.12+distance*0.35+Relations.rematch_weight(roster[first],id)+rng.randf_range(0.0,6.0)
		if score<best:
			best=score
			rival=id
	if rival>=0:
		plan_travel([first,rival],-1,true)

func clear_travel(aborted: bool=true) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.npc_crowd):
		travel_pair.clear()
		return
	for id in travel_pair:
		var a: Dictionary=game.npc_crowd.agents[int(id)]
		if aborted:
			a.arena_cooldown=maxf(15.0,float(a.get("arena_cooldown",0.0)))
		a.erase("arena_walk_stall")
		a.erase("arena_walk_time")
		if str(a.get("social_kind",""))=="arena_prepare":
			a.phase="rest"
			a.social_kind=""
			a.path=[]
			a.speed=0.0
			a.timer=2.0
	travel_pair.clear()
	travel_left=0.0
	travel_reason=-1
	travel_ranked=false

func plan_travel(pair: Array,reason: int=-1,ranked: bool=false) -> bool:
	if pair.size()!=2 or pair[0]==pair[1] or not travel_pair.is_empty():
		return false
	var crowd=game.npc_crowd
	for id in pair:
		if int(id)<0 or int(id)>=crowd.agents.size() or npc_slot(int(id))>=0 or crowd.talk_busy(int(id)):
			return false
		var a: Dictionary=crowd.agents[int(id)]
		if Gangs.reserved(crowd,int(id)) or Events.reserved(crowd,int(id)) or bool(a.get("away",false)) or int(a.station)>=0 or str(a.phase) not in ["rest","social","social_walk"] or (crowd.world_duel_active() and int(crowd.world_duel.id)==int(id)):
			return false
	# Use a dedicated waiting area outside both spectator rows.
	var targets: Array=[Vector3(-6.3,0,47.3),Vector3(-6.3,0,48.7)]
	var paths: Array=[]
	var reserved_targets: Array=[]
	for i in range(2):
		var id:=int(pair[i])
		var available: Variant=crowd.arena_free_destination(id,crowd.safe_destination(targets[i]),reserved_targets)
		if available==null: return false
		var destination: Vector3=available
		reserved_targets.append(destination)
		var path: Array=crowd.route(crowd.agents[id].pos,destination)
		if path.is_empty() or Vector3(path[-1]).distance_to(destination)>0.12:
			return false
		paths.append(path)
	travel_pair=pair.duplicate()
	travel_reason=reason
	travel_ranked=ranked and reason<0
	travel_left=85.0 if reason>=0 else 55.0
	for i in range(2):
		var id:=int(pair[i])
		var a: Dictionary=crowd.agents[id]
		crowd.release_pair(id)
		crowd.clear_arena_spectator(id)
		a.seat=-1
		a.station=-1
		a.path=paths[i]
		a.phase="social_walk"
		a.social_kind="arena_prepare"
		a.erase("arena_walk_stall")
		a.erase("arena_walk_time")
		a.social_duration=90.0 if reason>=0 else 60.0
		a.social_time=0.0
		a.speed=0.0
		a.life.look_left=0.0
		crowd.say(id,"На ринге разберёмся!" if reason>=0 else ("Записался на рейтинговый бой." if travel_ranked else "Встречаемся на арене!"))
	return true

func advance_travel(dt: float) -> void:
	if travel_pair.is_empty():
		return
	travel_left-=dt
	if not game.npc_crowd.authority or travel_left<=0.0:
		clear_travel()
		return
	var ready:=true
	for id in travel_pair:
		var a: Dictionary=game.npc_crowd.agents[int(id)]
		if npc_slot(int(id))>=0 or str(a.social_kind)!="arena_prepare":
			clear_travel()
			return
		ready=ready and str(a.phase)=="social" and a.path.is_empty()
	if ready and free_slot()>=0 and pending.is_empty():
		var pair:=travel_pair.duplicate()
		var slot:=request("npc",pair,"ranked" if travel_ranked else "practice")
		if slot>=0:
			begin_npc(slot,pair)
		elif slot==-1:
			clear_travel()

func record_bout(b: Bout) -> void:
	if b.recorded or not b.finished or not game.npc_crowd.authority or b.winner not in b.ids:
		return
	b.recorded=true
	var crowd=game.npc_crowd
	Relations.remember_result(crowd.profiles,b.ids,b.fighters,b.winner)
	if b.ranked:
		var delta:=Relations.rated_result(crowd.profiles,b.ids,b.winner)
		for id in b.ids:
			crowd.say(int(id),"%+d ELO · %d" % [delta if int(id)==b.winner else -delta,Relations.elo(crowd.profiles[int(id)])],4.0)
	for side in range(2):
		crowd.profiles[int(b.ids[side])].face_damage=b.actors[side].anatomical_model.face_damage.duplicate()
	if b.dispute_reason>=0:
		for id in b.ids:
			var other: int=int(b.ids[1] if id==b.ids[0] else b.ids[0])
			var relation:=Relations.relation(crowd.profiles[int(id)],other)
			relation.grudge=clampf(float(relation.get("grudge",0.0))+(-8.0 if int(id)==b.winner else 3.0),0.0,100.0)
			crowd.say(int(id),"Ладно, всё, разобрались." if int(id)==b.winner else "Ещё увидимся.",4.0)
	Events.record_arena(crowd,b.ids,b.winner)
	Gangs.record_bout(crowd,b.ids,b.winner)
	for id in b.ids:
		crowd.agents[int(id)].arena_cooldown=rng.randf_range(RANKED_REST_MIN,RANKED_REST_MAX) if b.ranked else 75.0+float(int(id)%5)*8.0
	# The authoritative NPC roster is already persisted and replicated to every
	# co-op client. Keep one bounded public ledger there so the Arena tab can
	# show NPC-vs-NPC bouts as well as the viewer's personal league history.
	if not crowd.profiles.is_empty() and crowd.profiles[0] is Dictionary:
		var history: Array=crowd.profiles[0].get("arena_history",[])
		history.append({
			"time":Time.get_datetime_string_from_system(false,true),
			"a":int(b.ids[0]),"b":int(b.ids[1]),"winner":int(b.winner),
			"mode":"ranked" if b.ranked else "practice",
			"seconds":clampi(roundi(b.clock),0,90),
			"hits":[int(b.fighters[0].hits),int(b.fighters[1].hits)]
		})
		while history.size()>160:
			history.pop_front()
		crowd.profiles[0].arena_history=history
	crowd.persist()

func spectator_point(slot: int,seat: int) -> Vector3:
	var side: float=-1.0 if seat<5 else 1.0
	return CENTERS[slot]+Vector3(side*(3.8+float(seat%2)*0.70),0,-1.9+float(seat%5)*0.95)

func spectator_destination_free(crowd: Node,id: int,dest: Vector3) -> bool:
	if crowd.ring_blocked(dest,Wire.RADIUS+0.60) or game.walk_blocked(dest):
		return false
	for j in range(crowd.agents.size()):
		if j==id: continue
		var other: Dictionary=crowd.agents[j]
		if dest.distance_to(Vector3(other.pos))<SEAT_RADIUS:
			return false
		if not other.path.is_empty() and dest.distance_to(Vector3(other.path[-1]))<SEAT_RADIUS:
			return false
	for point in crowd.human_points.values():
		if dest.distance_to(Vector3(point))<SEAT_RADIUS:
			return false
	return true

func interested(p: Dictionary,id: int) -> bool:
	return str(p.get("home","")) in ["boxing","west_gang","east_gang","arena"] or (id%3!=0 and int(p.get("style",0))!=0) or id%7==0

func update_audience() -> void:
	var crowd=game.npc_crowd
	if not crowd.authority:
		return
	var taken: Array=[[],[]]
	for i in range(crowd.agents.size()):
		var a: Dictionary=crowd.agents[i]
		var slot:=int(a.get("arena_ring",-1))
		if slot>=0:
			var seat:=int(a.get("arena_seat",-1))
			if slot>=CAPACITY or slots[slot].is_empty() or npc_slot(i)>=0 or seat<0 or seat>=SEATS or seat in taken[slot] or crowd.talk_busy(i) or str(a.phase) not in ["social","social_walk"] or str(a.social_kind)!="watch":
				crowd.clear_arena_spectator(i)
			elif str(a.phase)=="social" and Vector3(a.pos).distance_to(spectator_point(slot,seat))>0.65:
				# A legacy or redirected route may report arrival at the wrong point.
				crowd.clear_arena_spectator(i)
			else:
				taken[slot].append(seat)
				if str(a.phase)=="social":
					var pulse:=int(slots[slot].get("pulse",0))
					if pulse!=int(a.get("arena_pulse",-1)) and int(slots[slot].get("event",0))>0:
						a.arena_pulse=pulse
						var event:=int(slots[slot].event)
						if event==1 and (float(a.get("arena_emote_left",0.0))>0.0 or posmod(i*7+pulse,5)>=2):
							continue
						var choice: int=(i+pulse)%4
						a.arena_emote= "surprise" if event==2 else ("clap" if event==3 else ["cheer","clap","raise","tense"][choice])
						a.arena_emote_left=2.2
						var ids: Array=slots[slot].get("ids",[])
						var favorite: int=-1
						var best: float=-1.0
						for id in ids:
							var value:=Relations.preference(crowd.profiles[i],crowd.profiles[int(id)],int(id))
							if value>best:
								best=value
								favorite=int(id)
						var line: String="Вот это бой!" if event==2 else ("Браво!" if event==3 else ["Давай!","Хорошо!","Вперёд!","Ох!"][choice])
						if event==1 and favorite>=0 and best>0.0:
							line="Давай, %s!"%Origins.display_name(crowd.profiles[favorite],favorite)
						if float(a.speech_left)<=0.0 and str(a.speech)!=line and (event!=1 or posmod(i+pulse,3)==0):
							crowd.say(i,line)
	for slot in range(CAPACITY):
		if slots[slot].is_empty():
			continue
		for i in range(crowd.agents.size()):
			if taken[slot].size()>=SEATS:
				break
			var a: Dictionary=crowd.agents[i]
			if Events.reserved(crowd,i) or Events.cup_member(crowd,i) or Gangs.reserved(crowd,i) or int(a.get("arena_ring",-1))>=0 or float(a.get("arena_spectator_cooldown",0.0))>0.0 or npc_slot(i)>=0 or crowd.talk_busy(i) or int(a.station)>=0 or bool(a.away) or str(a.phase) not in ["rest","social"] or str(a.social_kind) in ["sit","chat","chat_wait","player_chat","invite","arena_prepare","argument"] or float(a.get("collision_fall",-1.0))>=0.0 or not interested(crowd.profiles[i],i):
				continue
			if crowd.world_duel_active() and int(crowd.world_duel.id)==i:
				continue
			if Vector3(a.pos).distance_to(CENTERS[slot])>32.0:
				continue
			for seat in range(SEATS):
				if seat in taken[slot]:
					continue
				var dest:=spectator_point(slot,seat)
				if not spectator_destination_free(crowd,i,dest):
					continue
				if crowd.social_route(i,dest,"watch",120.0):
					if a.path.is_empty() or Vector3(a.path[-1]).distance_to(dest)>0.12:
						a.path=[]
						a.phase="rest"
						a.social_kind=""
						a.speed=0.0
						a.timer=2.0
						continue
					a.arena_ring=slot
					a.erase("arena_walk_stall")
					a.erase("arena_walk_time")
					a.life.look_left=0.0
					a.arena_seat=seat
					a.arena_emote=""
					a.arena_emote_left=0.0
					a.arena_pulse=int(slots[slot].get("pulse",0))
					taken[slot].append(seat)
					break
			if int(a.get("arena_ring",-1))<0:
				a.arena_spectator_cooldown=8.0
	audience_counts=[taken[0].size(),taken[1].size()]

func begin_argument(pair: Array,reason: int,roll: float=-1.0) -> bool:
	if not game.npc_crowd.authority or not argument.is_empty() or pair.size()!=2 or pair[0]==pair[1] or reason<0 or reason>=Conflict.CAUSES.size():
		return false
	var crowd=game.npc_crowd
	var i:=int(pair[0])
	var j:=int(pair[1])
	if Gangs.reserved(crowd,i) or Gangs.reserved(crowd,j) or Gangs.due(crowd,i) or Gangs.due(crowd,j) or not Conflict.available(crowd,i) or not Conflict.available(crowd,j) or npc_slot(i)>=0 or npc_slot(j)>=0 or i in travel_pair or j in travel_pair:
		return false
	if Vector3(crowd.agents[i].pos).distance_to(Vector3(crowd.agents[j].pos))>2.6 or not crowd.clear_view(crowd.agents[i].pos,crowd.agents[j].pos):
		return false
	var sample: float=rng.randf() if roll<0.0 else roll
	argument={"ids":[i,j],"reason":reason,"elapsed":0.0,"replied":false,"escalates":sample<Conflict.chance(crowd.profiles[i],crowd.profiles[j],i,j,reason)}
	for id in [i,j]:
		crowd.release_pair(id)
	for id in [i,j]:
		var a: Dictionary=crowd.agents[id]
		a.phase="social"
		a.social_kind="argument"
		a.social_duration=12.0
		a.social_time=0.0
		a.social_target=j if id==i else i
		a.path=[]
		a.speed=0.0
		a.speech_left=0.0
		a.life.look_left=0.0
		a.conflict_cooldown=95.0+float(id%5)*12.0
	crowd.say(i,Conflict.OPENERS[reason],2.7)
	return true

func clear_argument() -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.npc_crowd):
		argument.clear()
		return
	for id in argument.get("ids",[]):
		var a: Dictionary=game.npc_crowd.agents[int(id)]
		if str(a.social_kind)=="argument":
			a.phase="rest"
			a.social_kind=""
			a.social_target=-1
			a.path=[]
			a.speed=0.0
			a.timer=4.0
	argument.clear()

func advance_argument(dt: float) -> void:
	if argument.is_empty():
		return
	var crowd=game.npc_crowd
	if not crowd.authority:
		clear_argument()
		return
	var ids: Array=argument.ids
	var i:=int(ids[0])
	var j:=int(ids[1])
	for id in ids:
		if npc_slot(int(id))>=0 or str(crowd.agents[int(id)].social_kind)!="argument":
			clear_argument()
			return
	var a: Dictionary=crowd.agents[i]
	var b: Dictionary=crowd.agents[j]
	if Vector3(a.pos).distance_to(Vector3(b.pos))>3.0:
		clear_argument()
		return
	crowd.face_point(a,b.pos,dt)
	crowd.face_point(b,a.pos,dt)
	argument.elapsed=float(argument.elapsed)+dt
	if float(argument.elapsed)>=2.3 and not bool(argument.replied):
		argument.replied=true
		a.speech_left=0.0
		crowd.say(j,Conflict.REPLIES[int(argument.reason)],2.8)
	if float(argument.elapsed)<5.4:
		return
	var reason:=int(argument.reason)
	var escalates: bool=bool(argument.escalates) and travel_pair.is_empty() and not game.fight_league.waiting_for_pairs() and Life.fatigue(crowd.profiles[i])<45.0 and Life.fatigue(crowd.profiles[j])<45.0
	clear_argument()
	var booked: bool=escalates and plan_travel(ids,reason)
	Relations.remember_dispute(crowd.profiles,ids,reason,booked)
	if not booked:
		crowd.say(i,"Ладно, проехали.",3.5)
		crowd.say(j,"Вот и всё, без драмы.",3.5)
	crowd.persist()

func conflict_tick(dt: float) -> void:
	if not game.npc_crowd.authority:
		if not argument.is_empty():
			clear_argument()
		return
	advance_argument(dt)
	if not automatic or not argument.is_empty():
		return
	conflict_clock-=dt
	if conflict_clock>0.0:
		return
	conflict_clock=rng.randf_range(11.0,19.0)
	if rng.randf()>0.58:
		return
	var pair: Array=Conflict.pick(game.npc_crowd,rng)
	if pair.size()==3:
		begin_argument(pair.slice(0,2),int(pair[2]))

func upcoming_pair(roster: Array) -> Array:
	var result: Array=[]
	if game.npc_crowd.authority:
		for id in travel_pair:
			if int(id)<roster.size():
				result.append(Origins.display_name(roster[int(id)],int(id)))
	elif online():
		var checkpoint: Array=game.online_connection.npc_checkpoint
		for i in range(mini(checkpoint.size(),roster.size())):
			if str(checkpoint[i].get("social_kind",""))=="arena_prepare":
				result.append(Origins.display_name(roster[i],i))
	return result

func update_proxies(dt: float) -> void:
	var roster: Array=game.combat.roster()
	var wanted: Dictionary={}
	for slot in range(CAPACITY):
		var s: Dictionary=slots[slot]
		var frame: Array=s.get("frame",[])
		var local: bool=str(s.get("owner",""))==role()
		if s.is_empty():
			if is_instance_valid(proxy_effects[slot]):
				proxy_effects[slot].queue_free()
			proxy_effects[slot]=null
			signs[slot].text="РИНГ %d · СВОБОДЕН" % (slot+1)
			if slot==free_slot():
				var upcoming:=upcoming_pair(roster)
				if upcoming.size()==2:
					signs[slot].text+="\nЗапись: %s — %s"%[upcoming[0],upcoming[1]]
			continue
		var names: Array=[]
		if str(s.kind)=="player":
			names.append("Ты" if local else "Друг")
		elif str(s.kind)=="party":
			for member in s.get("members",[]):
				names.append("Ты" if str(member)==role() else "Друг")
		for id in s.ids:
			names.append(Origins.display_name(roster[int(id)],int(id)) if int(id)<roster.size() else "NPC")
		signs[slot].text="РИНГ %d · %s" % [slot+1," — ".join(names)]
		if str(s.kind)=="party":
			signs[slot].text="РИНГ %d · %s · КОМАНДНЫЙ БОЙ"%[slot+1,str(s.mode)]
		if str(s.get("mode",""))=="ranked" and str(s.kind)=="npc":
			signs[slot].text+="\nРЕЙТИНГ · ELO"
		if frame.size()==2:
			signs[slot].text+="\n%d%%  /  %d%%" % [roundi(float(frame[0][4])*100.0),roundi(float(frame[1][4])*100.0)]
		if local:
			if is_instance_valid(proxy_effects[slot]):
				proxy_effects[slot].queue_free()
			proxy_effects[slot]=null
			continue
		for i in range(frame.size()):
			var f: Array=frame[i]
			if f.size() not in [9,10,11,12] or not f[5] is Array or not f[5].size() in Wire.POSE_SIZES:
				continue
			var key: String="%d:%d:%s" % [slot,i,str(s.get("token",""))]
			wanted[key]=true
			if not proxies.has(key):
				var a:=Athlete.new()
				add_child(a)
				a.position=Vector3(float(f[1]),0,float(f[2]))
				a.rotation.y=float(f[3])
				a.anatomical_model.set_face_identity(int(f[0]))
				a.anatomical_model.set_hairstyle(int(f[7]))
				a.anatomical_model.set_outfit(f[8])
				a.set_height_cm(f[10] if f.size()>=11 else 178)
				proxies[key]=a
			var actor: Node3D=proxies[key]
			actor.anatomical_model.set_face_damage(f[9] if f.size()>=10 else [])
			if f.size()>=12:
				actor.anatomical_model.set_physique_packet(f[11],f[6])
			var k:=1.0-exp(-dt*17.0)
			actor.position=actor.position.lerp(Vector3(float(f[1]),0,float(f[2])),k)
			actor.rotation.y=lerp_angle(actor.rotation.y,float(f[3]),k)
			var pose:=Wire.unpack(f[5])
			var blended: Dictionary=actor.blend_targets(actor.last_pose,pose,k)
			blended.gait=Wire.blend_gait(actor.last_pose.get("gait",{}),pose.get("gait",{}),k)
			actor.draw_targets(blended,f[6],-1,0,0.0)
			actor.show_weights(-1,0.0,Vector3.ZERO,Vector3.ZERO,false)
		var pulse:=int(s.get("pulse",0))
		var key:=str(s.get("token",""))
		if pulse>int(last_events.get(key,0)):
			last_events[key]=pulse
			audio.play("ko" if int(s.event)>=2 else "quick",CENTERS[slot]+Vector3.UP,-12.0,1)
			var impact: Array=s.get("impact",[])
			if impact.size()==10:
				if not is_instance_valid(proxy_effects[slot]):
					proxy_effects[slot]=FightFX.new()
					add_child(proxy_effects[slot])
				var point:=Vector3(float(impact[0]),float(impact[1]),float(impact[2]))
				var normal:=Vector3(float(impact[3]),float(impact[4]),float(impact[5])).normalized()
				var is_finish: bool=int(impact[6])==1
				var heavy: bool=int(impact[7])==1
				var knockout: bool=int(impact[8])==1
				var strike_index: int=int(impact[9])
				if is_finish:
					proxy_effects[slot].finish_burst(point,knockout,normal,strike_index)
				else:
					proxy_effects[slot].hit(point,normal,heavy,knockout)
		if is_instance_valid(proxy_effects[slot]):
			proxy_effects[slot].step(dt)
	for key in proxies.keys():
		if not wanted.has(key):
			proxies[key].hide()
			proxies[key].queue_free()
			proxies.erase(key)
	if last_events.size()>64:
		last_events.clear()

func sync_crowd_visibility() -> void:
	var crowd=game.npc_crowd
	for i in range(crowd.actors.size()):
		var actor= crowd.actors[i]
		if not is_instance_valid(actor): continue
		var data: Dictionary=crowd.agents[i] if crowd.authority and i<crowd.agents.size() else {}
		if not crowd.authority and online() and i<game.online_connection.npc_checkpoint.size():
			data=game.online_connection.npc_checkpoint[i]
		if data.is_empty(): continue
		actor.visible=npc_slot(i)<0 and not bool(data.get("arena_fighting",false)) and not bool(data.get("gang_fighting",false)) and not bool(data.get("away",false))

func tick(dt: float) -> void:
	if not game.session_ready:
		return
	process_replies(dt)
	if game.npc_crowd.authority and not previous_authority:
		# An interrupted approach is not a recorded match. Free stale walkers.
		for i in range(game.npc_crowd.agents.size()):
			if str(game.npc_crowd.agents[i].get("social_kind",""))=="arena_prepare" and i not in travel_pair:
				travel_pair.append(i)
		clear_travel()
		# An argument from the previous authority must not strand either resident.
		for a in game.npc_crowd.agents:
			if str(a.social_kind)=="argument":
				a.phase="rest"
				a.social_kind=""
				a.social_target=-1
				a.timer=2.0
		argument.clear()
	previous_authority=game.npc_crowd.authority
	advance_travel(dt)
	conflict_tick(dt)
	audio.set_muted(game.courtyard_audio.muted)
	for key in bouts.keys():
		var b: Bout=bouts[key]
		var remaining:=minf(dt,0.12)
		while remaining>0.00001:
			var t:=minf(remaining,1.0/60.0)
			b.step(t)
			remaining-=t
		if b.finished:
			record_bout(b)
			if cup_slots.has(key) and game.fight_league.resolve_live_pair(b.ids,b.winner,game.combat.roster()):
				game.save_game()
				schedule_clock=0.1
			release(int(key))
			continue
	network_clock+=dt
	if network_clock>=0.10:
		network_clock=0.0
		for key in bouts.keys():
			var b: Bout=bouts[key]
			if b.event>0:
				audio.play("ko" if b.event>=2 else "quick",CENTERS[int(key)]+Vector3.UP,-11.0,1)
			publish(int(key),b.frame(),b.event,b.last_impact)
			b.event=0
			b.last_impact.clear()
		if game.combat.active and game.combat.arena_slot>=0:
			game.combat.publish_arena()
	audience_clock+=dt
	if audience_clock>=0.65:
		audience_clock=0.0
		update_audience()
	schedule_clock-=dt
	if schedule_clock<=0.0:
		schedule_clock=1.0 if game.fight_league.waiting_for_pairs() else (rng.randf_range(20.0,35.0) if occupied()==0 else rng.randf_range(30.0,45.0))
		schedule()
	update_proxies(dt)
	sync_crowd_visibility()

func shutdown() -> void:
	clear_argument()
	clear_travel()
	for i in range(CAPACITY):
		if not slots[i].is_empty() and str(slots[i].get("owner",""))==role():
			release(i)
	pending.clear()
