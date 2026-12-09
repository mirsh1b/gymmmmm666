extends SceneTree
const Athlete=preload("res://athlete.gd")
const Rig=preload("res://combat_ragdoll.gd")
const Desktop=preload("res://desktop_connection.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)

func _run() -> void:
	var parsed_link:=Desktop.parse_link("https://example.com/build/123/#key=abcdefghijklmnopqrstuvwxyz")
	check(str(parsed_link.get("url",""))=="wss://example.com/ws","HTTPS endpoint")
	check(Desktop.parse_link("file:///tmp/").is_empty(),"invalid endpoint")
	var actor:=Athlete.new()
	root.add_child(actor)
	var finals: Array=[]
	var shapes: Array=[[0.0,0.0,0.0,0.0,0.0,0.0],[0.6,0.2,0.7,0.4,0.4,0.6],[1.0,1.0,1.0,1.0,1.0,1.0]]
	for shape in shapes:
		for direction in [Vector3.BACK,Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD]:
			actor.walk(0.0,0.0,shape)
			var r:=Rig.new()
			r.premium=true
			r.setup(actor,shape)
			check(r.points.size()==15,"full anatomy")
			r.impact(direction,22.0,true,false,r.points[2])
			r.release(direction,true)
			for i in range(120):
				r.advance(1.0/60.0)
				for p in r.points:
					check(p.is_finite() and p.y>=-0.01,"finite nonpenetrating joint")
			check(r.landed,"ground contact")
			check(r.ground_impacts>0 and r.peak_ground_speed>0.0,"impact metrics")
			check(r.points[0].y<0.7,"body falls")
			var pose: Dictionary=r.pose()
			check(Vector3(pose.head).is_finite(),"valid visible pose")
			finals.append(r.points[2])
			for link in r.links:
				var length: float=r.points[int(link[0])].distance_to(r.points[int(link[1])])
				check(absf(length-float(link[2]))<0.14,"bounded limb lengths")
			r.impact(direction,10.0,false)
			check(not r.sleeping,"impact wakes settled body")
	check(Vector3(finals[0]).distance_to(Vector3(finals[1]))>0.12,"different directions yield different falls")
	# A confirmed hit keeps the driven skeleton continuous before the same
	# rig is released into the fall; release itself must not snap joints.
	actor.walk(0.0,0.0,shapes[1])
	var transition:=Rig.new()
	transition.premium=true
	transition.setup(actor,shapes[1])
	var standing: Dictionary=actor.last_pose.duplicate(true)
	transition.set_target(actor,standing,0.85)
	transition.advance(1.0/60.0)
	var before_hit: Dictionary=transition.pose()
	transition.impact(Vector3.FORWARD,22.0,true,false,transition.points[2])
	transition.set_target(actor,standing,0.42)
	transition.advance(1.0/60.0)
	var after_hit: Dictionary=transition.pose()
	check(Vector3(before_hit.head).distance_to(Vector3(after_hit.head))<0.20,"Hit recoil blends through the existing driven pose")
	transition.release(Vector3.FORWARD,true)
	var before_release: Dictionary=transition.pose()
	check(Vector3(before_release.head).distance_to(Vector3(after_hit.head))<0.001,"Ragdoll release preserves the impact pose without a hard switch")
	transition.advance(1.0/60.0)
	for joint in transition.points:
		check(joint.is_finite() and joint.y>=-0.01,"Transition ragdoll remains finite and above the floor")
	actor.queue_free()
	await process_frame
	print("PC physical ragdoll tests: ",failures," failures")
	quit(0 if failures==0 else 1)
