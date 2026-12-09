extends SceneTree

const Athlete=preload("res://athlete.gd")
const Fighter=preload("res://combat_fighter.gd")
const Pose=preload("res://combat_animation.gd")

const FRAME_COUNT:=18
const SHAPE: Array=[0.7,0.7,0.7,0.7,0.7,0.7]
const META_KEYS: Array=[
	"combat_ragdoll","combat_pose_state","combat_pose_from","combat_pose_time",
	"boxing_age","boxing_origin","boxing_direction","boxing_phase","boxing_speed",
	"boxing_guard_weight","boxing_reaction","boxing_reaction_zone","boxing_blocked",
	"boxing_last_feet","boxing_step_active","boxing_step_anchors","boxing_anchors","boxing_mocap",
	"boxing_getup_source","finish_origin"
]

var output: String
var stage: Node3D
var attacker_actor: Athlete
var defender_actor: Athlete
var attacker: Fighter
var defender: Fighter
var camera: Camera3D
var failures:=0

func _initialize() -> void:
	call_deferred("_run")

func capture(scenario: String,frame: int) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var image: Image=root.get_texture().get_image()
	var path:=output.path_join("%s_%02d.png" % [scenario,frame])
	if image==null or image.is_empty() or image.save_png(path)!=OK:
		failures+=1
		push_error("Cannot save animation review frame: "+path)

func reset_pair() -> void:
	attacker.configure({})
	defender.configure({})
	for actor in [attacker_actor,defender_actor]:
		actor.motion_mode=-1
		for key in META_KEYS:
			if actor.has_meta(key):
				actor.remove_meta(key)
	attacker_actor.position=Vector3(-0.50,0,0)
	attacker_actor.rotation.y=-PI*0.5
	defender_actor.position=Vector3(0.50,0,0)
	defender_actor.rotation.y=PI*0.5
	attacker_actor.walk(0.0,0.0,SHAPE)
	defender_actor.walk(0.0,0.0,SHAPE)

func _run() -> void:
	output=ProjectSettings.globalize_path("user://combat-animation-review")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			output=arg.trim_prefix("--output=")
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO
	root.size=Vector2i(640,640)
	stage=Node3D.new()
	root.add_child(stage)
	var world:=WorldEnvironment.new()
	var environment:=Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color("#39434d")
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color("#d6e4ef")
	environment.ambient_light_energy=0.64
	world.environment=environment
	stage.add_child(world)
	var sun:=DirectionalLight3D.new()
	stage.add_child(sun)
	sun.rotation_degrees=Vector3(-35,-38,0)
	sun.light_energy=1.35
	sun.shadow_enabled=true
	var floor_node:=MeshInstance3D.new()
	var floor_mesh:=BoxMesh.new()
	floor_mesh.size=Vector3(8,0.1,8)
	floor_node.mesh=floor_mesh
	floor_node.position.y=-0.05
	var floor_material:=StandardMaterial3D.new()
	floor_material.albedo_color=Color("#53595c")
	floor_node.material_override=floor_material
	stage.add_child(floor_node)
	attacker_actor=Athlete.new()
	stage.add_child(attacker_actor)
	defender_actor=Athlete.new()
	stage.add_child(defender_actor)
	camera=Camera3D.new()
	stage.add_child(camera)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.8
	camera.position=Vector3(2.5,1.55,-4.2)
	camera.look_at(Vector3(0,0.92,0))
	camera.current=true
	attacker=Fighter.new()
	defender=Fighter.new()
	reset_pair()
	await render_attack("jab",Fighter.QUICK,-1)
	await render_attack("cross",Fighter.QUICK,1)
	await render_attack("hook",Fighter.HEAVY,0)
	await render_attack("uppercut",Fighter.HEAVY,1)
	await render_attack("body_hook",Fighter.HEAVY,2)
	await render_reaction("head_hit","head",false,false)
	await render_reaction("body_hit","body",false,true)
	await render_reaction("high_block","head",true,false)
	await render_reaction("low_block","body",true,false)
	await render_dodge("slip_left",Vector3.LEFT)
	await render_dodge("slip_right",Vector3.RIGHT)
	await render_dodge("weave_forward",Vector3.FORWARD)
	await render_ko_getup()
	if failures>0:
		push_error("Animation review failed to write %d frames" % failures)
		quit(1)
		return
	print("Combat animation review complete: "+output)
	quit(0)

