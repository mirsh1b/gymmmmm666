extends SceneTree
## Through the same 60 Hz actor mount clock in either direction, measure the
## skinned heel/toe, true palm centre and kneecap relative to the real mat.
const A=preload("res://athlete.gd")
const F=preload("res://tools/apparatus_field_review.gd")
const S=preload("res://station_layout.gd")
var bad:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,msg:String)->void:
	if not ok:bad+=1;push_error(msg)
func run()->void:
	var mat:=F.FloorSlice.new();root.add_child(mat);mat.add_to_group("dvor_walkable_surface")
	var a:=A.new();root.add_child(a)
	a.position=S.FLOOR_POINTS[0];a.position.y=mat.footing.height_at(a.position)
	for cm:int in [167,195]:
		var val:=0. if cm==167 else 1.6
		var grow:=[val,val,val,val,val,val];a.set_height_cm(cm);a.walk(1./60.,0.,grow)
		var last_knee:=[Vector3.ZERO,Vector3.ZERO];var max_knee_step:=0.;var worst:=0.;var lo:=0.;var lowest_sole:=0.;var lowest_knee:=0.;var lowest_palm:=0.;var both:=0;var dt:=1./60.;var supported:=0;var palm_ticks:=0
		var span:=ceili(A.FloorPushup.ENTRY_SECONDS*60.);var total:=span*2+1
		for i in total:
			var raw:float=float(i)/span if i<=span else float(2*span-i)/span
			var p:=smoothstep(.0,1.,raw)
			a.pose(1,.0,0.,1.,0.,grow,0,false,p,dt,1,1.3)
			var m=a.anatomical_model
			var foot_h:=INF;var palm_h:=INF;var both_palms:=-INF;var knee_h:=INF
			for side in 2:
				var foot:=7+6*side;var hand:=4+6*side;var knee:=6+6*side
				var df:Transform3D=m.rig.get_bone_pose(foot)*m.rig.get_bone_rest(foot).affine_inverse()
				for s in A.SOLE_PROFILE:
					var v:=a.to_global(df*(Vector3(m.rest_a[foot])+Vector3(0,s.y,s.x)))
					foot_h=minf(foot_h,v.y-mat.footing.height_at(v))
				var dh:Transform3D=m.rig.get_bone_pose(hand)*m.rig.get_bone_rest(hand).affine_inverse()
				var palm:=a.to_global(dh*Vector3(m.rest_a[hand]).lerp(Vector3(m.rest_b[hand]),.52))
				palm_h=minf(palm_h,palm.y-mat.footing.height_at(palm));both_palms=maxf(both_palms,palm.y-mat.footing.height_at(palm))
				var joint:=a.to_global(m.rig.get_bone_pose_position(knee))
				if i>0:max_knee_step=maxf(max_knee_step,joint.distance_to(last_knee[side]))
				last_knee[side]=joint
				knee_h=minf(knee_h,joint.y-mat.footing.height_at(joint)-.055*a.stature_scale)
			var min_support:=minf(foot_h,minf(palm_h,knee_h));worst=maxf(worst,min_support)
			lo=minf(lo,min_support);lowest_sole=minf(lowest_sole,foot_h);lowest_knee=minf(lowest_knee,knee_h);lowest_palm=minf(lowest_palm,palm_h)
			if p>.65 and both_palms<.031:both+=1
			if min_support<=.055:supported+=1
			if p>.65 and palm_h<.031:palm_ticks+=1
		print("MAT_ENTRY stature=",cm," supported_ticks=",supported,"/",total," max_unsupported_height=",worst," hand_contact_ticks=",palm_ticks," both=",both," knee_step=",max_knee_step," lower_bounds=",Vector3(lowest_sole,lowest_knee,lowest_palm))
		ck(supported==total,"Whole body airborne during a ground entry/exit: "+str(worst))
		ck(max_knee_step<.16,"Knee jumps between consecutive ticks: "+str(max_knee_step))
		ck(lowest_sole>=-.007 and lowest_knee>=-.014,"Geometry sinks into the mat: "+str(Vector2(lowest_sole,lowest_knee)))
		ck(both>35,"Both hands must support the step-back")
		ck(palm_ticks>35,"Palms fail to carry load as the legs step backward")
	print("Mat-entry contact: failures=",bad);a.free();mat.free();quit(1 if bad else 0)
