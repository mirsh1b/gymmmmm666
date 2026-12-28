extends SceneTree
## Tests actual imported eye geometry, clear cornea and original texture, per-resident material state and
## the pre-existing stable roster. Headless checks do not certify GPU output.
const Athlete=preload("res://athlete.gd")
const Peer=preload("res://remote_athlete.gd")
const Crowd=preload("res://npc_crowd.gd")
const Faces=preload("res://npc_faces.gd")
const G=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Iris=preload("res://assets/cz_d7/d7_resident_iris.gdshader")
const NAMES=["Eye2_Eye_0","Eye3_Eye_0","Eye2_Eye_TransP_0","Eye3_Eye_TransP_0"]
var n:=0
var bad:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,why:String)->void:
	n+=1
	if not ok:
		bad+=1
		if bad<16:push_error(why)
func parts(model)->Array:
	var out:=[]
	for name_ in NAMES:
		var b=model.cz_d7_visual.imported.find_child(name_,true,false)
		if b is MeshInstance3D:out.append(b)
	return out
func mats(a:Array)->Array:
	return [a[0].get_active_material(0),a[1].get_active_material(0),a[2].get_active_material(0),a[3].get_active_material(0)]
func unchanged_source(a:Array)->Array:
	var out:=[]
	for b in a:
		var m=b.mesh;var sm=m.surface_get_material(0);out.append([m,b.skin,b.skeleton,hash(m.surface_get_arrays(0)),m.get_blend_shape_count(),sm,sm.albedo_color,sm.albedo_texture,sm.transparency,sm.metallic,sm.roughness,sm.metallic_specular,sm.cull_mode,sm.depth_draw_mode,sm.blend_mode,sm.render_priority])
	return out
func near(a:float,b:float)->bool:return absf(a-b)<.00001
func bound(model,w:Array,id:int,atlas:Texture2D,glass:Array)->void:
	var actual:=mats(w)
	var source:StandardMaterial3D=glass[0];var shell:StandardMaterial3D=actual[2] as StandardMaterial3D
	ck(glass[0]==glass[1] and w[2].mesh.surface_get_material(0)==glass[0] and w[3].mesh.surface_get_material(0)==glass[1],"Both actual corneas still share the unmodified licensed source material")
	ck(shell!=null and shell!=source and actual[3]==shell and shell==model.cz_d7_visual.cornea_material and w[2].get_surface_override_material(0)==shell and w[3].get_surface_override_material(0)==shell,"One private clear shell is shared only by this actor's two genuine corneas")
	if shell==null:return
	var original_linear:=source.albedo_color.srgb_to_linear();var corrected_linear:=shell.albedo_color.srgb_to_linear()
	ck(near(source.metallic,.5) and near(source.roughness,1.) and near(source.metallic_specular,.5) and near(original_linear.r,.5) and near(original_linear.g,.5) and near(original_linear.b,.5) and near(source.albedo_color.a,.1),"Exact original licensed gray metallic shell is still intact")
	ck(near(shell.metallic,0.) and near(shell.roughness,.18) and near(shell.metallic_specular,.40) and near(corrected_linear.r,.04) and near(corrected_linear.g,.04) and near(corrected_linear.b,.04),"Restraint: dielectric shell uses measured neutral .04 LINEAR scatter, .18 roughness and .40 specular")
	ck(shell.albedo_color.a==source.albedo_color.a and shell.transparency==source.transparency and shell.cull_mode==source.cull_mode and shell.depth_draw_mode==source.depth_draw_mode and shell.blend_mode==source.blend_mode and shell.render_priority==source.render_priority,"Exact opacity/transparency, cull, depth, blend and priority preserved")
	ck(shell.albedo_texture==source.albedo_texture and shell.roughness_texture==source.roughness_texture and shell.normal_texture==source.normal_texture and source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED,"Shell texture references preserved; no replacement for opaque iris")
	if id<0:
		ck(actual[0]==w[0].mesh.surface_get_material(0) and actual[1]==w[1].mesh.surface_get_material(0) and w[0].get_surface_override_material(0)==null and w[1].get_surface_override_material(0)==null,"No colored override on player/peer/reset")
		return
	var sm:ShaderMaterial=actual[0]
	ck(sm!=null and actual[1]==sm and sm.shader==Iris and sm.get_shader_parameter("eye_atlas")==atlas,"Both opaque eyes use canonical atlas and loaded active shader")
	if sm!=null:
		ck(sm.get_shader_parameter("iris_tint")==Faces.IRIS_COLORS[int(Faces.profile(id)[9])] and model.face_identity==id,"Actual iris color follows tenth stable identity trait")
		ck(sm.get_shader_parameter("eye_roughness")==w[0].mesh.surface_get_material(0).roughness and sm.get_shader_parameter("eye_specular")==w[0].mesh.surface_get_material(0).metallic_specular,"Original roughness and glint")
