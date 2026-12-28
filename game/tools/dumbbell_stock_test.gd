extends SceneTree
## Visible inventory conservation across every real E-mount, HUD choice and E-release.
const Main=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const Iron=preload("res://free_weights.gd")
const L=preload("res://station_layout.gd")
const R=preload("res://remote_athlete.gd")
const Stock=preload("res://world/dumbbell_stock.gd")
const DT=1./60.
var g;var s;var sid:int;var app;var bad:=0;var checks:=0;var frames:=0;var routes:=0
var min_separation:=INF;var min_overhead:=INF;var max_rack_y:=0.
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<8:push_error(msg)
func _initialize()->void:call_deferred("run")
func e(down:bool)->void:
	var input:=InputEventKey.new();input.keycode=KEY_E;input.physical_keycode=KEY_E;input.pressed=down;Input.parse_input_event(input);Input.flush_buffered_events()
func frame(n:int=1)->void:
	for i in n:
		g._physics_process(DT);g._process(DT);frames+=1;conservation(g.athlete.hand_equipment)
func touch_e(t:int)->void:e(true);frame();e(false);frame(t)
func conservation(gear)->void:
	var held:={}
	if is_instance_valid(gear) and gear.is_visible_in_tree() and Iron.is_dumbbell(gear.active_ex):
		for k in gear.db.size():
			if not gear.db[k].is_visible_in_tree():continue
			var mass:float=gear.heads[2*k].get_meta("casting_kg");held[mass]=held.get(mass,0)+1
	for mass:float in Iron.DB_LOADS:
		var shown:=0
		for b in s.pairs[mass]:shown+=int(b.is_visible_in_tree())
		ck(shown+int(held.get(mass,0))==2,"stock not conserved at %.1f kg, frame %d; on rack %d, held %s"%[mass,frames,shown,held])
func geometry()->void:
	var boxes:Array[AABB]=[]
	for mass:float in Iron.DB_LOADS:
		var pair:Array=s.pairs[mass];ck(pair.size()==2,"distinct canonical pair")
		for b:Node3D in pair:
			var bounds:=AABB();var first:=true;var heads:=0
			for part:MeshInstance3D in b.get_children():
				var box:=part.global_transform*part.get_aabb();bounds=box if first else bounds.merge(box);first=false
				if part.has_meta("casting_kg"):
					heads+=1;ck(part.get_meta("casting_kg")==mass,"actual head carries the proper mass")
					var native:PackedVector3Array=part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX];var radius:=0.
					for v in native:radius=maxf(radius,Vector2(v.x,v.z).length())
					ck(absf(radius-Stock.Art.bell_radius(mass))<.00001 and part.global_basis.get_scale().is_equal_approx(Vector3.ONE),"unchanged full size castings")
			ck(heads==2,"two physical heads per bell")
			for i in 8:ck(L.blocked(bounds.get_endpoint(i)),"full size bell in existing rack footprint")
			for earlier in boxes:
				var sep:Vector3=(earlier.position-bounds.end).max(bounds.position-earlier.end);var best:=maxf(sep.x,maxf(sep.y,sep.z));min_separation=minf(min_separation,best)
				ck(best>.015,"conservative 3D bell envelopes do not overlap")
			for rail:MeshInstance3D in s.rails:
				var rb:=rail.global_transform*rail.get_aabb()
				if rb.position.y>bounds.position.y:min_overhead=minf(min_overhead,rb.position.y-bounds.end.y)
			max_rack_y=maxf(max_rack_y,bounds.end.y);boxes.append(bounds)
	ck(boxes.size()==36 and s.rails.size()==12 and min_overhead>.012,"all full-size pairs fit below next shelf")
	for z in 51:
		var walk:=L.center(sid)+Vector3(-.72,0,-1.25+.05*z);ck(not L.blocked(walk),"side passage between rack and bench stays clear")
class PeerFixture extends Node3D:
	var mounted:=false;var station_id:=-1;var remote_players:Dictionary;var npc_crowd=null;var reserved:Array=[]
	func all_occupied_stations()->Array:return reserved.duplicate()
