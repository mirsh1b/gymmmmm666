extends SceneTree
## Measure the bottom envelope of the actual animated shoe, not a nominal ankle marker.
const Athlete=preload("res://athlete.gd")
const Layout=preload("res://station_layout.gd")
const Fixture=preload("res://tools/apparatus_field_review.gd")
var bad:=0
var checks:=0
func _initialize()->void:call_deferred("run")
func check(v:bool,msg:String)->void:
	checks+=1
	if not v:bad+=1;if bad<=6:push_error(msg)
func run()->void:
	var floor_mat:=Fixture.FloorSlice.new();root.add_child(floor_mat);floor_mat.add_to_group("dvor_walkable_surface")
	var a:=Athlete.new();root.add_child(a)
	a.position=Layout.FLOOR_POINTS[0];a.position.y=floor_mat.footing.height_at(a.position)
	for cm:int in [167,195]:
		var form:=.0 if cm==167 else 1.6
		var growth:=[form,form,form,form,form,form];a.set_height_cm(cm)
		for v:int in [0,1,2,3]:
			check_loaded_style(a,cm,v,growth)
			var max_toe:=0.;var min_heel:=INF;var max_slide:=0.;var max_knee:=0.;var anchors:=[Vector3.ZERO,Vector3.ZERO]
			a.walk(0.,0.,growth);a.training_variant=v
			for i in 121:
				var p:=.5-.5*cos(TAU*float(i)/120.)
				a.pose(1,p,.0,1.,.0,growth,0,false,1.,1./60.,1,1.3)
				var m=a.anatomical_model
				for side in 2:
					var bone:=7+side*6
					var last:Vector3=m.rig.get_bone_pose_position(bone);var middle:Vector3=m.rig.get_bone_pose_position(bone-1);var first:Vector3=m.rig.get_bone_pose_position(bone-2)
					max_knee=maxf(max_knee,rad_to_deg((middle-first).angle_to(last-middle)))
					var deform:Transform3D=m.rig.get_bone_pose(bone)*m.rig.get_bone_rest(bone).affine_inverse()
					var toe:Vector3=Vector3.ZERO;var toe_delta:=INF;var heel:=INF
					for j in Athlete.SOLE_PROFILE.size():
						var s:Vector2=Athlete.SOLE_PROFILE[j]
						var sole:=a.to_global(deform*(Vector3(m.rest_a[bone])+Vector3(0,s.y,s.x)))
						var h:float=sole.y-floor_mat.footing.height_at(sole)
						if j<4 and h<toe_delta:toe_delta=h;toe=sole
						if j>=4:heel=minf(heel,h)
					if i==0:anchors[side]=toe
					max_toe=maxf(max_toe,absf(toe_delta));min_heel=minf(min_heel,heel)
					max_slide=maxf(max_slide,Vector2(toe.x-anchors[side].x,toe.z-anchors[side].z).length())
			print("PUSH_SOLE stature=",cm," variant=",v," toe_error_m=",max_toe," min_heel_m=",min_heel," toe_drift_m=",max_slide," max_knee_deg=",max_knee)
			check(max_knee<16.0,"Knee breaks plank line: "+str(max_knee))
			check(max_toe<.012,"Actual front shoe patch misses mat: "+str(max_toe))
			check(min_heel>.115,"Heel stays flat instead of loading the toe: "+str(min_heel))
			check(max_slide<.012,"Toe slides on the mat: "+str(max_slide))
	print("Push-up shoes: ",checks," checks, failures=",bad);a.free();floor_mat.free();quit(1 if bad else 0)

func check_loaded_style(a:Athlete,cm:int,variant:int,growth:Array)->void:
	var clean:Dictionary
	for ratio:float in [2.,.95]:
		a.walk(0.,0.,growth);a.training_variant=variant
		a.pose(1,.5,0.,1.,0.,growth,0,false,1.,1./60.,1,ratio)
		var pose:Dictionary=a.last_pose
		if ratio>1.:
			clean=pose.duplicate(true);continue
		var lag:float=Vector3(clean.hip).y-Vector3(pose.hip).y
		check(lag>.002 and lag<.018,"Loaded plank has no controlled chest lag: height=%d variation=%d delta=%.4f"%[cm,variant,lag])
		for side in 2:
			check(Vector3(pose.hands[side]).distance_to(Vector3(clean.hands[side]))<.0001,"Effort moved planted palm")
			check(Vector3(pose.ankles[side]).distance_to(Vector3(clean.ankles[side]))<.0001,"Effort moved planted toe")