func inspect_uv(a:Array)->void:
	for side in 2:
		var arr:Array=a[side].mesh.surface_get_arrays(0);var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
		var verts:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
		ck(verts.size()==[348,353][side] and uv.size()==verts.size() and ix.size()>600,"Genuine indexed opaque eyeball and assigned UVs")
		var min_r:=INF;var max_r:=0.;var inner:=0;var textured_faces:=0
		for i in uv.size():
			var r:=uv[i].distance_to(Vector2(.5,.5));min_r=minf(min_r,r);max_r=maxf(max_r,r)
			if r>.078 and r<.209:inner+=1
		for i in range(0,ix.size(),3):
			var center:Vector2=(uv[ix[i]]+uv[ix[i+1]]+uv[ix[i+2]])/3.
			if center.distance_to(Vector2(.5,.5))>.09 and center.distance_to(Vector2(.5,.5))<.195:textured_faces+=1
		ck(min_r<.03 and max_r>.499 and max_r<.501 and inner==48 and textured_faces==66,"Original UV samples pupil, iris annulus and sclera, in both eyes")
		var src:StandardMaterial3D=a[side].mesh.surface_get_material(0);var cornea:StandardMaterial3D=a[side+2].mesh.surface_get_material(0)
		ck(src.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED and cornea.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED and cornea.albedo_color.a<.2,"Transparent shell is not accidentally chosen as pigment material")
		var shell_node:MeshInstance3D=a[side+2];var shell_arr:Array=shell_node.mesh.surface_get_arrays(0)
		var shell_v:PackedVector3Array=shell_arr[Mesh.ARRAY_VERTEX];var shell_uv:PackedVector2Array=shell_arr[Mesh.ARRAY_TEX_UV];var shell_ix:PackedInt32Array=shell_arr[Mesh.ARRAY_INDEX]
		ck(shell_v.size()==736 and shell_uv.size()==736 and shell_ix.size()==352*3 and shell_node.skin!=null and shell_node.mesh!=a[side].mesh,"Correct optical override on genuine 736-vertex/352-face paired shells; no shape substitution")
func crop_rings(tex:Texture2D)->void:
	var img:=tex.get_image();ck(img!=null and img.get_size()==Vector2i(1024,1024),"Actual licensed atlas is readable")
	if img==null or img.get_size()!=Vector2i(1024,1024):return
	var sample_min:=1.;var sample_max:=0.
	for i in 64:
		var dir:=Vector2.from_angle(float(i)*TAU/64.);var c:=Vector2(.5,.5)
		var pupil:=img.get_pixelv(Vector2i((c+dir*.06)*1024.));var iris:=img.get_pixelv(Vector2i((c+dir*.15)*1024.))
		var rim:=img.get_pixelv(Vector2i((c+dir*.218)*1024.));var white:=img.get_pixelv(Vector2i((c+dir*.25)*1024.))
		ck(pupil.r<.025 and pupil.g<.025 and pupil.b<.025 and white.r>.7 and white.g>.6,"Real dark pupil and bright white safely outside mask at angle "+str(i))
		ck(iris.r>iris.b and rim.get_luminance()<white.get_luminance(),"Real source iris has brown fibres and dark outer limbal ring")
		sample_min=minf(sample_min,iris.get_luminance());sample_max=maxf(sample_max,iris.get_luminance())
	ck(sample_max-sample_min>.10,"Original iris fibres have measurable contrast")
