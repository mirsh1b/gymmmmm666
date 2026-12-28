extends SceneTree
## Watches a real slot, key events, same reservation clock and visible D7.
## Deliberately interrupts the first repetition rather than a completed one.
const Start=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const Layout=preload("res://station_layout.gd")
var checks:=0
var bad:=0

func _initialize()->void:call_deferred("run")
func ck(value:bool,n:String)->void:
	checks+=1
	if not value:
		bad+=1
		if bad<12:push_error(n)

func key(k:Key,on:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=k;e.keycode=k;e.pressed=on
	Input.parse_input_event(e);Input.flush_buffered_events()

func advance(g:Node,dt:float)->void:
	g._physics_process(dt);g._process(dt)
	g.athlete.anatomical_model.finish_pose_frame();g.athlete.anatomical_model.wait_tissue()

func points(g:Node)->Array[Vector3]:
	var rig:Skeleton3D=g.athlete.anatomical_model.cz_d7_visual.render_rig
	var out:Array[Vector3]=[]
	for i in rig.get_bone_count():out.append((rig.global_transform*rig.get_bone_global_pose(i)).origin)
	return out

func hoops(g:Node,sid:int)->Array[Transform3D]:
	var out:Array[Transform3D]=[]
	var idle:Node3D=g.yard.specialty.free_bars[sid]
	for child in idle.get_children():
		if child is MeshInstance3D and child.mesh is TorusMesh and child.is_visible_in_tree():out.append(child.global_transform)
	var gear=g.athlete.hand_equipment
	if is_instance_valid(gear):
		for child in gear.ring:
			if child.is_visible_in_tree():out.append(child.global_transform)
	return out

func paid(g:Node)->Array:
	return [g.records.duplicate(true),g.strength.duplicate(),g.endurance.duplicate(),g.growth.duplicate(),g.mastery_work_seconds.duplicate(),g.total_training]

func trial(hz:int,ex:int)->void:
	seed(42872)
	var dt:=1./float(hz)
	var app:=Start.instantiate()
	var path:="user://early_release_visual_%d_%d_%d"%[hz,ex,Time.get_ticks_usec()]
	app.store=Slots.new(path,path+"/unused.json")
	var gs:Array=[];gs.resize(16);gs.fill(1.6)
	var mastery:Array=[];mastery.resize(34);mastery.fill(5400.)
	var fixture:={"version":11,"nickname":"QA","height_cm":195,"growth":[1.6,1.6,1.6,1.6,1.6,1.6],"physique":{"fat":12.,"tone":2,"groups":gs},"yard_population":1,"strength":[240,240,240,240,240,240],"endurance":[180,180,180,180,180,180],"explosive_power":180.,"grip_strength":450.,"grip_endurance":240.,"mastery_work_seconds":mastery}
	ck(app.store.write_slot(0,fixture)==OK,"unique synthetic profile")
	root.add_child(app);await process_frame;await app.start_slot(0)
	var g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"actual career");app.queue_free();return
	g.set_process(false);g.set_physics_process(false)
	var sid:=Layout.TYPES.find(28)
	g.walk_pos=Layout.center(sid)+Vector3.BACK*1.05;g.athlete.position=g.walk_pos
	for i in 5:advance(g,dt)
	key(KEY_E,true);advance(g,dt);key(KEY_E,false)
	for i in ceili(1.1/dt):advance(g,dt)
	if not g.mounted or g.station_id!=sid:ck(false,"mount with E");app.queue_free();return
	g.refresh_hud()
	if ex!=g.exercise:g.exercise_buttons[ex].pressed.emit()
	for i in ceili(.55/dt):advance(g,dt)
	ck(g.exercise==ex,"real exercise selection")
	key(KEY_SPACE,true)
	for i in ceili(5./dt):
		advance(g,dt)
		if g.height>=.39:break
	ck(g.height>=.39 and g.height<.55 and g.reps==0 and not g.failed,"mid first uncredited movement")
	var records:Dictionary=g.records.duplicate(true)
	var p:=points(g);var rings:=hoops(g,sid)
	var first:=0.;var peak:=0.;var equipment_peak:=0.;var switch_basis:=0.
	var old_live:bool=g.athlete.hand_equipment.is_visible_in_tree()
	var saw_handoff:=false
	key(KEY_E,true)
	var credited:Array=[]
	var frames:=0
	for i in ceili(.72/dt):
		advance(g,dt);frames+=1
		if i==0:credited=paid(g);ck(not g.active and g.dismounting and g.height==0.,"canonical E takes effect immediately");key(KEY_E,false);key(KEY_SPACE,false)
		# A second physical E while descending must not rescore or reuse the station.
		if i==4:key(KEY_E,true)
		if i==5:key(KEY_E,false)
		ck(paid(g)==credited and g.reps==0 and g.records==records,"no score, duplicate work or record on early release")
		ck((g.mounted and g.dismounting and g.station_id==sid) or (not g.mounted and not g.dismounting and g.station_id==-1),"reservation stays with physical release")
		var q:=points(g);var now:=hoops(g,sid)
		ck(p.size()==39 and q.size()==39 and g.athlete.anatomical_model.cz_d7_visual.held_frames==0,"actual live D7 did not freeze")
		for n in mini(q.size(),p.size()):
			var d:=p[n].distance_to(q[n]);peak=maxf(peak,d)
			if i==0:first=maxf(first,d)
		ck(now.size()==2 and rings.size()==2,"exactly one visible pair on both sides of actual handoff")
		var live:bool=g.athlete.hand_equipment.is_visible_in_tree()
		for a in now:
			if rings.size()!=2:continue
			var b:Transform3D=rings[0] if a.origin.distance_squared_to(rings[0].origin)<a.origin.distance_squared_to(rings[1].origin) else rings[1]
			var d:=a.origin.distance_to(b.origin);equipment_peak=maxf(equipment_peak,d)
			if old_live and not live:
				saw_handoff=true
				switch_basis=maxf(switch_basis,a.basis.orthonormalized().get_rotation_quaternion().angle_to(b.basis.orthonormalized().get_rotation_quaternion()))
				ck(d<.003,"no positional jump on returning the pair to its fixed frame")
		rings=now;p=q;old_live=live
		if not g.mounted:break
	ck(first<.085 and peak<float(14.5)/hz,"first E frame and entire release have bounded D7 displacement")
	ck(equipment_peak<float(1.7)/hz and switch_basis<.015 and saw_handoff,"rings move continuously, including their plane")
	ck(absf(float(frames)*dt-.62)<=dt+.00001 and not g.mounted,"unaltered reservation duration and walk")
	print("EARLY_RELEASE ",hz," Hz ex=",ex," frames=",frames," first_m=",first," peak_m=",peak," hoop_step_m=",equipment_peak," switch_rad=",switch_basis)
	await g.leave_to_menu();await process_frame;app.queue_free();await process_frame

func run()->void:
	for hz:int in [30,60,120]:
		for ex:int in [29,30,31,33]:await trial(hz,ex)
	print("EARLY_RELEASE_SUMMARY checks=",checks," failures=",bad);quit(int(bad>0))
