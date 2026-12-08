extends Node3D
const Wire=preload("res://arena_wire.gd")
const Bout=preload("res://arena_bout.gd")
const Athlete=preload("res://athlete.gd")
const Cosmetics=preload("res://cosmetic_catalog.gd")
const Audio=preload("res://combat_audio.gd")
const CENTERS=Wire.CENTERS
const CAPACITY=2
var game: Node
var slots: Array=[{},{}]
var bouts: Dictionary={}
var cup_slots: Dictionary={}
var proxies: Dictionary={}
var pending: Dictionary={}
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

func setup(owner: Node) -> void:
	game=owner
	rng.randomize()
	audio=Audio.new()
	add_child(audio)
	for i in range(CAPACITY):
		var label:=Label3D.new()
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
		if str(slots[i].get("owner",""))==who and str(slots[i].get("kind",""))=="player":
			return i
	return -1

func request(kind: String,ids: Array,mode: String="practice") -> int:
	if not pending.is_empty() or free_slot()<0:
		return -1
	for id in ids:
		if npc_slot(int(id))>=0 or game.npc_crowd.talk_busy(int(id)):
			return -1
	if kind=="player" and player_slot(role())>=0:
		return -1
	serial+=1
	if online():
		pending={"request":serial,"kind":kind,"ids":ids.duplicate(),"mode":mode}
		request_clock=5.0
		if game.online_connection.send({"type":"arena_claim","request":serial,"kind":kind,"ids":ids})!=OK:
			pending.clear()
			return -1
		return -2
	var slot:=free_slot()
	slots[slot]={"owner":role(),"kind":kind,"ids":ids.duplicate(),"token":str(serial),"frame":[],"event":0,"pulse":0}
	return slot

func request_player(id: int,mode: String) -> int:
	return request("player",[id],mode)

func release(slot: int) -> void:
	if slot<0 or slot>=CAPACITY or slots[slot].is_empty():
		return
	if online():
		game.online_connection.send({"type":"arena_release","slot":slot,"token":str(slots[slot].token)})
	slots[slot]={}
	if bouts.has(slot):
		bouts[slot].dispose()
		bouts.erase(slot)
	cup_slots.erase(slot)

func publish(slot: int,frame: Array,event: int) -> void:
	if slot<0 or slot>=CAPACITY or slots[slot].is_empty():
		return
	var state: Dictionary=slots[slot]
	state.frame=frame
	if event>0:
		state.event=event
		state.pulse=int(state.get("pulse",0))+1
	if online():
		game.online_connection.send({"type":"arena_frame","slot":slot,"token":str(state.token),"frame":frame,"event":event})

func begin_npc(slot: int,pair: Array,kind: String="npc") -> void:
	var roster: Array=game.combat.roster()
	if roster.size()!=30:
		release(slot)
		return
	var bout:=Bout.new()
	bout.setup(self,slot,pair,roster,rng.randi(),game.fight_league.rival_skills if kind=="cup" else [])
	bouts[slot]=bout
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
		cup_slots.clear()
		slots=[{},{}]
		pending.clear()
		return
	slots=net.arena_slots.duplicate(true)
	for reply in net.arena_replies:
		var slot:=int(reply.get("slot",-1))
		if pending.is_empty() or int(reply.get("request",-1))!=int(pending.request):
			if slot>=0:
				net.send({"type":"arena_release","slot":slot,"token":str(reply.get("token",""))})
			continue
		var action:=pending.duplicate(true)
		pending.clear()
		if slot<0:
			game.combat.tell("Арена занята или соперник уже в бою.")
			continue
		slots[slot]=reply.get("state",{}).duplicate(true)
		if str(action.kind)=="player":
			if not game.combat.start(int(action.ids[0]),str(action.mode),slot):
				release(slot)
		else:
			begin_npc(slot,action.ids,str(action.kind))
	net.arena_replies.clear()
	if not pending.is_empty():
		request_clock-=dt
		if request_clock<=0.0:
			pending.clear()
			game.combat.tell("Не удалось забронировать ринг.")
	for key in bouts.keys():
		if slots[int(key)].is_empty() or str(slots[int(key)].get("owner"))!=role():
			bouts[key].dispose()
			bouts.erase(key)
			cup_slots.erase(key)

