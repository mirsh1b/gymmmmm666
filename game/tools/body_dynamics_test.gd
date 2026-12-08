extends SceneTree
const D=preload("res://body_dynamics.gd")
const A=preload("res://athlete.gd")
const R=preload("res://combat_ragdoll.gd")
const Motion=preload("res://exercise_motion.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		if failures<=20:
			push_error(msg)
func sample(rate: int,g: Array) -> Vector3:
	var d:=D.new()
	d.configure(g)
	for i in range(rate):
		d.gait_response(1.0/rate,2.6,4.0,2.0,0.3,1.0)
	return d.angle
func _run() -> void:
	var light: Array=[0,0,0,0,0,0]
	var heavy: Array=[1.6,1.6,1.6,1.6,1.6,1.6]
	for g in [light,[1.3,1.3,1.3,1.3,1.3,1.3],heavy]:
		var masses:=D.segment_masses(g)
		var total:=0.0
		for m in masses:
			total+=m
			check(m>0.0,"Positive segment mass")
		check(absf(total-D.Balance.body_mass(g))<0.0001,"Segment masses sum to actual athlete kg")
		check(is_equal_approx(masses[7],masses[8]),"Symmetric arm mass")
	var d:=D.new()
	d.configure(heavy)
	var heavy_response:=d.gait_response(1.0/30.0,2.6,4.0,2.0,0.3,1.0).length()
	d.reset()
	d.configure(light)
	var light_response:=d.gait_response(1.0/30.0,2.6,4.0,2.0,0.3,1.0).length()
	check(heavy_response<light_response,"Higher inertia slows the same acceleration response")
	check(sample(30,heavy).distance_to(sample(120,heavy))<0.00001,"120Hz fixed integration agrees at 30Hz")
	check(sample(60,heavy).distance_to(sample(120,heavy))<0.00001,"120Hz fixed integration agrees at 60Hz")
	for i in range(360):
		d.gait_response(1.0/120.0,0.0,0.0,0.0,0.0,0.0)
	check(d.angle.length()<0.0001,"Inertia settles after stopping")
	var motion:=Motion.new()
	var peak:=0.0
	for i in range(120):
		motion.pendulum(Vector3(0.12*sin(float(i)*TAU/120.0),1.0,0.0),1.0/60.0,30.0)
		peak=maxf(peak,absf(motion.lateral_weight_angle))
	check(peak>0.005,"Side acceleration drives the suspended weight")
	for i in range(240):
		motion.pendulum(Vector3(0,1,0),1.0/60.0,30.0)
	check(absf(motion.lateral_weight_angle)<0.005,"Lateral weight swing settles")
	var actor:=A.new()
	root.add_child(actor)
	actor.walk(0.0,0.0,heavy)
	for ex in [0,5]:
		actor.walk(0.0,0.0,heavy)
		var anchors: Array=[]
		for frame in range(121):
			var phase: float=0.5-0.5*cos(float(frame)/120.0*TAU)
			actor.pose(ex,phase,0.1,0.9,20.0,heavy,0,false,1.0,1.0/60.0,ex,1.1)
			if frame==0:
				anchors=actor.last_pose.hands.duplicate()
			for side in range(2):
				check(Vector3(actor.last_pose.hands[side]).distance_to(anchors[side])<0.0001,"Inertia cannot move equipment contact")
				check(actor.anatomical_model.last_target_errors[side]<0.04,"Heavy athlete grip remains fitted")
	# The source is intentionally still an exercise pose, not a walking frame.
	var workout_fall:=R.new()
	workout_fall.setup(actor,heavy)
	check(workout_fall.points.size()==15,"Ragdoll can start directly from exercise overlay")
	workout_fall.release(Vector3.BACK,false)
	for i in range(60):
		workout_fall.advance(1.0/120.0)
	for p in workout_fall.points:
		check(p.is_finite(),"Exercise release produces finite particles")
	var r:=R.new()
	actor.walk(0.0,0.0,heavy)
	r.premium=true
	r.setup(actor,heavy)
	check(r.points.size()==15 and absf(r.body_mass_kg-130.0)<0.001,"Fall uses actual heavyweight mass")
	check(r.contact_radii[1]>R.RADII[1],"Heavy torso has a larger collision envelope")
	r.impact(Vector3.BACK,20.0,false)
	r.release(Vector3.BACK,false)
	for i in range(240):
		r.advance(1.0/120.0)
		for p in r.points:
			check(p.is_finite(),"Passive body remains finite")
	check(r.landed,"Passive fall contacts floor")
	check(r.center_of_mass.is_finite(),"Physical center of mass remains finite")
	for link in r.links:
		check(absf(r.points[int(link[0])].distance_to(r.points[int(link[1])])-float(link[2]))<0.12,"Passive bone links stay bounded")
	actor.queue_free()
	await process_frame
	print("Body dynamics failures: ",failures)
	quit(0 if failures==0 else 1)
