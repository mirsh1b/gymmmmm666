extends SceneTree
# Contact can be perfect while a grip is rotated 90 degrees about the wrist.
# These checks read posed anatomical landmarks, not IK targets or Euler signs.
const Actor=preload("res://athlete.gd")
const Rings=preload("res://special_apparatus_motion.gd")
var failures:=0
var checks:=0
var min_thumb:=INF
var min_palm:=INF
var min_across:=INF
func _initialize()->void:call_deferred("_run")
func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=9:push_error(why)
func _run()->void:
	var a:=Actor.new();root.add_child(a)
	for body in [[167,0.0],[178,0.7],[193,1.6]]:
		var g:Array=[];g.resize(6);g.fill(body[1]);a.set_height_cm(body[0])
		for ex in [5,23,24,25,26,27,32,33]:
			a.walk(0,0,g)
			var m=a.anatomical_model
			var weight:=25.0 if ex==5 else (100.0 if ex in [24,25,26,27] else (23.0 if ex==23 else 0.0))
			for frame in 91:
				var p:=0.5-0.5*cos(TAU*maxf(0,float(frame-18))/72.0)
				a.pose(ex,p,0.04,0.98,weight,g,0,false,1,1.0/60,ex,1.3)
				if frame<18:continue
				for i in 2:
					var side:float=float(-1 if i==0 else 1);var wrist:=4+6*i;var base:=14+15*i
					var t:Transform3D=m.rig.get_bone_global_pose(wrist)*m.binds.get_bind_pose(wrist)
					var fore_palm:Vector3=(t.basis*m.palm_normals[i]).normalized()
					var thumbbase:Vector3=m.rig.get_bone_global_pose(base).origin
					var pinkybase:Vector3=m.rig.get_bone_global_pose(base+12).origin
					var fingertip:Vector3=m.rig.get_bone_global_pose(base+8)*m.binds.get_bind_pose(base+8)*m.rest_b[base+8]
					var uncurled:Vector3=t*m.rest_b[base+8]
					ck(fingertip.distance_to(uncurled)>0.044,"Open fingers holding implement %s %s"%[ex,i])
					if ex in [5,32,33]:
						var thumb_axis:=Vector3.FORWARD if ex==5 else side*Vector3.RIGHT.rotated(Vector3.UP,float(Rings.ring_frame(ex,p,0.04,0.98,side).yaw))
						var across:=thumb_axis.cross(Vector3.UP)*side
						var digit_axis:Vector3=(t.basis*(m.rest_b[wrist]-m.rest_a[wrist])).normalized()
						var forward:float=(thumbbase-pinkybase).dot(thumb_axis)*a.stature_scale
						var bearing:=fore_palm.dot(Vector3.DOWN);var lateral:=digit_axis.dot(across)
						min_thumb=minf(min_thumb,forward);min_palm=minf(min_palm,bearing);min_across=minf(min_across,lateral)
						ck(forward>0.045 and bearing>0.85 and lateral>0.85,"Support hand reversed ex=%d side=%s %.3f/%.3f/%.3f"%[ex,i,forward,bearing,lateral])
						ck(m.last_target_errors[i]*a.stature_scale<0.035,"Support palm lost handle")
	var g:Array=[0.7,0.7,0.7,0.7,0.7,0.7];a.walk(0,0,g)
	var loosest:=INF;var tightest:=-INF
	for frame in 90:
		a.position.z-=a.WALK_SPEED/60.0;a.walk(1.0/60,a.WALK_SPEED,g)
		if frame<25:continue
		var m=a.anatomical_model;var w:Transform3D=m.rig.get_bone_global_pose(4)*m.binds.get_bind_pose(4)
		var middle:Vector3=m.rig.get_bone_global_pose(22)*m.binds.get_bind_pose(22)*m.rest_b[22]
		var flexion:float=(w.affine_inverse()*middle).distance_to(m.rest_b[22])
		loosest=minf(loosest,flexion);tightest=maxf(tightest,flexion)
	ck(tightest-loosest>0.009,"Walking fingers were rigid")
	print("In-motion hands: checks=",checks," min thumb-forward m=",min_thumb," palm-down dot=",min_palm," fingers-across dot=",min_across," walking fingertip excursion m=",tightest-loosest," errors=",failures)
	a.free();quit(0 if failures==0 else 1)