func npc_candidates() -> Array:
	var crowd=game.npc_crowd
	var pool: Array=[]
	for i in range(crowd.agents.size()):
		var a: Dictionary=crowd.agents[i]
		var p: Dictionary=crowd.profiles[i]
		if npc_slot(i)>=0 or game.npc_crowd.talk_busy(i) or bool(a.get("away",false)) or int(a.get("station",-1))>=0 or int(a.get("arena_ring",-1))>=0 or str(a.phase) not in ["rest","social","social_walk"] or str(a.social_kind) in ["sit","chat","chat_wait"]:
			continue
		if crowd.world_duel_active() and int(crowd.world_duel.id)==i:
			continue
		var interested: bool=str(p.get("home","")) in ["boxing","west_gang","east_gang","arena"] or i in [1,2,4]
		if interested and Vector3(a.pos).distance_to(Vector3(0,0,48))<46.0:
			pool.append(i)
	pool.shuffle()
	return pool

func schedule() -> void:
	if not pending.is_empty() or free_slot()<0:
		return
	if game.fight_league.waiting_for_pairs():
		for pair in game.fight_league.live_pairs():
			if npc_slot(int(pair[0]))>=0 or npc_slot(int(pair[1]))>=0:
				continue
			var slot:=request("cup",pair)
			if slot>=0:
				begin_npc(slot,pair,"cup")
			return
		return
	if not automatic or not game.npc_crowd.authority:
		return
	var pool:=npc_candidates()
	if pool.size()<2:
		return
	var pair:=pool.slice(0,2)
	var slot:=request("npc",pair)
	if slot>=0:
		begin_npc(slot,pair)

func spectator_point(slot: int,seat: int) -> Vector3:
	var side: float=-1.0 if seat<5 else 1.0
	return CENTERS[slot]+Vector3(side*(3.8+float(seat%2)*0.70),0,-1.9+float(seat%5)*0.95)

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
			if slot>=CAPACITY or slots[slot].is_empty() or npc_slot(i)>=0 or str(a.phase) not in ["social","social_walk"]:
				crowd.clear_arena_spectator(i)
			else:
				taken[slot].append(int(a.get("arena_seat",-1)))
				if str(a.phase)=="social":
					var pulse:=int(slots[slot].get("pulse",0))
					if pulse!=int(a.get("arena_pulse",-1)) and int(slots[slot].get("event",0))>0:
						a.arena_pulse=pulse
						var event:=int(slots[slot].event)
						var choice: int=(i+pulse)%4
						a.arena_emote= "surprise" if event==2 else ("clap" if event==3 else ["cheer","clap","raise","tense"][choice])
						a.arena_emote_left=2.2
						crowd.say(i, "Вот это бой!" if event==2 else ("Браво!" if event==3 else ["Давай!","Хорошо!","Вперёд!","Ох!"][choice]))
	for slot in range(CAPACITY):
		if slots[slot].is_empty():
			continue
		for i in range(crowd.agents.size()):
			if taken[slot].size()>=10:
				break
			var a: Dictionary=crowd.agents[i]
			if int(a.get("arena_ring",-1))>=0 or npc_slot(i)>=0 or game.npc_crowd.talk_busy(i) or int(a.station)>=0 or bool(a.away) or str(a.phase) not in ["rest","social"] or str(a.social_kind) in ["sit","chat","chat_wait"] or not interested(crowd.profiles[i],i):
				continue
			if crowd.world_duel_active() and int(crowd.world_duel.id)==i:
				continue
			if Vector3(a.pos).distance_to(CENTERS[slot])>32.0:
				continue
			for seat in range(10):
				if seat in taken[slot]:
					continue
				var dest:=spectator_point(slot,seat)
				if game.walk_blocked(dest):
					continue
				if crowd.social_route(i,dest,"watch",120.0):
					a.arena_ring=slot
					a.arena_seat=seat
					a.arena_emote=""
					a.arena_emote_left=0.0
					a.arena_pulse=int(slots[slot].get("pulse",0))
					taken[slot].append(seat)
				break
	audience_counts=[taken[0].size(),taken[1].size()]

