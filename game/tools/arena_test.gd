extends SceneTree
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Wire=preload("res://arena_wire.gd")
const Relations=preload("res://arena_relationships.gd")
const Fighter=preload("res://combat_fighter.gd")
const FaceDamage=preload("res://face_damage.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(v: bool,msg: String) -> void:
	if not v:
		failures+=1
		push_error(msg)
func _run() -> void:
	var dir:="user://arena_test_%d" % OS.get_process_id()
	var store:=Slots.new(dir)
	var g:=Game.new()
	g.slot_index=0
	g.save_store=store
	g.save_game()
	root.add_child(g)
	for i in range(4):
		await process_frame
	g.set_physics_process(false)
	g.set_process(false)
	g.arena.automatic=false
	check(g.combat.clear_circle(Wire.CENTERS[0]) and g.combat.clear_circle(Wire.CENTERS[1]),"both physical rings unobstructed")
	check(Wire.CENTERS[0].distance_to(Wire.CENTERS[1])>2.0*Wire.RADIUS,"rings do not overlap")
	# Real map grid: each crossing must go around, even while rings are empty.
	var crowd: Node=g.npc_crowd
	# Invalid locker coordinates must not trap a free player.
	var original_pos: Vector3=g.athlete.position
	g.athlete.position=g.yard.locker_position
	g.recover_locker_overlap()
	check(not g.walk_blocked(g.athlete.position),"Player exits locker collision")
	g.athlete.position=g.yard.locker_position+Vector3(0,0,-0.76)
	g.open_wardrobe()
	check(g.wardrobe_open,"Wardrobe opens at fitting mat")
	var cancel:=InputEventKey.new()
	cancel.physical_keycode=KEY_ESCAPE
	cancel.pressed=true
	g._input(cancel)
	check(not g.wardrobe_open and not g.wardrobe_panel.visible and not g.yard.locker_view,"Escape releases wardrobe and camera")
	g.athlete.position=original_pos
	for center in Wire.CENTERS:
		check(crowd.grid.is_point_solid(crowd.cell(center)),"Ring centre is forbidden to NPC navigation")
		var from: Vector3=center+Vector3(-5.0,0,0)
		var to: Vector3=center+Vector3(5.0,0,0)
		var path: Array=crowd.route(from,to)
		check(not path.is_empty(),"Walkway connects opposite sides of ring")
		var previous: Vector3=from
		for point in path:
			check(not crowd.ring_segment_blocked(previous,point),"NPC route bypasses ring")
			previous=point
		var safe: Vector3=crowd.safe_destination(center)
		check(not crowd.ring_blocked(safe),"Forbidden destination snaps outside ring")
		var redirected: Array=crowd.route(from,center)
		check(not redirected.is_empty() and not crowd.ring_blocked(Vector3(redirected[-1])),"Route never appends forbidden goal")
	var walker: Dictionary=crowd.agents[5]
	walker.pos=Wire.CENTERS[0]+Vector3(-4.0,0,0)
	walker.path=[Wire.CENTERS[0]+Vector3(4.0,0,0)]
	walker.phase="social_walk"
	walker.speed=3.5
	# A detour round the full fenced ring takes longer than the direct walk.
	for step in range(1200):
		var previous: Vector3=walker.pos
		if crowd.advance_path(5,1.0/60.0,1.5):
			break
		check(not crowd.ring_segment_blocked(previous,walker.pos),"Saved straight route is rerouted at runtime")
	check(Vector3(walker.pos).distance_to(Wire.CENTERS[0]+Vector3(4.0,0,0))<0.3,"Rerouted pedestrian reaches opposite side")
	walker.pos=Wire.CENTERS[0]
	walker.phase="rest"
	walker.path=[]
	crowd.evacuate_ring(5)
	check(not crowd.ring_blocked(walker.pos),"Legacy checkpoint inside ring is repaired")
	var stuck_a: Dictionary=crowd.agents[6]
	var stuck_b: Dictionary=crowd.agents[7]
	stuck_a.pos=Wire.CENTERS[0]
	stuck_b.pos=Wire.CENTERS[0]
	for id in [6,7]:
		crowd.agents[id].phase="rest"
		crowd.agents[id].path=[]
		crowd.evacuate_ring(id)
	check(not crowd.ring_blocked(stuck_a.pos) and not crowd.ring_blocked(stuck_b.pos),"Both overlapping legacy residents are evacuated")
	check(Vector3(stuck_a.pos).distance_to(Vector3(stuck_b.pos))>=1.0,"Ring egress assigns distinct positions")
	# A stationary legacy resident can sit outside the old fence threshold but
	# still inside the larger navigation/body clearance, visibly clipping ropes.
	var edge_saved: Dictionary=crowd.agents[29].duplicate(true)
	for center in Wire.CENTERS:
		var edge_npc: Dictionary=crowd.agents[29]
		edge_npc.pos=Vector3(center)+Vector3(3.5,0,0)
		edge_npc.phase="rest"
		edge_npc.social_kind=""
		edge_npc.station=-1
		edge_npc.path=[]
		crowd.evacuate_ring(29)
		check(not crowd.ring_blocked(Vector3(edge_npc.pos),Wire.RADIUS+0.60),"Idle NPC inside navigation-only fence margin is evacuated")
	crowd.agents[29]=edge_saved
	# The corners of the square fence are outside the combat disk, but are
	# still forbidden to walking NPCs.
	var corner: Vector3=Wire.CENTERS[0]+Vector3(2.9,0,2.9)
	check(crowd.ring_blocked(corner),"Square fence corner is reserved")
	check(crowd.ring_segment_blocked(Wire.CENTERS[0]+Vector3(4,0,2.9),corner),"Corner shortcuts are blocked")
	# Reproduce the reported screenshot: five idle residents piled on one
	# spot beside the fence, not fighting, not navigating.
	var pile:=Vector3(-4.5,0,44.5)
	var saved_agents: Dictionary={}
	for id in [5,6,7,8,9]:
		saved_agents[id]=crowd.agents[id].duplicate(true)
		var resident: Dictionary=crowd.agents[id]
		resident.pos=pile
		resident.phase="rest"
		resident.social_kind=""
		resident.station=-1
		resident.seat=-1
		resident.path=[]
		resident.erase("arena_ring")
		resident.erase("arena_fighting")
	for step in range(8):
		crowd.repair_arena_crowding()
	for id in [5,6,7,8,9]:
		check(not crowd.ring_blocked(crowd.agents[id].pos),"Separated residents remain outside fence")
		check(not g.walk_blocked(crowd.agents[id].pos),"Separated residents remain on clear ground")
		for other in [5,6,7,8,9]:
			if other>id:
				check(Vector3(crowd.agents[id].pos).distance_to(Vector3(crowd.agents[other].pos))>=0.72,"Idle NPC pile separates")
	var alternative: Variant=crowd.arena_free_destination(10,Vector3(crowd.agents[5].pos))
	check(alternative!=null,"Occupied leisure target finds another destination")
	if alternative!=null:
		check(crowd.arena_gap(10,alternative,true)>=0.85,"Alternative goal has a unique space")
	for id in saved_agents:
		crowd.agents[id]=saved_agents[id]
	check(g.arena.request("npc",[10,10])==-1 and g.arena.request("npc",[-1,11])==-1,"Invalid and duplicate fighters rejected")
	check(g.combat.start(0,"practice"),"player on ring one")
	var slot: int=g.arena.request("npc",[10,11],"ranked")
	check(slot==1,"second bout on ring two")
	g.arena.begin_npc(slot,[10,11])
	check(g.arena.occupied()==2 and g.arena.request("npc",[12,13])==-1,"third fight denied")
	check(g.arena.request_player(10,"ranked")==-1,"duplicate opponent denied")
	# Place interested resting residents near the ring for deterministic routing.
	for i in [12,13,21,24]:
		var a: Dictionary=g.npc_crowd.agents[i]
		a.pos=Vector3(-3.8,0,39.0+float(i%3))
		a.station=-1
		a.phase="rest"
		a.away=false
	g.arena.update_audience()
	var count:=0
	for a in g.npc_crowd.agents:
		if int(a.get("arena_ring",-1))>=0:
			count+=1
	check(count>0,"real residents recruited as spectators")
	var used: Dictionary={}
	for id in range(crowd.agents.size()):
		var resident: Dictionary=crowd.agents[id]
		var ring_id:=int(resident.get("arena_ring",-1))
		if ring_id<0: continue
		var seat_id:=int(resident.get("arena_seat",-1))
		var key:=Vector2i(ring_id,seat_id)
		check(not used.has(key),"Spectator seat belongs to exactly one resident")
		used[key]=id
		check(not resident.path.is_empty() and Vector3(resident.path[-1]).distance_to(g.arena.spectator_point(ring_id,seat_id))<=0.65,"Spectator route reaches assigned seat")
	for i in range(240):
		g.arena.tick(1.0/60.0)
		g.npc_crowd.simulate(1.0/60.0,[])
		g.combat.step(1.0/60.0)
	check(g.arena.bouts.has(1) and g.arena.slots[1].frame.size()==2,"live NPC frames generated")
	check(g.arena.slots[0].frame[0][5].size() in [54,63],"player pose includes joint orientation")
	var decoded:=Wire.unpack(g.arena.slots[0].frame[0][5])
	check(decoded.has("gait") and decoded.gait.hand_axes.size()==2,"Wire preserves hand orientation")
	check(Wire.unpack([0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0]).has("hip"),"Legacy frames remain readable")
	check(g.npc_crowd.agents[10].get("arena_fighting",false),"NPC training paused during fight")
	for id in range(crowd.agents.size()):
		if g.arena.npc_slot(id)<0:
			check(not crowd.ring_blocked(crowd.agents[id].pos),"Nonfighters remain outside both active rings")
	var bout=g.arena.bouts[1]
	# Reproduce the root overlap left by an interrupted ground animation.
	var saved_roots: Array=[bout.actors[0].position,bout.actors[1].position]
	var saved_states: Array=[bout.fighters[0].state,bout.fighters[1].state]
	for side in range(2):
		bout.actors[side].position=bout.center+Vector3(2.26,0,0)
		bout.fighters[side].state=Fighter.IDLE
	for step in range(60):
		bout.repair_upright_overlap(1.0/60.0)
	check(bout.actors[0].position.distance_to(bout.actors[1].position)>=0.70,"Overlapping NPC fighters separate even at ring boundary")
	for side in range(2):
		check(bout.actors[side].position.distance_to(bout.center)<=2.28,"Overlap repair keeps both fighters inside ring")
		bout.actors[side].position=saved_roots[side]
		bout.fighters[side].state=saved_states[side]
	var model=bout.actors[0].anatomical_model
	var untouched: Array=model.face_damage.duplicate()
	FaceDamage.apply_contact(bout.actors[0],{"zone":"body","point":bout.actors[0].global_position+Vector3.UP},22.0,"hit")
	check(model.face_damage==untouched,"Body impacts cannot bruise face")
	FaceDamage.apply_contact(bout.actors[0],{"zone":"head","guard":true,"point":bout.actors[0].global_position+Vector3.UP*1.65},22.0,"block")
	check(model.face_damage==untouched,"Blocks do not create face marks")
	FaceDamage.apply_contact(bout.actors[0],{"zone":"head","point":bout.actors[0].global_position+Vector3.UP*1.65},22.0,"ko")
	check(FaceDamage.severity(model.face_damage)>=0.90,"Head knockout leaves persistent visible marks")
	var one: Array=FaceDamage.hit([],0,22.0,"hit")
	var two: Array=FaceDamage.hit(one,0,22.0,"hit")
	check(float(two[0])>float(one[0]) and float(two[4])>float(one[4]),"Repeated facial hits accumulate independently")
	var saturated: Array=two
	for impact in range(20):
		saturated=FaceDamage.hit(saturated,0,100.0,"hit")
	check(FaceDamage.severity(saturated)<=1.0,"Visual damage stays capped")
	var bruises: Array=model.face_damage.duplicate()
	model.set_injury_blood_visible(false)
	check(model.material_slots[0].get_shader_parameter("injury_blood_visible")==false and model.face_damage==bruises,"Blood toggle preserves injury state")
	model.set_injury_blood_visible(true)
	var packed: Array=bout.frame()[0]
	check(packed.size()>=11 and packed[9]==model.face_damage,"Arena wire carries injuries")
	check(int(packed[10])==bout.actors[0].height_cm,"Arena wire carries actual genetic height")
	check(FaceDamage.severity(FaceDamage.recover(model.face_damage,30.0))<FaceDamage.severity(model.face_damage),"Injuries heal gradually")
	# Complete the actual simulation rather than injecting a winner.
	for step in range(60*100):
		bout.step(1.0/60.0)
		if bout.finished:
			break
	check(bout.finished and bout.winner in bout.ids,"Live bout reaches a genuine decision")
	check(bout.hits>0 and bout.contact_count>=bout.hits,"Real NPC bout deals damage only on collision")
	check(is_instance_valid(bout.effects),"Public arena bout owns a bounded blood effect system")
	check(bout.last_impact.is_empty() or bout.last_impact.size()==10,"Public arena impact data stays in the spectator packet shape")
	print("Public bout: ",bout.clock,"s, contacts=",bout.contact_count,", damaging/blocking hits=",bout.hits,", winner=",bout.winner)
	var a_id: int=int(bout.winner)
	var b_id: int=int(bout.ids[1] if a_id==int(bout.ids[0]) else bout.ids[0])
	g.arena.record_bout(bout)
	g.arena.record_bout(bout)
	var rel: Dictionary=g.npc_crowd.profiles[a_id].arena_relations[str(b_id)]
	check(rel.wins==1 and g.npc_crowd.profiles[b_id].arena_relations[str(a_id)].losses==1,"Reciprocal results recorded once")
	check(Relations.elo(crowd.profiles[a_id])==1016 and Relations.elo(crowd.profiles[b_id])==984,"Completed ranked bout transfers ELO once")
	var first_skill: Array=g.npc_crowd.profiles[a_id].arena_skill
	var second_skill: Array=g.npc_crowd.profiles[b_id].arena_skill
	check(float(first_skill[0])+float(first_skill[1])+float(second_skill[0])+float(second_skill[1])>0.0,"Public fight develops skill")
	check(float(g.npc_crowd.profiles[a_id].fatigue[2])+float(g.npc_crowd.profiles[b_id].fatigue[2])>0.0,"Public fight causes fatigue")
	check(g.npc_crowd.agents[a_id].arena_cooldown>0.0,"Cooldown prevents immediate repeat")
	check(g.npc_crowd.profiles[10].face_damage==bout.actors[0].anatomical_model.face_damage,"NPC retains damage after combat")
	g.face_damage=FaceDamage.hit([],2,22.0,"ko")
	g.save_game()
	g.face_damage=FaceDamage.clean([])
	g.load_game()
	check(FaceDamage.severity(g.face_damage)>=0.66,"Face injuries survive save and load")
	g.combat.stop()
	g.arena.release(1)
	for a in crowd.agents:
		check(int(a.get("arena_ring",-1))!=1,"Ring release immediately frees its audience")
	g.npc_crowd.simulate(1.0/60.0,[])
	for id in [10,11]:
		check(not crowd.ring_blocked(crowd.agents[id].pos),"Finished fighters leave the ring")
	g.arena.update_audience()
	check(g.arena.occupied()==0,"both rings released")
	for a in g.npc_crowd.agents:
		check(int(a.get("arena_ring",-1))<0,"spectators resume routine")
	for id in [21,24]:
		var a: Dictionary=g.npc_crowd.agents[id]
		a.pos=Vector3(-5,0,46+float(id%2))
		a.phase="rest"
		a.station=-1
	check(g.arena.plan_travel([21,24],-1,true),"Autonomous pair gets paths to arena")
	check(Vector3(crowd.agents[21].path[-1]).distance_to(Vector3(crowd.agents[24].path[-1]))>=1.0,"Approaching fighters have distinct waiting points")
	check(g.npc_crowd.agents[21].social_kind=="arena_prepare" and not g.npc_crowd.agents[21].path.is_empty(),"Participants walk to event")
	for step in range(60*20):
		g.npc_crowd.simulate(1.0/60.0,[])
		g.arena.advance_travel(1.0/60.0)
		if g.arena.npc_slot(21)>=0:
			break
	check(g.arena.npc_slot(21)>=0 and g.arena.npc_slot(21)==g.arena.npc_slot(24),"Arrived pair automatically books ring")
	if g.arena.npc_slot(21)>=0:
		check(g.arena.bouts[g.arena.npc_slot(21)].ranked,"Registered pair starts a ranked fight")
		g.arena.release(g.arena.npc_slot(21))
	g.arena.clear_travel()
	check(g.arena.travel_pair.is_empty(),"No stale schedule reservation")
	# A timed-out spectator must release its seat rather than endlessly walk.
	var stalled: Dictionary=crowd.agents[5]
	stalled.pos=Vector3(-5,0,45)
	stalled.phase="social_walk"
	stalled.social_kind="watch"
	stalled.arena_ring=0
	stalled.arena_seat=0
	stalled.arena_walk_time=45.0
	stalled.path=[Vector3(-5,0,49)]
	crowd.social_tick(5,1.0/60.0,[])
	check(stalled.phase=="rest" and int(stalled.get("arena_ring",-1))<0 and float(stalled.get("arena_spectator_cooldown",0.0))>0.0,"Stalled arena spectator releases seat and waits before retry")
	# A nearby disagreement can end peacefully or become a real arena challenge.
	for id in [12,13]:
		var a: Dictionary=g.npc_crowd.agents[id]
		a.pos=Vector3(-5,0,46+float(id%2))
		a.phase="rest"
		a.station=-1
		a.social_kind=""
		a.arena_cooldown=0.0
		a.conflict_cooldown=0.0
		a.erase("arena_fighting")
		g.npc_crowd.profiles[id].fatigue.fill(0.0)
		g.npc_crowd.profiles[id].power_fatigue=0.0
		g.npc_crowd.profiles[id].grip_fatigue=0.0
	check(g.arena.begin_argument([12,13],2,1.0),"Nearby NPC argument begins")
	g.arena.advance_argument(2.4)
	check(g.npc_crowd.agents[13].speech_left>0.0,"Argument has a reply")
	g.arena.advance_argument(3.1)
	check(g.arena.argument.is_empty() and g.arena.travel_pair.is_empty(),"Peaceful resolution does not book a fight")
	check(int(g.npc_crowd.profiles[12].arena_relations["13"].arguments)==1,"Verbal incident remembered")
	check(not g.arena.begin_argument([12,13],2,0.0),"Cooldown blocks repeated quarrels")
	for id in [12,13]:
		g.npc_crowd.agents[id].conflict_cooldown=0.0
	check(g.arena.begin_argument([12,13],3,0.0),"Escalating quarrel begins")
	g.arena.advance_argument(5.5)
	check(g.arena.travel_pair==[12,13] and g.arena.travel_reason==3,"Escalated quarrel routes both NPCs to public arena")
	check(float(g.npc_crowd.profiles[12].arena_relations["13"].grudge)>0.0,"Hostility persists")
	g.arena.clear_travel()
	g.queue_free()
	await process_frame
	store.delete_slot(0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir))
	print("Arena failures: ",failures)
	quit(0 if failures==0 else 1)
