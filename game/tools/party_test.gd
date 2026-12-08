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
	for mode in range(3):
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
		var sizes:Array=[3,4,5]
		check(b.ids.size()==int(sizes[mode]),"Correct number of actual fighters")
		check(b.team_split==(1 if mode==0 else 2),"Correct team boundary")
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
		for i in range(b.ids.size()):
			var j:int=b.target_for(i)
			check(j<0 or b.team_of(i)!=b.team_of(j),"No friendly targeting")
		check(b.frame().size()==b.status_frame().size(),"Frame and health/target state agree")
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
