extends "res://tools/pbr_skin_render.gd"
## Controlled diagnostic for the owner's three-quarter torso view. The camera,
## pose, mesh and vertex program stay the same. Only this test process ever
## substitutes a fragment program. It is not a gameplay material variant.
const Physiology=preload("res://anatomical_physique.gd")

func stripped_shader(original:Shader) -> Shader:
	var s:=original.code
	var start:=s.find("float macro=anatomical_relief(")
	if start<0:return null
	var end:=s.find(";",start)
	if end<start:return null
	# Also removes only the AO/tint derived from THIS fragment height. Shading
	# of real geometry, pores, vascularity, lights and every vertex stays on.
	var replacement:=s.substr(0,start)+"float macro=0.0"+s.substr(end)
	var diagnostic:=Shader.new()
	diagnostic.code=replacement
	return diagnostic

func _run() -> void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		push_error("Use native Forward+");quit(1);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.min_size=Vector2i.ZERO;root.size=Vector2i(640,760)
	var world:=Node3D.new();root.add_child(world)
	var we:=WorldEnvironment.new();var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color("#282d34")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#d4ddeb");env.ambient_light_energy=0.55
	we.environment=env;world.add_child(we)
	key=DirectionalLight3D.new();world.add_child(key)
	key.rotation_degrees=Vector3(-34,-35,0);key.light_color=Color("#fff0df");key.light_energy=1.15
	rim=DirectionalLight3D.new();world.add_child(rim)
	rim.rotation_degrees=Vector3(-34,135,0);rim.light_color=Color("#c4dcff");rim.light_energy=0.65
	actor=Athlete.new();world.add_child(actor)
	var m=actor.anatomical_model
	m.apply_skin_quality(3,true);m.set_high_geometry(true)
	m.head_accessories.set_process(false)
	camera=Camera3D.new();world.add_child(camera);camera.current=true
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL;camera.size=0.83
	camera.position=Vector3(0,1.25,-6);camera.look_at(Vector3(0,1.25,0))
	actor.rotation_degrees.y=45
	var skin:ShaderMaterial=m.material_slots[0]
	var original:Shader=skin.shader
	var alternate:=stripped_shader(original)
	if alternate==null:
		push_error("Macro control cannot be isolated on this version");quit(1);return
	for style in [["115",1.30],["130",1.60]]:
		var g:Array=[];g.resize(6);g.fill(style[1]);actor.walk(0.0,0.0,g)
		m.set_physique(Physiology.clean({"fat":14.0,"tone":3},g),g)
		m.set_physiology(Physiology.zero6(),0.0);m.refresh_muscle_uniforms(true)
		var mesh:Mesh=m.body.mesh
		await capture("torso_"+style[0]+"_normal")
		# Duplicating the material preserves the actor's current uniform values.
		var ablated:=ShaderMaterial.new();ablated.shader=alternate
		for param in original.get_shader_uniform_list():
			var v:Variant=skin.get_shader_parameter(param.name)
			if v!=null:ablated.set_shader_parameter(param.name,v)
		var output:MeshInstance3D=m.body
		var changed:Array[int]=[]
		for k in output.mesh.get_surface_count():
			if output.get_surface_override_material(k)==skin:
				changed.append(k);output.set_surface_override_material(k,ablated)
		if changed.is_empty():push_error("No body material was compared");failures+=1
		await capture("torso_"+style[0]+"_no_fragment_macro")
		for k in changed:output.set_surface_override_material(k,skin)
		if m.body.mesh!=mesh:push_error("Diagnostic replaced the body mesh");failures+=1
		# Review the reachable lower-cost NPC path separately. This is not
		# part of the ablation pair: LOD, geometry and material really change.
		m.apply_skin_quality(1,true);m.set_geometry_level(0)
		await capture("torso_"+style[0]+"_npc_tier1")
		m.apply_skin_quality(3,true);m.set_geometry_level(2)
	print("Same-geometry torso diagnostic + two actual NPC LOD samples, failures=",failures)
	quit(1 if failures>0 else 0)
