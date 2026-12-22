extends SceneTree
# Test the production rest-space skinning and leg-shell code, not just
# screenshots. No player profile, world generation or renderer required.
const Planes=preload("res://athlete_modules/anatomical_planes.gd")
const Legs=preload("res://athletic_leg_surface.gd")
const Worker=preload("res://body_mesh_workers.gd")
const Model=preload("res://body_model.gd")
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

func _initialize()->void:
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
	var model:=Model.new()
	ck(model.load_assets(),"Actual MakeHuman mesh loads")
	if model.base_vertices.size()>0:
		var atlas:=Planes.new()
		atlas.build(model.base_vertices,model.bone_indices,model.bone_weights,model.tints)
		var pin_count:=0;var shaped:=0;var positive:=0;var negative:=0;var peak:=0.0
		for i in model.base_vertices.size():
			var p:=model.base_vertices[i];var r:=atlas.relief[i]
			if p.y>=1.535:ck(r==Vector3.ZERO,"Face, scalp and eye anchors excluded from body relief")
			if model.tints[i].a==0.0:ck(r==Vector3.ZERO,"Covered garment seam receives zero skin relief")
			if absf(atlas.hand_pin[i])>0.999:pin_count+=1
			if r.length()>0.0005:shaped+=1
			if r.z>0.0005:positive+=1
			elif r.z< -0.0005:negative+=1
			peak=maxf(peak,r.length())
		ck(peak<=0.00801 and shaped>100 and positive>50 and negative>50,"Signed bounded planes on actual mesh")
		ck(pin_count>400 and model.bone_names.size()==44,"Fingers and hands pin to unchanged rig")
		print("Real mesh: vertices=",model.base_vertices.size(),", signed contour >0.5 mm=",shaped,", pinned hand vertices=",pin_count,", max metres=",peak)
	model.free()
	print("Anatomical planes/leg isolation failures=",failures)
	quit(0 if failures==0 else 1)