# On a desktop renderer, compare the live material's framebuffer, not just
# uniforms; the same original atlas and camera are used for all four tints.
func native_pixels(model,w:Array)->void:
	var native:=DisplayServer.get_name()!="headless"
	if not native:
		ck(not OS.get_cmdline_user_args().has("--require-iris-render"),"Native iris framebuffer was required but no desktop renderer is available")
		print("D7_IRIS_NATIVE not run (headless)")
		return
	var vp:=SubViewport.new();vp.size=Vector2i(256,256);vp.own_world_3d=true;vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(vp)
	var scene:=Node3D.new();vp.add_child(scene)
	var light:=WorldEnvironment.new();var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color.BLACK
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color.WHITE;env.ambient_light_energy=1.
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED;light.environment=env;scene.add_child(light)
	var surface:=MeshInstance3D.new();var plane:=QuadMesh.new();plane.size=Vector2(2.,2.);surface.mesh=plane;scene.add_child(surface)
	var cam:=Camera3D.new();cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.size=2.;cam.position.z=2.;scene.add_child(cam);cam.current=true
	var images:Array[Image]=[]
	for id in [2,1,0,8]: # Existing NPCs whose traits are brown, green, blue and hazel.
		model.set_face_identity(id);surface.material_override=w[0].get_active_material(0)
		await process_frame;await RenderingServer.frame_post_draw
		var img:=vp.get_texture().get_image();ck(img!=null and img.get_size()==vp.size,"Native framebuffer read")
		if img==null:vp.queue_free();return
		images.append(img)
	var seen:=0;var safe:=0
	for j in range(1,images.size()):
		var changed:=0;var leaks:=0
		for y in range(1,255,2):
			for x in range(1,255,2):
				var r:float=((Vector2(x,y)+Vector2(.5,.5))/256.).distance_to(Vector2(.5,.5))
				var a:Color=images[0].get_pixel(x,y);var b:Color=images[j].get_pixel(x,y)
				var d:=maxf(absf(a.r-b.r),maxf(absf(a.g-b.g),absf(a.b-b.b)))
				if r>.09 and r<.19 and d>2./255.:changed+=1
				if r<.065 or r>.23:
					safe+=1
					if d>1.5/255.:leaks+=1
		seen+=changed;ck(changed>200 and leaks==0,"Real iris pigment changes, protected source pixels do not")
	print("D7_IRIS_NATIVE ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name()," changed iris samples ",seen,", protected samples ",safe)
	vp.queue_free();await process_frame
func run()->void:
	var actor:=Athlete.new();root.add_child(actor);var m=actor.anatomical_model
	var peer:=Peer.new();root.add_child(peer);var pm=peer.actor.anatomical_model
	var w:=parts(m);var wp:=parts(pm);ck(w.size()==4 and wp.size()==4,"Four real licensed eye surfaces on each active rig")
	if w.size()!=4 or wp.size()!=4:quit(1);return
	var orig:=mats(w);var glasses:=[w[2].mesh.surface_get_material(0),w[3].mesh.surface_get_material(0)];var atlas:Texture2D=orig[0].albedo_texture
	var player_shell:StandardMaterial3D=orig[2];var peer_shell:StandardMaterial3D=wp[2].get_active_material(0)
	ck(player_shell!=peer_shell and w[2].mesh==wp[2].mesh and w[3].mesh==wp[3].mesh,"Player and peer share geometry, not a mutable optical material")
	var stamp:=unchanged_source(w);var digest:=hash(atlas.get_image().get_data())
	ck(orig[0]==orig[1] and atlas!=null and orig[1].albedo_texture==atlas,"Both eyes originally share same painted source")
	var uniforms:={}
	for d in Iris.get_shader_uniform_list():uniforms[String(d.name)]=int(d.type)
	ck(uniforms.get("eye_atlas")==TYPE_OBJECT and uniforms.has("iris_tint") and uniforms.has("eye_roughness") and uniforms.has("eye_specular"),"Godot native shader frontend exposes expected typed uniforms")
	bound(m,w,-1,atlas,glasses);bound(pm,wp,-1,atlas,glasses);inspect_uv(w);crop_rings(atlas)
	var tones:={};var first:ShaderMaterial;var g:=[.3,.3,.3,.3,.3,.3]
	for id in 30:
		m.set_face_identity(id);bound(m,w,id,atlas,glasses)
		var mat:ShaderMaterial=w[0].get_active_material(0)
		if first==null:first=mat
		ck(mat==first,"One private material reused by this actor")
		tones[mat.get_shader_parameter("iris_tint")]=true
		bound(pm,wp,-1,atlas,glasses)
	ck(tones.size()==4,"Four canonical colors; not a new random trait")
	m.set_face_identity(3);pm.set_face_identity(1)
	bound(pm,wp,1,atlas,glasses)
	ck(wp[0].get_active_material(0)!=first and wp[0].mesh==w[0].mesh,"Different actors never share mutable eye material")
	actor.rotation.y=1.1;actor.pose(0,.65,0.,1.,0.,g);m.set_outfit([6,0,0,0]);bound(m,w,3,atlas,glasses)
	pm.set_face_identity(-1);bound(pm,wp,-1,atlas,glasses);bound(m,w,3,atlas,glasses)
	m.set_face_identity(-1);bound(m,w,-1,atlas,glasses)
	ck(w[2].get_active_material(0)==player_shell and wp[2].get_active_material(0)==peer_shell,"Clear shells survive all face changes, pose, outfit and identity reset without reallocation")
	ck(unchanged_source(w)==stamp and hash(atlas.get_image().get_data())==digest,"Source vertices, UV, binds, textures and material data stay untouched")
	# Production crowd validates all slot IDs and drives the real NPC actors.
	var path:="user://d7_iris_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()];var game:=G.new();game.save_store=Slots.new(path,path+"/unused.json");game.slot_index=0;game.nickname="Радужка"
	ck(game.save_game(),"Create synthetic career");root.add_child(game);await process_frame
	game.set_process(false);game.set_physics_process(false);var crowd=game.npc_crowd;crowd._render_local_roster(true)
	await native_pixels(m,w)
	var seen:={};var material_ids:={};var shell_ids:={};var profiles:=hash(crowd.profiles);var before:Array=[game.growth.duplicate(),game.physique.duplicate(true),game.economy.snapshot(),game.outfit.duplicate(),game.records.duplicate(true)]
	for i in crowd.actors.size():
		var resident=crowd.actors[i]
		if not is_instance_valid(resident):continue
		var nm=resident.actor.anatomical_model;var nw:=parts(nm);bound(nm,nw,i,atlas,glasses)
		var mt:ShaderMaterial=nw[0].get_active_material(0);material_ids[mt.get_instance_id()]=true;seen[mt.get_shader_parameter("iris_tint")]=true
		var cm:StandardMaterial3D=nw[2].get_active_material(0);shell_ids[cm.get_instance_id()]=true
		ck(cm!=player_shell and cm!=peer_shell,"Resident clear shells are not shared across actors")
	ck(material_ids.size()==30 and seen.size()==4,"Thirty real residents own thirty private materials and share just the source atlas")
	ck(shell_ids.size()==30,"All thirty real residents own separate clear-shell resources")
	var game_eyes:=parts(game.athlete.anatomical_model);bound(game.athlete.anatomical_model,game_eyes,-1,atlas,glasses)
	var game_shell:StandardMaterial3D=game_eyes[2].get_active_material(0)
	ck(not shell_ids.has(game_shell.get_instance_id()) and game_shell!=player_shell and game_shell!=peer_shell,"Actual career player owns its own clear shell")
	ck(unchanged_source(w)==stamp and hash(atlas.get_image().get_data())==digest,"Full roster and player setup leave all shared original eye resources unchanged")
	ck(hash(crowd.profiles)==profiles and [game.growth,game.physique,game.economy.snapshot(),game.outfit,game.records]==before and game.save_game(),"Purely visual: canonical roster, wallet, growth, outfit and records unchanged")
	var saved:=game.save_store.read_slot(0);ck(not saved.has("iris") and not saved.has("iris_tint") and not saved.has("cornea") and not saved.has("cornea_material"),"No new career data")
	game.queue_free();actor.queue_free();peer.queue_free();await process_frame
	for file in DirAccess.get_files_at(path):DirAccess.remove_absolute(ProjectSettings.globalize_path(path.path_join(file)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("D7_IRIS ",n," checks, ",bad," failures; actual resident materials ",material_ids.size(),", colors ",seen.size(),", clear shells ",shell_ids.size());quit(1 if bad else 0)