func render_attack(name: String,action: int,style: int) -> void:
	reset_pair()
	if action==Fighter.QUICK:
		attacker.side=1 if style<0 else -1
	else:
		attacker.attacks_started=style
	if not attacker.begin(action):
		failures+=1
		push_error("Could not start review attack: "+name)
		return
	var body_target: bool=action==Fighter.HEAVY and style==2
	Pose.pose(defender_actor,defender,SHAPE,0.0,0.0,1.0/60.0,1.0,0.0)
	var hit_done:=false
	var contact_frame:=roundi(float(FRAME_COUNT-1)*attacker.contact/maxf(attacker.duration,0.001))
	for frame in range(FRAME_COUNT):
		attacker.age=attacker.duration*float(frame)/float(FRAME_COUNT-1)
		if frame==contact_frame:
			attacker.age=attacker.contact
		if not hit_done and attacker.age>=attacker.contact:
			hit_done=true
			var zone: String="body" if body_target else "head"
			defender.receive(11.0 if action==Fighter.QUICK else 22.0,action==Fighter.HEAVY,true,true)
			Pose.react(defender_actor,float(attacker.side),action==Fighter.HEAVY,false,zone,3.5 if action==Fighter.HEAVY else 2.8)
			var rig: Variant=defender_actor.get_meta("combat_ragdoll",null)
			if rig!=null:
				var point:=Vector3(0,1.08,-0.08) if body_target else Vector3(0,1.43,-0.10)
				var direction:=defender_actor.to_local(defender_actor.global_position+Vector3.RIGHT)
				rig.impact(direction,22.0 if action==Fighter.HEAVY else 11.0,action==Fighter.HEAVY,false,point)
		if defender.state==Fighter.STAGGER:
			defender.age=minf(defender.duration,defender.age+1.0/60.0)
		var aim_local:=Vector3(0,1.43,-0.10)
		if body_target:
			aim_local=Vector3(0,1.08,-0.08)
		var aim:=attacker_actor.to_local(defender_actor.to_global(aim_local))
		Pose.pose(attacker_actor,attacker,SHAPE,float(frame)/60.0,0.0,1.0/60.0,1.0,0.0,aim)
		Pose.pose(defender_actor,defender,SHAPE,float(frame)/60.0,0.0,1.0/60.0,1.0,0.0)
		await capture(name,frame)

func render_reaction(name: String,zone: String,blocked: bool,heavy: bool) -> void:
	reset_pair()
	if blocked:
		defender.set_guard(true)
	Pose.pose(defender_actor,defender,SHAPE,0.0,0.0,1.0/60.0,1.0,0.0)
	defender.receive(14.0,heavy,true,true)
	Pose.react(defender_actor,-1.0,heavy,blocked,zone,3.2)
	var rig: Variant=defender_actor.get_meta("combat_ragdoll",null)
	if rig!=null:
		rig.impact(Vector3.FORWARD,14.0,heavy,blocked,Vector3(0,1.25,-0.10))
	for frame in range(FRAME_COUNT):
		if defender.state==Fighter.STAGGER:
			defender.age=defender.duration*float(frame)/float(FRAME_COUNT-1)
		Pose.pose(attacker_actor,attacker,SHAPE,float(frame)/60.0,0.0,1.0/60.0,1.0,0.0)
		Pose.pose(defender_actor,defender,SHAPE,float(frame)/60.0,0.0,1.0/60.0,1.0,0.0)
		await capture(name,frame)

func render_dodge(name: String,direction: Vector3) -> void:
	reset_pair()
	if not attacker.begin(Fighter.DODGE):
		failures+=1
		return
	for frame in range(FRAME_COUNT):
		attacker.age=attacker.duration*float(frame)/float(FRAME_COUNT-1)
		attacker_actor.position+=attacker_actor.global_basis*direction*(0.24/float(FRAME_COUNT-1))
		Pose.pose(attacker_actor,attacker,SHAPE,float(frame)/60.0,1.5,1.0/60.0,1.0,0.0)
		Pose.pose(defender_actor,defender,SHAPE,float(frame)/60.0,0.0,1.0/60.0,1.0,0.0)
		await capture(name,frame)

func render_ko_getup() -> void:
	reset_pair()
	Pose.pose(attacker_actor,attacker,SHAPE,0.0,0.0,1.0/60.0,1.0,0.0)
	attacker.ko_source=attacker_actor.last_pose.duplicate(true)
	attacker.ko_side=-1.0
	attacker.ko_heavy=true
	attacker.state=Fighter.KO
	for frame in range(FRAME_COUNT):
		Pose.pose(attacker_actor,attacker,SHAPE,float(frame)/60.0,0.0,1.0/60.0,1.0,0.0)
		await capture("knockdown",frame)
	attacker.state=Fighter.GETUP
	attacker.duration=Fighter.GETUP_TIME
	attacker.age=0.0
	for frame in range(FRAME_COUNT):
		attacker.age=attacker.duration*float(frame)/float(FRAME_COUNT-1)
		Pose.pose(attacker_actor,attacker,SHAPE,1.0+float(frame)/60.0,0.0,1.0/60.0,1.0,0.0)
		await capture("getup",frame)
