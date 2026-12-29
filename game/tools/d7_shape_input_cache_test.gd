extends SceneTree
## Exact, render-only shape cache witness on the real player and all thirty
## spawned D7 residents. Compare --baseline on the old algorithm with only
## the same diagnostic evaluation counter enabled; no native FPS inference.
const Start=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const Phys=preload("res://anatomical_physique.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const DT=1./60.
var baseline:=false
var checks:=0
var failures:=0
var app
var g
var models:Array=[]
var signatures:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<15:push_error(why)
func isolated_profile()->bool:
	var data:=OS.get_environment("APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME").replace("\\","/").simplify_path().trim_suffix("/")
	var folder:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	if data.is_empty() or not data.is_absolute_path() or not folder.begins_with(data+"/"):return false
	for part in data.split("/",false):
		if part=="dvor-d7-cache-qa" or part.begins_with("dvor-d7-cache-qa."):return true
	var audit:=RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$")
	var name:=folder.get_file()
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").simplify_path().trim_suffix("/")
	return (audit.search(name)!=null and data.get_file()=="data"
		and data.get_base_dir().get_file().begins_with("dvor-audit-project-")
		and project==data.get_base_dir().path_join("project")
		and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false))
		and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==name)
func eval_count()->int:
	var result:=0
	for m in models:result+=int(m.cz_d7_visual.shape_input_evaluations)
	return result
func weights(m)->Array:
	var out:Array=[]
	for mesh:MeshInstance3D in m.cz_d7_visual.render_meshes:
		var values:Array=[]
		for i in mesh.get_blend_shape_count():values.append(mesh.get_blend_shape_value(i))
		out.append([str(mesh.name),values])
	return out
func material_values(m)->Array:
	var out:Array=[]
	for key in ["pump","sweat","body_fat","body_mass","skin_filter","detail_level","veins_enabled"]:
		out.append(m.cz_d7_visual.skin_material.get_shader_parameter(key))
	return out
func geometry_digest(m)->String:
	var context:=HashingContext.new();context.start(HashingContext.HASH_SHA256)
	context.update(var_to_bytes(D7.vertices(m)));return context.finish().hex_encode()
func remember(m,label:String)->void:
	signatures.append([label,m.cz_d7_visual.last_shape.duplicate(true),weights(m),geometry_digest(m)])
func step(n:int)->void:
	for i in n:
		g._physics_process(DT);g._process(DT);g.athlete.anatomical_model.finish_pose_frame();g.athlete.anatomical_model.wait_tissue()
		for resident in g.npc_crowd.actors:
			if not is_instance_valid(resident):continue
			resident.set_process(false);resident._process(DT);resident.actor.anatomical_model.finish_pose_frame();resident.actor.anatomical_model.wait_tissue()
func unchanged_calls()->void:
	var all_weights:Array=[];var all_materials:Array=[]
	for m in models:
		m.cz_d7_visual.update_shape() # warm actual input after the prior pose
		all_weights.append(weights(m));all_materials.append(material_values(m))
	var total:=1500*models.size()
	for pass_id in 3:
		var old:=eval_count();var t0:=Time.get_ticks_usec()
		for iteration in 1500:
			for m in models:m.cz_d7_visual.update_shape()
		var elapsed:=Time.get_ticks_usec()-t0;var evaluated:=eval_count()-old
		print("D7_SHAPE_CACHE_STEADY models=",models.size()," calls=",total," eval=",evaluated," usec=",elapsed)
		ck(evaluated==(total if baseline else 0),"Exact identical profile/growth inputs either evaluate old path or hit new cache")
	for i in models.size():
		ck(weights(models[i])==all_weights[i] and material_values(models[i])==all_materials[i],"Stable calls preserve every skin/garment weight and material channel for each model")
func evaluate(m,label:String,must_recompute:bool=true,force:bool=false)->void:
	var count:int=m.cz_d7_visual.shape_input_evaluations
	m.cz_d7_visual.update_shape(force)
	ck(int(m.cz_d7_visual.shape_input_evaluations)-count==(1 if (baseline or must_recompute) else 0),"Evaluation contract: "+label)
