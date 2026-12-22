extends SceneTree
# Private fresh slot, real world actors and real settings control, no legacy files.
const Startup=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
var checks:=0
var fails:=0
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:fails+=1;push_error(what)
func count_nodes(c)->int:
	var n:=0
	for child in c.get_children():
		if "npc_identity" in child:n+=1
	return n
func _initialize()->void:call_deferred("run")
func run()->void:
	var dir:="user://pop-qa-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var app:=Startup.new();app.store=Slots.new(dir,dir.path_join("legacy.json"));root.add_child(app);await process_frame
	await app.start_slot(0,"Марина")
	var g=app.game;var c=g.npc_crowd
	c._render_local_roster(true)
	check(c.population_count(c.agents)==30 and count_nodes(c)==30,"Thirty real placed residents")
	check(not g.request_npc_count(31) and not g.request_npc_count(0),"Invalid values rejected")
	var original=c.profiles.duplicate(true);var retained=c.actors[0].get_instance_id()
	var panel=g.visual_settings.find_child("ApplyNpcCount",true,false).get_parent().get_parent()
	panel.refresh(true);panel.slider.value=5;panel.apply_button.pressed.emit();panel.refresh(true)
	check(panel.current_label.text.ends_with("5") and g.npc_count_settings().current==5,"Settings shows confirmed live count after UI input")
	check(count_nodes(c)==5 and c.actors[0].get_instance_id()==retained,"No replacement of retained residents, no detached physics actors remain")
	check(c.profiles==original and c.agents.size()==30,"Shrinking loses no profiles and preserves wire identities")
	var stopped=c.agents[29].duplicate(true);c.simulate(.05,[]);check(stopped==c.agents[29],"Absent resident stopped simulating")
	check(g.request_npc_count(9) and count_nodes(c)==9 and c.actors[8].npc_identity==8,"Raise and reconstruct exact original slots")
	check(c.profiles[8]==original[8],"Restored athlete history and identity")
	c.agents[8].talk_role="host";c.agents[6].talk_role="guest"
	check(g.request_npc_count(1) and g.npc_count_settings().current==2 and g.npc_count_settings().pending==1,"Pending reduction protects both current player interactions")
	c.agents[6].talk_role="";c.reconcile_population();check(g.npc_count_settings().current==1 and is_instance_valid(c.actors[8]),"Finish one reservation only, complete pending shrink")
	c.agents[8].talk_role="";c.world_duel={"phase":"npc","id":8}
	check(g.request_npc_count(4) and g.request_npc_count(1) and is_instance_valid(c.actors[8]),"Active sport 1x1 never removed")
	c.world_duel.clear();check(int(app.store.read_slot(0).get("yard_population",-1))==1,"Fresh slot preference persisted")
	var cp:Array=c.checkpoint_data()
	check(cp.size()==30 and cp[0].population_target==1 and cp[29].away,"Roster snapshot keeps 30 identities and true population mask")
	check(g.request_npc_count(30) and count_nodes(c)==30,"Raise to all thirty actual residents")
	g.visual_settings.hide();app.queue_free();await process_frame
	print("Live population: %d checks, %d failures"%[checks,fails]);quit(1 if fails else 0)
