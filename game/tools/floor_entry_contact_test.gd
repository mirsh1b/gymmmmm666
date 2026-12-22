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
		var worst:=0.;var dt:=1./60.;var supported:=0;var palm_ticks:=0
		for i in 121:
			var raw:float=float(i)/60. if i<=60 else float(120-i)/60.
			var p:=smoothstep(.0,1.,raw)
			a.pose(1,.0,0.,1.,0.,grow,0,false,p,dt,1,1.3)
			var m=a.anatomical_model
			var foot_h:=INF;var palm_h:=INF;var knee_h:=INF
			for side in 2:
				var foot:=7+6*side;var hand:=4+6*side;var knee:=6+6*side
				var df:Transform3D=m.rig.get_bone_pose(foot)*m.rig.get_bone_rest(foot).affine_inverse()
				for s in A.SOLE_PROFILE:
					var v:=a.to_global(df*(Vector3(m.rest_a[foot])+Vector3(0,s.y,s.x)))
					foot_h=minf(foot_h,v.y-mat.footing.height_at(v))
				var dh:Transform3D=m.rig.get_bone_pose(hand)*m.rig.get_bone_rest(hand).affine_inverse()
				var palm:=a.to_global(dh*Vector3(m.rest_a[hand]).lerp(Vector3(m.rest_b[hand]),.52))
				palm_h=minf(palm_h,palm.y-mat.footing.height_at(palm))
				var joint:=a.to_global(m.rig.get_bone_pose_position(knee))
				knee_h=minf(knee_h,joint.y-mat.footing.height_at(joint)-.055*a.stature_scale)
			var min_support:=minf(foot_h,minf(palm_h,knee_h));worst=maxf(worst,min_support)
			if min_support<=.055:supported+=1
			if p>.65 and palm_h<.031:palm_ticks+=1
		print("MAT_ENTRY stature=",cm," supported_ticks=",supported,"/121 max_unsupported_height=",worst," hand_contact_ticks=",palm_ticks)
		ck(supported==121,"Whole body airborne during a ground entry/exit: "+str(worst))
		ck(palm_ticks>35,"Palms fail to carry load as the legs step backward")
	print("Mat-entry contact: failures=",bad);a.free();mat.free();quit(1 if bad else 0)
