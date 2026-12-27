extends SceneTree
# Diagnostic only. Outputs real global skeleton joint positions, not rendered images.
const Athlete=preload("res://athlete.gd")
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Balance=preload("res://training_balance.gd")
var bad:=0
var report:Dictionary={"total":0,"frames":0,"first":{}, "peak":{}, "peak_by_ex":{}, "inputs":[], "failures":[]}
func _initialize()->void:call_deferred("run")
func ck(ok:bool,msg:String)->void:
	if not ok:
		bad+=1
		if report.failures.size()<20:report.failures.append(msg)
func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=code;e.keycode=code;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()
func sample(a:Node)->PackedVector3Array:
	var pts:=PackedVector3Array()
	var rig:Skeleton3D=a.anatomical_model.rig
	for id in [0,1,2,3,4,5,6,7,8,9,10,11,12,13]:
		pts.append(rig.global_transform*rig.get_bone_global_pose(id).origin)
	return pts
func maxstep(p:PackedVector3Array,q:PackedVector3Array)->float:
	var v:=0.
	for i in p.size():
		if not p[i].is_finite() or not q[i].is_finite():return INF
		v=maxf(v,p[i].distance_to(q[i]))
	return v
func maximum(d:Dictionary,hz:int,dist:float,ex:int,cm:int,ph:float,at:int)->void:
	var id:=str(hz)
	if dist>float(d.get(id,{}).get("m",-1.)):d[id]={"m":dist,"ex":ex,"cm":cm,"phase":ph,"frame":at}
func sweep(a:Node)->void:
	var muscles:Array=[0.35,0.35,0.35,0.35,0.35,0.35]
	for cm in range(167,196):
		a.set_height_cm(cm)
		for hz:int in [30,60,120]:
			var dt:=1./float(hz)
			for ex:int in Balance.STATICS:
				for phase:float in [.39,1.]:
					a.walk(0.,0.,muscles)
					a.pose(ex,phase,0.,1.,0.,muscles,0,false,1.,dt,ex)
					var prev:=sample(a)
					for i in range(1,ceili(.62/dt)+1):
						var mount:=smoothstep(0.,1.,maxf(0.,1.-float(i)*dt/.62))
						a.pose(ex,0.,0.,1.,0.,muscles,0,false,mount,dt,ex)
						var curr:=sample(a);var dist:=maxstep(prev,curr)
						if i==1:maximum(report.first,hz,dist,ex,cm,phase,i)
						maximum(report.peak,hz,dist,ex,cm,phase,i)
						maximum(report.peak_by_ex,ex,dist,ex,cm,phase,i)
						prev=curr;report.frames+=1
					report.total+=1
		if cm%5==0:print("STATIC_HEIGHT ",cm," cases=",report.total)
func inputs(g:Node)->void:
	for hz:int in [30,60,120]:
		var dt:=1./float(hz)
		var heights:Array=range(167,196) if "--all-input" in OS.get_cmdline_user_args() else [167,178,195]
		for cm:int in heights:
			g.height_cm=cm;g.athlete.set_height_cm(cm)
			for phase:float in [.39,1.]:
				key(KEY_SPACE,false);key(KEY_E,false)
				g.walk_pos=g.Stations.FLOOR_POINTS[0];g.athlete.position=g.walk_pos
				g.station=1;g.station_id=-1;g.floor_position=g.walk_pos;g.exercise=16;g.mass=0.;g.mount_here()
				for n in ceili(1.4/dt):g._physics_process(dt)
				g.strength.fill(990.);g.endurance.fill(990.);g.grip_strength=990.;g.grip_endurance=990.;g.fatigue.fill(0.);g.grip_fatigue=0.
				key(KEY_SPACE,true)
				ck(Input.is_physical_key_pressed(KEY_SPACE),"Space did not enter physical input")
				for n in ceili(4./dt):
					g._physics_process(dt)
					if g.height>=phase-.011:break
				var achieved:float=g.height;var before:=sample(g.athlete)
				key(KEY_E,true);ck(Input.is_physical_key_pressed(KEY_E),"E did not enter physical input")
				g._physics_process(dt)
				var first:=maxstep(before,sample(g.athlete))
				ck(achieved>=phase-.011 and g.dismounting and Input.is_physical_key_pressed(KEY_SPACE),"Actual E+Space failed "+str([cm,hz,phase,achieved]))
				ck(g.height==0. and not g.active,"Scoring reset was modified")
				key(KEY_E,false);for n in ceili(.67/dt):g._physics_process(dt)
				ck(not g.mounted and not g.dismounting,"Station was not released")
				report.inputs.append({"cm":cm,"hz":hz,"phase":phase,"achieved":achieved,"first_m":first})
			if cm%5==0:print("STATIC_INPUT_HEIGHT ",cm," at ",hz)
	key(KEY_SPACE,false)
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if "--input" in args or "--all-input" in args:
		var g:=Game.new();var d:="user://static_exit_%d"%Time.get_ticks_usec()
		g.save_store=Slots.new(d,d.path_join("unused.json"));g.slot_index=1;root.add_child(g);await process_frame
		g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
		inputs(g);g.queue_free();await process_frame
	else:
		var a:=Athlete.new();root.add_child(a)
		ck(a.anatomical_model.loaded and a.anatomical_model.rig.get_bone_count()==44,"Expected actual 44-bone model")
		sweep(a);a.free()
	if "--candidate-guards" in args and report.total>0:
		for hz:int in [30,60,120]:
			var first_m:float=report.first[str(hz)].m;var peak_m:float=report.peak[str(hz)].m
			ck(first_m*hz<=1.2,"Release began with a joint jump at "+str(hz))
			ck(peak_m*hz<=10.0,"Excess frame speed remains at "+str(hz)+" Hz: "+str(peak_m*hz)+" m/s")
	report.bad=bad
	print("STATIC_RESULT ",JSON.stringify(report))
	quit(int(bad>0))
