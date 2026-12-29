extends SceneTree
## Actual game entry/exit + exact identity of the parked and carried 8 kg EZ bar.
const Main=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const Layout=preload("res://station_layout.gd")
const Weights=preload("res://free_weights.gd")
var checks:=0;var bad:=0;var stacks:=0;var totals:={};var worst_gap:=0.;var min_clear:=INF;var max_relative:=0.
var g;var gear;var parked:Node3D;var shelf:Array[MeshInstance3D]=[]
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<8:push_error(what)
func _initialize()->void:call_deferred("run")
func press_e(down:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=KEY_E;e.keycode=KEY_E;e.pressed=down;Input.parse_input_event(e);Input.flush_buffered_events()
func ticks(n:int)->void:
	for i in n:g._physics_process(1./60.);g._process(1./60.)
func e()->void:press_e(true);ticks(1);press_e(false);ticks(50)
func bottom_at(mesh:MeshInstance3D,point:Vector3)->float:
	var verts:=mesh.mesh.get_faces();var a:=mesh.to_local(point-.06*Vector3.UP);var b:=mesh.to_local(point+.06*Vector3.UP);var low:=INF
	for i in range(0,verts.size(),3):
		var hit=Geometry3D.segment_intersects_triangle(a,b,verts[i],verts[i+1],verts[i+2]);if hit!=null:low=minf(low,mesh.to_global(hit).y)
	return low
func check_construction()->void:
	var live:Node3D=gear.scott
	ck(parked.get_child_count()==21 and live.get_child_count()==21,"nine shaft segments, two stops, two end clamps, eight initial plate positions")
	var span:=AABB();var first:=true
	for i in range(9):
		var a:MeshInstance3D=parked.get_node("Shaft%d"%i);var b:MeshInstance3D=live.get_node("Shaft%d"%i)
		var fa:=a.mesh.get_faces();var fb:=b.mesh.get_faces();ck(fa.size()==fb.size() and fa.size()>0,"actual nonempty shaft geometry")
		for k in mini(fa.size(),fb.size()):max_relative=maxf(max_relative,(a.transform*fa[k]).distance_to(b.transform*fb[k]))
		var ext:=a.transform*a.get_aabb();span=ext if first else span.merge(ext);first=false
		ck(a.material_override==b.material_override,"identical shaft finish")
	ck(max_relative<.00001 and absf(span.size.x-1.22)<.00001 and absf(parked.get_node("Shaft4").position.z-.018)<.00001,"physical 1.22 m bent profile independent of stature")
	for node in g.yard.get_children():
		if node is MeshInstance3D and str(node.name).begins_with("ScottCradle"):shelf.append(node)
	ck(shelf.size()==8,"two stems, two lined beds, four lips")
	for stem_side in [-1,1]:
		var bed:MeshInstance3D=g.yard.get_node("ScottCradleBed%d"%stem_side);var shaft:MeshInstance3D=parked.get_node("Shaft%d"%(1 if stem_side<0 else 7));var h:=bed.global_position.y+bed.get_aabb().size.y*.5
		var actual:=INF
		for j in range(-28,29):actual=minf(actual,bottom_at(shaft,bed.global_position+Vector3(.00001,0,j*.0005)))
		worst_gap=maxf(worst_gap,absf(actual-h));ck(absf(actual-h)<.00006,"actual steel underside against bed at %d: %s"%[stem_side,actual-h])
		ck(Layout.blocked(Layout.center(16)+Vector3(stem_side*.28,0,-.535)),"supports remain inside original blocked bench footprint")
func verify_combo(stack:Array,first_value:int=0)->void:
	stacks+=1
	var kg:float=Weights.scott_total(stack);totals[kg]=true
	g.yard.update_free_weight_racks([],stack);gear.set_scott_stack(stack);gear.draw(23,{"hands":[Vector3(-.17,.9,0),Vector3(.17,.9,0)]},0,0,1,kg,1.)
	var sd:Array=g.yard.specialty.scott_discs;var hd:Array=gear.discs
	for side in 2:
		var outer:=.364
		var sp:=floori(sd.size()/2.);var hp:=floori(hd.size()/2.)
		for j in mini(sp,hp):
			var a:MeshInstance3D=sd[side*sp+j];var b:MeshInstance3D=hd[side*hp+j]
			ck(a.visible==(j<stack.size()) and a.visible==b.visible,"matching number of visible discs")
			if not a.visible:continue
			var v:=float(stack[j]);var sign_side:float=-1. if side==0 else 1.;var width:=.020+.0016*v
			ck(a.mesh==b.mesh and a.get_meta("casting_kg")==v and a.transform.is_equal_approx(b.transform),"same stamped mould, pose and pair order")
			var bounds:=a.transform*a.get_aabb();var contact:=float(minf(absf(bounds.position.x),absf(bounds.end.x)))
			ck(absf(contact-outer)<.0001 and absf(bounds.end.x-bounds.position.x-width)<.0001 and signf(a.position.x)==sign_side and absf(a.position.z-.010)<.00001,"physical spacing derived from individual denomination")
			outer+=width+.003
			ck(outer-.003<=.61 and a.get_node("CastMark1").mesh==b.get_node("CastMark1").mesh,"inside real sleeve with same native marking")
			var world_bounds:=a.global_transform*a.get_aabb()
			for part:MeshInstance3D in shelf:
				var bp:=part.global_transform*part.get_aabb();var gap:=maxf(world_bounds.position.x-bp.end.x,bp.position.x-world_bounds.end.x)
				min_clear=minf(min_clear,gap);ck(gap>.040,"every support separated laterally from every plate in real world coordinates")
		var sign_side:=-1 if side==0 else 1
		var clamp_a:MeshInstance3D=parked.get_node("EndClamp%d"%sign_side)
		var clamp_b:MeshInstance3D=gear.scott.get_node("EndClamp%d"%sign_side)
		var bounds:=clamp_a.transform*clamp_a.get_aabb()
		var inner:=minf(absf(bounds.position.x),absf(bounds.end.x));var outer_clamp:=maxf(absf(bounds.position.x),absf(bounds.end.x))
		var disk_edge:=outer-(.003 if not stack.is_empty() else 0.)
		ck(clamp_a.transform.is_equal_approx(clamp_b.transform) and absf(inner-disk_edge-.002)<.0001 and absf(outer_clamp-inner-.016)<.0001 and outer_clamp<=.61001,"both real clamps enclose this stack and end inside actual steel")
	var fallback:=Weights.scott_for_weight(kg)
	ck(Weights.scott_total(fallback)==kg and Weights.scott_used_mm(fallback)<=228,"old mass-only NPC/remote fallback is exact")
	for i in range(first_value,Weights.SCOTT_VALUES.size()):
		var v:float=Weights.SCOTT_VALUES[i]
		if Weights.can_add_scott(stack,v):var next:=stack.duplicate();next.append(v);verify_combo(next,i)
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
		if part=="dvor-scott-qa" or part.begins_with("dvor-scott-qa."):return true
	var audit_name:=folder.get_file()
	var audit_pattern:=RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$")
	return (audit_pattern.search(audit_name)!=null
		and root_dir.get_file()=="data"
		and root_dir.get_base_dir().get_file().begins_with("dvor-audit-project-")
		and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false))
		and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==audit_name)