func update_proxies(dt: float) -> void:
	var roster: Array=game.combat.roster()
	var wanted: Dictionary={}
	for slot in range(CAPACITY):
		var s: Dictionary=slots[slot]
		var frame: Array=s.get("frame",[])
		var local: bool=str(s.get("owner",""))==role()
		if s.is_empty():
			signs[slot].text="РИНГ %d · СВОБОДЕН" % (slot+1)
			continue
		var names: Array=[]
		if str(s.kind)=="player":
			names.append("Ты" if local else "Друг")
		for id in s.ids:
			names.append(str(roster[int(id)].get("name","NPC")) if int(id)<roster.size() else "NPC")
		signs[slot].text="РИНГ %d · %s" % [slot+1," — ".join(names)]
		if frame.size()==2:
			signs[slot].text+="\n%d%%  /  %d%%" % [roundi(float(frame[0][4])*100.0),roundi(float(frame[1][4])*100.0)]
		if local:
			continue
		for i in range(frame.size()):
			var f: Array=frame[i]
			if f.size()!=9 or not f[5] is Array or f[5].size()!=30:
				continue
			var key: String="%d:%d:%s" % [slot,i,str(s.get("token",""))]
			wanted[key]=true
			if not proxies.has(key):
				var a:=Athlete.new()
				add_child(a)
				a.position=Vector3(float(f[1]),0,float(f[2]))
				a.rotation.y=float(f[3])
				a.anatomical_model.set_hairstyle(int(f[7]))
				a.anatomical_model.set_outfit(f[8])
				proxies[key]=a
			var actor: Node3D=proxies[key]
			var k:=1.0-exp(-dt*17.0)
			actor.position=actor.position.lerp(Vector3(float(f[1]),0,float(f[2])),k)
			actor.rotation.y=lerp_angle(actor.rotation.y,float(f[3]),k)
			var pose:=Wire.unpack(f[5])
			actor.draw_targets(actor.blend_targets(actor.last_pose,pose,k),f[6],-1,0,0.0)
			actor.show_weights(-1,0.0,Vector3.ZERO,Vector3.ZERO,false)
		var pulse:=int(s.get("pulse",0))
		var key:=str(s.get("token",""))
		if pulse>int(last_events.get(key,0)):
			last_events[key]=pulse
			audio.play("ko" if int(s.event)>=2 else "quick",CENTERS[slot]+Vector3.UP,-12.0,1)
	for key in proxies.keys():
		if not wanted.has(key):
			proxies[key].queue_free()
			proxies.erase(key)
	if last_events.size()>64:
		last_events.clear()

func tick(dt: float) -> void:
	if not game.session_ready:
		return
	process_replies(dt)
	audio.set_muted(game.courtyard_audio.muted)
	for key in bouts.keys():
		var b: Bout=bouts[key]
		var remaining:=minf(dt,0.12)
		while remaining>0.00001:
			var t:=minf(remaining,1.0/60.0)
			b.step(t)
			remaining-=t
		if b.finished:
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
			publish(int(key),b.frame(),b.event)
			b.event=0
		if game.combat.active and game.combat.arena_slot>=0:
			game.combat.publish_arena()
	audience_clock+=dt
	if audience_clock>=0.65:
		audience_clock=0.0
		update_audience()
	schedule_clock-=dt
	if schedule_clock<=0.0:
		schedule_clock=1.0 if game.fight_league.waiting_for_pairs() else (7.0 if occupied()==0 else 15.0)
		schedule()
	update_proxies(dt)

func shutdown() -> void:
	for i in range(CAPACITY):
		if not slots[i].is_empty() and str(slots[i].get("owner",""))==role():
			release(i)
	pending.clear()