func controlled_changes()->void:
	var actor=g.athlete;var m=actor.anatomical_model;var visual=m.cz_d7_visual
	var growth:Array=[.71,.30,.65,.40,.20,.92]
	var profile:=Phys.clean({"tone":3,"fat":14.25},growth)
	actor.set_height_cm(178);actor.walk(0.,0.,growth);m.set_physique(profile,growth);m.finish_pose_frame();visual.update_shape();remember(m,"explicit")
	var prev:float=D7.value(m,"Chest")
	# True in-place edit to the source dictionary: an aliased key would miss it.
	m.physique.groups[0]+=.001; evaluate(m,"in-place regional mutation")
	ck(D7.value(m,"Chest")>prev,"Exact regional mutation reaches the actual morph, no stale shared input")
	remember(m,"regional")
	# Below controller's structural .002 update threshold, retain exact visual mass.
	var before_mass:float=visual.last_shape[9];m.render_growth[0]+=.000001;evaluate(m,"tiny in-place visual growth")
	ck(float(visual.last_shape[9])>before_mass,"A sub-threshold growth input remains measurable in the real shape signature")
	remember(m,"tiny-growth")
	# Cross the existing explicit-shape agreement threshold into and out of legacy fallback.
	m.render_growth[0]+=.02;evaluate(m,"legacy fallback")
	ck(not m.explicit_shape_for(m.render_growth) and visual.last_shape.slice(0,8)==Phys.region_values(Phys.clean({"fat":m.physique.fat,"tone":m.physique.tone},m.render_growth,m.face_identity)),"Fallback derives identical anatomical regions")
	remember(m,"legacy")
	m.physique_growth=m.render_growth.duplicate();evaluate(m,"explicit growth restored")
	ck(m.explicit_shape_for(m.render_growth) and visual.last_shape.slice(0,8)==Phys.region_values(m.physique),"Explicit profile restored without using the previous legacy key")
	remember(m,"restored")
	# Tone/fat/sweat/pump/LOD have independent paths. LOD cannot change shape.
	m.physique.fat=19.75;evaluate(m,"fat changed");remember(m,"fat")
	var old_weights:Array=weights(m);m.set_visual_pump(.77);m.set_physiology([.77,0.,0.,0.,0.,0.],.4)
	m.set_geometry_level(2);evaluate(m,"pump, sweat and high geometry",false);m.set_geometry_level(0);evaluate(m,"low geometry",false)
	ck(weights(m)==old_weights and is_equal_approx(float(visual.skin_material.get_shader_parameter("sweat")),.4),"Transient material and LOD update independently; no morph was dropped")
	m.set_player_look(1,0);evaluate(m,"face mesh replacement");remember(m,"face")
	m.set_player_look(0,0);evaluate(m,"original face restoration");remember(m,"face-reset")
	actor.set_height_cm(195);evaluate(m,"actual stature change");remember(m,"stature")
	var last_shape:Array=visual.last_shape.duplicate();var expected_weights:Array=weights(m);evaluate(m,"force recompute",true,true)
	ck(visual.last_shape==last_shape and weights(m)==expected_weights,"Forced evaluation exact")
	visual.last_shape.clear();evaluate(m,"cleared original shape signature")
	ck(visual.last_shape==last_shape and weights(m)==expected_weights,"Clearing original signature forces actual morph restoration")
	# Malformed visual-only input which old numeric region helper safely handles
	# must not be cached, and may not alter the valid game/profile outside this model.
	var clean:Dictionary=m.physique.duplicate(true)
	m.physique.erase("groups");evaluate(m,"missing groups");evaluate(m,"repeat missing groups")
	ck(visual.last_shape[0]==0.,"Missing regions preserve old zero fallback")
	m.physique=clean.duplicate(true);m.physique.groups[0]=NAN;evaluate(m,"nonfinite group");evaluate(m,"repeat nonfinite group")
	ck(visual.last_shape[0]==0.,"NaN region preserves numeric fallback, never hides malformed input")
	m.physique=clean.duplicate(true);evaluate(m,"recover from malformed profile");remember(m,"recovered")
	# Repeated resident input is a distinct, immutable snapshot per model.
	var resident=models[1];var v=resident.cz_d7_visual;var other:=weights(resident)
	evaluate(resident,"resident own unchanged key",false)
	ck(weights(resident)==other and v!=visual,"One player's visual mutations did not invalidate another actor's actual meshes")
func run()->void:
	if not isolated_profile():printerr("Dedicated dvor-d7-cache-qa or project_audit private profile required");quit(2);return
	baseline=OS.get_cmdline_user_args().has("--baseline")
	seed(42872);var folder:="user://shape_cache_%d"%Time.get_ticks_usec();app=Start.instantiate();app.store=Slots.new(folder,folder+"/unused.json")
	var fixture:={"nickname":"D7 shape cache QA","height_cm":178,"growth":[.5,.5,.5,.5,.5,.5],"physique":{"tone":2,"fat":12.},"version":11,"yard_population":30,"strength":[35.,35.,35.,35.,35.,35.],"endurance":[80.,80.,80.,80.,80.,80.]}
	var written:bool=app.store.write_slot(0,fixture)==OK
	ck(written,"private game fixture")
	if not written:app.free();quit(2);return
	root.add_child(app);await process_frame;await app.start_slot(0,"D7 shape cache QA");g=app.game
	if not is_instance_valid(g) or not g.session_ready:ck(false,"actual game startup failed");quit(2);return
	g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);g.npc_crowd._render_local_roster(true)
	models.append(g.athlete.anatomical_model)
	for r in g.npc_crowd.actors:
		if is_instance_valid(r):r.set_process(false);models.append(r.actor.anatomical_model)
	ck(models.size()==31,"Actual player and all thirty residents remain alive")
	for m in models:ck(m.d7_ready() and m.cz_d7_visual.shape_input_evaluations>0,"Actual D7 initialized independently")
	step(5);var old:=eval_count();var start:=Time.get_ticks_usec();step(90)
	print("D7_SHAPE_CACHE_LIVE 90 frames models=",models.size()," eval=",eval_count()-old," usec=",Time.get_ticks_usec()-start)
	var population_shapes:Array=[]
	for m in models:
		ck(m.d7_ready() and m.cz_d7_visual.render_rig.get_bone_count()==39 and m.rig.get_bone_count()==44,"Every resident still has the actual pose and unchanged gameplay rig")
		population_shapes.append([m.face_identity,m.physique,weights(m)])
	print("D7_SHAPE_CACHE_POPULATION_DIGEST ",JSON.stringify(population_shapes).sha256_text())
	var career:Array=[g.growth,g.physique,g.strength,g.fatigue,g.records,g.height_cm,g.economy.balance,g.nutrition.kcal].duplicate(true)
	unchanged_calls();controlled_changes()
	ck(career==[g.growth,g.physique,g.strength,g.fatigue,g.records,g.height_cm,g.economy.balance,g.nutrition.kcal],"Only real renderer changed, career/control/record/food/wallet state stayed identical")
	print("D7_SHAPE_CACHE_OUTPUT_DIGEST ",JSON.stringify(signatures).sha256_text())
	print("D7_SHAPE_CACHE checks=",checks," failures=",failures)
	app.queue_free();await process_frame;quit(1 if failures else 0)