func run()->void:
	if not isolated_profile():printerr("Dedicated dvor-scott-qa or project_audit private profile required");quit(2);return
	var app=Main.instantiate();var folder:="user://scott_%s"%Time.get_ticks_usec();app.store=Slots.new(folder,folder+"/legacy.json");root.add_child(app);await process_frame;await app.start_slot(0,"Спортсмен");g=app.game
	if not is_instance_valid(g) or not g.session_ready:push_error("fresh slot did not enter the yard");quit(1);return
	g.set_process(false);g.set_physics_process(false);var id:int=Layout.TYPES.find(23);var idle:Node3D=g.yard.specialty.free_bars[id];parked=idle.get_node("ParkedEZ")
	for cm in [167,178,190]:
		g.athlete.set_height_cm(cm);g.walk_pos=Layout.center(id)+Vector3(0,0,1.05);g.athlete.position=g.walk_pos;g.refresh_hud()
		ck(not Layout.blocked(g.walk_pos) and Layout.nearest(g.walk_pos)==id,"reachable front")
		e();ck(g.mounted and g.station_id==id and not idle.is_visible_in_tree() and g.athlete.hand_equipment.is_visible_in_tree(),"real E takes Scott")
		gear=g.athlete.hand_equipment
		if cm==167:check_construction()
		g.edit_bench_plates(0);g.bench_plate_select.select(1);g.edit_bench_plates(1);ticks(3)
		ck(is_equal_approx(g.mass,13.) and gear.displayed==[2.5] and gear.discs[0].visible,"13 kg selected through ordinary manual loading")
		var scale_x:=float(gear.scott.global_basis.x.length());ck(absf(scale_x-1.)<.0001,"physical implement is not resized with the athlete")
		e();ck(not g.mounted and idle.is_visible_in_tree() and not gear.is_visible_in_tree() and g.yard.specialty.scott_discs[0].get_meta("casting_kg")==2.5,"E returns same composition")
	ck(app.store.read_slot(0).scott_stack==[2.5],"preserved exact slot stack")
	verify_combo([])
	ck(stacks==650 and totals.size()==52 and totals.has(8.) and totals.has(148.),"all 650 legal denomination multisets and 52 reachable masses")
	# A legacy ordered stack, the thinnest maximum and the heaviest physical
	# total through the real menu/return/save/re-open path. No earned rewards
	# or records just for changing the equipment.
	g.walk_pos=Layout.center(id)+Vector3(0,0,1.05);g.athlete.position=g.walk_pos;g.refresh_hud();e()
	ck(g.mounted and g.exercise==23,"ordinary re-mount before capacity exercise")
	var baseline_strength:Array=g.strength.duplicate();var old_records:Dictionary=g.records.duplicate();var cash:int=g.economy.balance
	for stack:Array in [[10.,10.,5.,5.],[1.25,1.25,1.25,1.25,1.25,1.25,1.25,1.25,1.25],[15.,10.,15.,15.,15.]]:
		g.edit_bench_plates(0)
		for v in stack:g.bench_plate_select.select(Weights.SCOTT_VALUES.find(v));g.edit_bench_plates(1)
		ticks(3)
		ck(g.scott_stack==stack and g.mass==Weights.scott_total(stack) and g.athlete.hand_equipment.displayed==stack and app.store.read_slot(0).scott_stack==stack,"actual menu, physical hand and disk all keep ordered stack")
		if stack.size()!=4:
			g.bench_plate_select.select(0);g.edit_bench_plates(1);ticks(2)
			ck(g.scott_stack==stack and g.bench_add.disabled,"next smallest physical pair correctly refused by capacity")
		else:ck(not g.bench_add.disabled,"legacy four-pair load still fits more")
	ck(g.mass==148. and g.strength==baseline_strength and g.records==old_records and cash==g.economy.balance,"preparing 148kg neither earns stats nor fabricates reps")
	e();ck(not g.mounted and g.yard.specialty.scott_discs[1].get_meta("casting_kg")==10.,"return actual loaded 148kg mixed bar to cradle")
	await g.leave_to_menu();for i in 4:await process_frame
	await app.start_slot(0);g=app.game
	ck(is_instance_valid(g) and g.scott_stack==[15.,10.,15.,15.,15.],"ordinary career reopen retains all five heavy pairs in original order")
	print("SCOTT_EZ physical combinations=",stacks," totals=",totals.size()," tests=",checks," errors=",bad," max_shaft_registration_mm=",max_relative*1000.," worst_bed_gap_mm=",worst_gap*1000.," smallest_plate_to_support_mm=",min_clear*1000.)
	app.queue_free();await process_frame;quit(1 if bad else 0)
