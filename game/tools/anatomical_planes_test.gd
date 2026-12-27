extends SceneTree
# Test the production rest-space skinning and leg-shell code, not just
# screenshots. No player profile, world generation or renderer required.
const Planes=preload("res://athlete_modules/anatomical_planes.gd")
const Legs=preload("res://athletic_leg_surface.gd")
const Worker=preload("res://body_mesh_workers.gd")
const Model=preload("res://body_model.gd")
const Actor=preload("res://athlete.gd")
const D7=preload("res://tools/d7_render_contract.gd")
var failures:=0
func ck(pass_:bool,label:String)->void:
	if not pass_:
		failures+=1
		push_error(label)

func verify_hand_skin()->void:
	var p:=PackedVector3Array([Vector3(-0.54,1.05,-0.30),Vector3(0.54,1.05,-0.30)])
	var job:=Worker.new()
	job.base_vertices=p;job.mid_vertices=p;job.full_vertices=p
	job.amounts=PackedFloat64Array([1.0,1.0]);job.face_blends=PackedFloat64Array([0.0,0.0])
	job.surface_sculpt_offsets=PackedVector3Array([Vector3.ONE,Vector3.ONE])
	job.hand_shifts=PackedVector3Array([Vector3(-0.04,0,0),Vector3(0.04,0,0)])
	job.hand_pin=PackedFloat32Array([-1.0,1.0]);job.palm_detail=PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
	job.stature=1.0;job.results.resize(1);job.morph_chunk(0)
	for i in 2:
		var v:Vector3=job.results[0][0][i]
		ck(v.is_equal_approx(p[i]+job.hand_shifts[i]),"Distal hand must follow wrist without any inherited bulk")

func leg_result(point:Vector3,thigh:float,shin:float,gains:Array)->Vector3:
	var parts:=Legs.parts(point,thigh,shin,0.0)
	var job:=Worker.new()
	job.key=[0,0,0,0,0,0,0,1,-1];job.key.append_array(gains)
	job.base_vertices=PackedVector3Array([point]);job.mid_vertices=job.base_vertices;job.full_vertices=job.base_vertices
	job.amounts=PackedFloat64Array([0.0]);job.surface_sculpt_offsets=PackedVector3Array([Vector3.ZERO])
	job.heavy_offsets=job.surface_sculpt_offsets.duplicate()
	job.leg_atlas=[PackedInt32Array([0]),PackedVector3Array([parts[0]]),
		PackedVector3Array([parts[1]]),PackedVector3Array([parts[2]]),PackedVector3Array([parts[3]]),
		PackedVector3Array([parts[4]]),PackedFloat32Array([parts[5]])]
	job.replace_legacy_leg_shell()
	return job.surface_sculpt_offsets[0]

func _initialize()->void:call_deferred("_run")
func _run()->void:
	verify_hand_skin()
	var quad:=Vector3(0.14,0.726,-0.102)
	var ham:=Vector3(0.14,0.731,0.068)
	var calf:=Vector3(0.18,0.354,0.055)
	var neutral:=[0,0,0,0];var fore:=[0,1.6,0,0];var rear:=[0,0,1.6,0];var lower:=[0,0,0,1.6]
	ck(leg_result(quad,1,0,fore).distance_to(leg_result(quad,1,0,neutral))>0.010,"Quadriceps training shapes anterior thigh")
	ck(leg_result(ham,1,0,rear).distance_to(leg_result(ham,1,0,neutral))>0.010,"Hamstring training shapes posterior thigh")
	ck(leg_result(quad,1,0,lower)==leg_result(quad,1,0,neutral),"Independent calf training leaves thigh shell alone")
	ck(leg_result(calf,0,1,fore)==leg_result(calf,0,1,neutral),"Independent quadriceps training leaves calf shell alone")
	ck(leg_result(calf,0,1,lower).distance_to(leg_result(calf,0,1,neutral))>0.010,"Calf training changes calf shell")
	var actor:=Actor.new();root.add_child(actor);var model=actor.anatomical_model;var g:Array=[1.,1.,1.,1.,1.,1.];var groups:Array=[];groups.resize(16);groups.fill(.4)
	model.set_physique({"fat":12.,"tone":2,"groups":groups},g);actor.walk(0.,0.,g)
	var v0:=D7.vertices(model);var owners:=D7.owners(model);var shape:=groups.duplicate();shape[0]=1.6;shape[1]=1.6;shape[2]=1.6
	model.set_physique({"fat":12.,"tone":2,"groups":shape},g);var v1:=D7.vertices(model);var positive:=0;var negative:=0;var hands:=0;var head_max:=0.;var hand_max:=0.
	for i in v0.size():
		var d:Vector3=v1[i]-v0[i];if d.z>.001:positive+=1
		if d.z<-.001:negative+=1
		if owners[i].begins_with("Head"):head_max=maxf(head_max,d.length())
		if owners[i].begins_with("Hand") or owners[i].begins_with("Index") or owners[i].begins_with("Thumb") or owners[i].begins_with("Middle") or owners[i].begins_with("Ring") or owners[i].begins_with("Little"):hands+=1;hand_max=maxf(hand_max,d.length())
	ck(v0.size()==19679 and positive>100 and negative>100 and hands>400,"Actual licensed anterior/posterior contour geometry and real fingers")
	ck(head_max<.002 and hand_max<.001 and model.rig.get_bone_count()==44,"Protected source head and hands under torso growth, existing driver")
	print("D7 actual signed contours: ",positive,"/",negative,", protected head mm=",head_max*1000.," hand mm=",hand_max*1000.)
	actor.queue_free();await process_frame
	print("Anatomical planes/leg isolation failures=",failures)
	quit(0 if failures==0 else 1)
