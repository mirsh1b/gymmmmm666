extends SceneTree
## Sample the real, posed trainer in world coordinates; ankle targets alone
## can pass while a toe sits an entire riser beneath the next tread.
const Athlete=preload("res://athlete.gd")
const Park=preload("res://workout_park.gd")
const DT:=1./60.
const GROWTH:=[0,0,0,0,0,0]
var bad:=0
var checks:=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<=8:push_error(why)
func run()->void:
	var park:=Park.new();root.add_child(park)
	var a:=Athlete.new();root.add_child(a)
	var routes:=[
		["stairs-north",Vector3(24.2,0,22.72),Vector3.BACK],
		["stairs-south",Vector3(24.2,0,26.67),Vector3.FORWARD],
		["ramp-up",Vector3(20.3,0,24.64),Vector3.RIGHT],
		["ramp-down",Vector3(24.35,0,24.64),Vector3.LEFT],
		["ramp-across",Vector3(22.40,0,25.9),Vector3.FORWARD]]
	for cm:int in [167,195]:
		a.set_height_cm(cm)
		for route in routes:walk_route(a,park,route,cm)
		flight(a,park,cm)
	print("Measured shoe contacts and flight: ",checks," checks, failures=",bad)
	a.free();park.free();quit(1 if bad else 0)

func place(a:Node3D,park:Node3D,where:Vector3,d:Vector3)->void:
	a.ground_motion.reset();a.reset_gait_contacts();a.position=where
	a.position.y=park.footing.height_at(where)
	a.rotation.y=atan2(-d.x,-d.z);a.walk(0.,0.,GROWTH)
func walk_route(a:Node3D,park:Node3D,route:Array,cm:int)->void:
	var direction:Vector3=route[2]
	place(a,park,route[1],direction)
	var low:=INF;var stance_gap:=0.;var shock:=0.;var covered:=0
	var last:=[INF,INF]
	for k in 122:
		var speed:=1.55*smoothstep(0.,32.,float(k))
		a.position+=direction*speed*DT
		a.position.y=a.ground_motion.advance(a.position.y,park.footing.height_at(a.position),DT,false,0.)
		a.walk(DT,speed,GROWTH)
		for side in 2:
			var model=a.anatomical_model;var bone:=7+side*6
			var map:Transform3D=model.rig.get_bone_pose(bone)*model.rig.get_bone_rest(bone).affine_inverse()
			var ankle:Vector3=a.to_global(map*Vector3(model.rest_a[bone]))
			var foot_low:=INF
			for s:Vector2 in Athlete.SOLE_PROFILE:
				var p:Vector3=a.to_global(map*(Vector3(model.rest_a[bone])+Vector3(0,s.y,s.x)))
				foot_low=minf(foot_low,p.y-park.footing.height_at(p))
			low=minf(low,foot_low)
			if a.planted[side]:stance_gap=maxf(stance_gap,foot_low);covered+=1
			if k>5 and is_finite(float(last[side])):shock=maxf(shock,absf(ankle.y-float(last[side])))
			last[side]=ankle.y
	print("Shoe ",cm," ",route[0]," worst intrusion=",maxf(0.,-low)," max held gap=",stance_gap," peak ankle dy=",shock)
	check(low>=-.005,"Shoe passes through a tread/ramp: "+str([cm,route[0],low]))
	check(covered>45 and stance_gap<.020,"Shoe did not carry weight: "+str([cm,route[0],covered,stance_gap]))
	check(shock<.080,"Vertical discontinuity: "+str([cm,route[0],shock]))

func flight(a:Node3D,park:Node3D,cm:int)->void:
	place(a,park,Vector3(0,0,28),Vector3.FORWARD)
	var joins:=0;var seen_lead:=-1;var last_lead:=-1
	var max_clear:=0.;var tucked:=0.;var raised:=0.;var frames:=0
	for k in 130:
		a.position+=Vector3.FORWARD*1.6*DT
		var floor_y:float=park.footing.height_at(a.position)
		a.position.y=a.ground_motion.advance(a.position.y,floor_y,DT,k==48,.0)
		a.walk(DT,1.6,GROWTH)
		if a.ground_motion.just_landed:joins+=1
		var clearance:float=a.position.y-floor_y
		max_clear=maxf(max_clear,clearance)
		if clearance>.29:
			var m=a.anatomical_model;var hip:Vector3=m.rig.get_bone_pose_position(0)
			var left:Vector3=m.rig.get_bone_pose_position(13);var right:Vector3=m.rig.get_bone_pose_position(7)
			var lead:=0 if right.z<left.z else 1
			if last_lead!=-1 and last_lead!=lead:seen_lead=1
			last_lead=lead;frames+=1
			tucked=maxf(tucked,maxf(left.y,right.y)-hip.y+.90)
			for hand in [4,10]:raised=maxf(raised,m.rig.get_bone_pose_position(hand).y-hip.y)
	print("Flight ",cm,": apex=",max_clear,"m, air samples=",frames,", knee gather=",tucked,", high wrist above hip=",raised)
	check(joins==1 and max_clear>.40,"No real controlled jump/landing")
	check(seen_lead<0 and frames>10,"High-flight feet cycle as if still walking")
	check(tucked>.13 and raised>.17,"Knees and opposing arm don't respond to takeoff")
