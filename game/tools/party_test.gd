extends SceneTree
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const F=preload("res://combat_fighter.gd")
const Net=preload("res://online_client.gd")
var failures:=0
func _initialize()->void:
	call_deferred("_run")
func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error(message)
func _run()->void:
	var dir:String="user://party_test_%d"%OS.get_process_id()
	var store:=Slots.new(dir,dir.path_join("legacy.json"))
	var g:=Game.new()
	g.slot_index=0
	g.save_store=store
	g.save_game()
	root.add_child(g)
	for i in range(4):
		await process_frame
	check(g.session_ready,"Game starts with party lobby")
	if not g.session_ready:
		quit(1)
		return
	g.set_process(false)
	g.set_physics_process(false)
	g.arena.automatic=false
	var original:Vector3=g.athlete.position
	var splits:Array=[1,2,2,3,3,4,4,5]
	var totals:Array=[3,4,5,6,7,8,9,10]
	for mode in range(g.party.MODES.size()):
		# Make a deterministic pool of available residents.
		for a in g.npc_crowd.agents:
			a.phase="rest"
			a.station=-1
			a.away=false
			a.social_kind=""
			a.talk_role=""
			a.arena_fighting=false
			a.gang_fighting=false
			a.challenge=false
		g.party.open_menu()
		check(g.party.menu_visible(),"Lobby opens")
		g.party.mode_select.select(mode)
		g.party.start_selected()
		check(g.party.in_bout(),"Selected party mode starts")
		if not g.party.in_bout():
			g.party.close_menu()
			continue
		var b=g.party.battle
		check(b.ids.size()==int(totals[mode]),"Correct number of actual fighters")
		check(b.team_split==int(splits[mode]),"Correct team boundary")
		check(not g.athlete.visible and g.arena.occupied()==1,"Single player representation, single ring lease")
		check(not g.combat.can_start(),"No concurrent solo bout")
		var before:Vector3=b.actors[0].position
		b.accept_input("local",{"seq":5,"move":[0,1],"guard":false,"attack":0,"target":0})
		b.accept_input("local",{"seq":4,"move":[0,-1],"guard":true,"attack":2,"target":0})
		for i in range(12):
			b.step(1.0/60.0)
		check(b.actors[0].position.distance_to(before)>0.05,"Human input moves fighter")
		check(int(b.human_marks[0])==5,"Out-of-order input rejected")
		b.fighters[0].state=F.IDLE
		var initial:int=b.target_for(0)
		b.accept_input("local",{"seq":6,"move":[0,0],"guard":false,"attack":0,"target":1})
		var changed:int=b.target_for(0)
		check(changed>=b.team_split and changed!=initial,"Target switch selects an enemy")
		b.targets[0]=changed
		if mode==7:
			b.accept_input("local",{"seq":7,"move":[0,0],"guard":false,"attack":0,"target":1})
			b.accept_input("local",{"seq":8,"move":[0,0],"guard":false,"attack":0,"target":1})
			var cycled:int=b.target_for(0)
			check(cycled>=b.team_split and cycled!=changed,"Multiple target presses cycle through a five-person enemy team")
			b.targets[0]=cycled
			var saved_player:Vector3=b.actors[0].position
			var saved_near:Vector3=b.actors[b.team_split].position
			var saved_far:Vector3=b.actors[cycled].position
			b.actors[0].position=b.center+Vector3(-3.8,0,0)
			b.actors[b.team_split].position=b.center+Vector3(-2.8,0,0)
			b.actors[cycled].position=b.center+Vector3(3.8,0,0)
			check(b.target_for(0)==cycled,"Manual target stays locked even when the selected opponent is far away")
			b.fighters[cycled].state=F.KO
			var retarget:int=b.target_for(0)
			check(retarget>=b.team_split and retarget!=cycled,"Manual target lock releases when opponent is incapacitated")
			b.fighters[cycled].state=F.IDLE
			b.human_locked_targets.erase(0)
			b.actors[0].position=saved_player
			b.actors[b.team_split].position=saved_near
			b.actors[cycled].position=saved_far
			var saved_health:float=b.fighters[0].health
			var ally_position:Vector3=b.actors[0].position
			var threat_position:Vector3=b.actors[b.team_split].position
			b.fighters[0].health=b.fighters[0].max_health*0.20
			b.actors[b.team_split].position=ally_position+Vector3(2.0,0,0)
			check(b.support_target_for(1)==b.team_split,"Nearest NPC teammate protects a critically hurt ally")
			check(b.support_target_for(2)==-1,"Only one NPC teammate is assigned to peel")
			check(b.target_for(1)==b.team_split,"Protective assignment overrides normal NPC target")
			b.fighters[0].health=saved_health
			b.actors[b.team_split].position=threat_position
		for i in range(b.ids.size()):
			var j:int=b.target_for(i)
			check(j<0 or b.team_of(i)!=b.team_of(j),"No friendly targeting")
		check(b.frame().size()==b.status_frame().size(),"Frame and health/target state agree")
		if mode==7:
			var min_gap:float=INF
			for i in range(b.ids.size()):
				for j in range(i+1,b.ids.size()):
					min_gap=minf(min_gap,b.actors[i].position.distance_to(b.actors[j].position))
			check(min_gap>=0.70,"Ten-fighter formation avoids body stacking")
		for i in range(b.ids.size()):
			check(b.actors[i].position.distance_to(b.center)<=b.field_radius+0.001,"Fighters stay inside reserved ring")
		for i in range(b.team_split,b.ids.size()):
			b.fighters[i].state=F.KO
			b.fighters[i].health=0.0
		b.step(1.0/60.0)
		check(b.winner==0,"Team wins on elimination")
		g.party.request_exit()
		check(not g.party.in_bout() and g.arena.occupied()==0,"Exit releases all ring resources")
		check(g.athlete.visible and g.athlete.position.is_equal_approx(original),"Exit restores original player")
	var n:=Net.new()
	n.handle_packet({"type":"party_state","revision":5,"leader":"host","members":["host","guest"]})
	n.handle_packet({"type":"party_state","revision":4,"members":[]})
	check(n.party_state.get("members",[]).size()==2,"Out-of-order lobby revision ignored")
	n.free()
	g.queue_free()
	await process_frame
	print("Party group integration failures: ",failures)
	quit(0 if failures==0 else 1)