func peer_and_npc()->void:
	var visitor:=R.new();root.add_child(visitor);visitor.set_process(false)
	var c:=L.center(sid);var packet:Array=[c.x,0,c.z,0,1,27,.4,0.,1.,6.,0,0,1.,[0,0,0,0,0,0],2,-1.,0.,0,0.]
	var tmp={"mounted":false,"station_id":-1,"remote_players":{"guest":visitor},"npc_crowd":null}
	var remote_fixture:=PeerFixture.new();root.add_child(remote_fixture);remote_fixture.remote_players={"guest":visitor};remote_fixture.reserved=[sid]
	# End-of-frame callback reads the peer's *final* pose, not the reservation or
	# the previous time our parent updated racks earlier in the same frame.
	ck(not is_instance_valid(visitor.actor.hand_equipment) and s.hidden_count==0,"prior frame: no rendered or withdrawn implement")
	s.after_remote_pose(remote_fixture,[sid]);visitor.set_snapshot(packet,"guest",1000,1,1000)
	for i in 55:visitor._process(DT)
	await process_frame;await process_frame
	ck(s.hidden_kg==6. and s.hidden_count==1,"same frame remote hand observed after parent update")
	remote_fixture.reserved=[];s.after_remote_pose(remote_fixture,[]);await process_frame;await process_frame
	ck(s.hidden_count==0,"stale peer gear cannot retain a bay after confirmed release")
	remote_fixture.queue_free()
	var observed=Stock.observed_gear(tmp,[sid]);ck(is_instance_valid(observed),"actual remote hand model at corresponding station")
	s.reconcile(observed);conservation(observed);ck(s.hidden_kg==6. and s.hidden_count==1,"one real remote 6 kg")
	var old:Array=g.npc_crowd.actors;g.npc_crowd.actors=[visitor];tmp.remote_players={};tmp.npc_crowd=g.npc_crowd
	ck(Stock.observed_gear(tmp,[sid])==observed,"NPC using same canonical visible remote-actor path")
	ck(Stock.observed_gear(tmp,[sid,sid])==null and Stock.observed_gear(tmp,[])==null,"ambiguous or missing reservation not attributed")
	visitor.position+=Vector3(0,0,10);ck(Stock.observed_gear(tmp,[sid])==null,"distant mesh cannot remove stock")
	g.npc_crowd.actors=old;s.reconcile(null);visitor.queue_free()
# Never exercise a personal career slot. The ordinary dedicated profile and
# project_audit.py's real private custom profile are the only accepted routes.
func isolated_profile()->bool:
	var env_name:="APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME"
	var env_root:=OS.get_environment(env_name)
	if env_root.is_empty():return false
	var root_dir:=env_root.replace("\\","/").simplify_path().trim_suffix("/")
	var folder:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	if not root_dir.is_absolute_path() or not folder.begins_with(root_dir+"/"):return false
	for part in root_dir.split("/",false):
		# The CI uses mktemp, while a manual dedicated root can use the exact name.
		if part=="dvor-bell-qa" or part.begins_with("dvor-bell-qa."):return true
	var audit_name:=folder.get_file()
	var audit_pattern:=RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$")
	return (audit_pattern.search(audit_name)!=null
		and root_dir.get_file()=="data"
		and root_dir.get_base_dir().get_file().begins_with("dvor-audit-project-")
		and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false))
		and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==audit_name)
func run()->void:
	if not isolated_profile():printerr("Dedicated dvor-bell-qa or project_audit private profile required");quit(2);return
	seed(42872);app=Main.instantiate();var loc="user://bell_%s"%Time.get_ticks_usec();app.store=Slots.new(loc,loc+"/legacy.json")
	ck(app.store.write_slot(0,{"nickname":"Гантели","version":11,"height_cm":178,"yard_population":1,"strength":[80.,80.,80.,80.,80.,80.],"endurance":[75.,75.,75.,75.,75.,75.]})==OK,"new isolated career")
	root.add_child(app);await process_frame;await app.start_slot(0,"Гантели");g=app.game
	if not is_instance_valid(g) or not g.session_ready:push_error("fresh slot did not enter game");quit(2);return
	g.set_process(false);g.set_physics_process(false);s=g.yard.specialty.dumbbells;sid=L.TYPES.find(24);geometry()
	g.walk_pos=L.center(sid)+Vector3(0,0,1.05);g.athlete.position=g.walk_pos;g.refresh_hud()
	# Reverse E before touching the first bell: no stock has moved.
	var begin:int=s.handoff_changes;touch_e(4);touch_e(48);ck(not g.mounted and s.handoff_changes==begin,"reversing a reservation before physical contact takes nothing")
	for ex in [24,25,26,27]:
		for mass:float in Iron.DB_LOADS:
			touch_e(42)
			if not g.mounted or g.station_id!=sid:push_error("failed E mount: "+str(g.message));quit(1);return
			if ex!=g.exercise:g.exercise_buttons[ex].pressed.emit();frame(22)
			var moves:=0
			while not is_equal_approx(g.mass,mass) and moves<19:
				g.change_weight(1 if g.mass<mass else -1);frame();moves+=1
			frame(2);var gear=g.athlete.hand_equipment;var copies:=1 if ex==27 else 2
			ck(g.mass==mass and gear.active_ex==ex and s.hidden_count==copies and s.hidden_kg==mass,"selected lift and correct identities")
			for k in copies:
				var bell:Node3D=s.pairs[mass][k];var h:MeshInstance3D=bell.get_child(1)
				ck(not bell.is_visible_in_tree() and gear.heads[k*2].mesh==h.mesh and gear.heads[k*2].get_meta("casting_kg")==mass,"carried casting matches original object")
			var waiting:int=s.handoff_changes;frame(3);ck(s.handoff_changes==waiting,"unchanged frames cause no stock change")
			touch_e(42);ck(not g.mounted and s.hidden_count==0,"ordinary E restores every rack object");routes+=1
	await peer_and_npc();ck(routes==72 and app.store.read_slot(0).dumbbells==g.bell_loads,"all routes and unchanged save catalog")
	print("BELL_STOCK routes=",routes," frames=",frames," checks=",checks," failures=",bad," min_bell_separation_mm=",min_separation*1000.," min_overhead_mm=",min_overhead*1000.," max_bell_top_m=",max_rack_y)
	app.queue_free();await process_frame;quit(1 if bad else 0)
