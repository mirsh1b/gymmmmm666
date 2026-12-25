extends SceneTree
const G=preload("res://game.gd");const Store=preload("res://save_slots.gd");const C=preload("res://body_composition.gd");const P=preload("res://anatomical_physique.gd")
var checks:=0;var bad:=0;var output:=""
func _initialize():call_deferred("go")
func ck(ok:bool,s:String):
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",s)
func frames(n:=4):
	for i in n:await process_frame
func go():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--png="):output=a.trim_prefix("--png=")
	if not output.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":quit(2);return
		DirAccess.make_dir_recursive_absolute(output);print("NATIVE ",DisplayServer.get_name()," ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	var g=G.new();var d:="user://mirror-body-"+str(Time.get_ticks_usec());g.save_store=Store.new(d,d+"/legacy.json");g.slot_index=1;root.add_child(g);await frames();g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false)
	# Actual unmodified career from its real slot; no fake provider/mesh substitutes.
	var before:Dictionary=g.physique.duplicate(true)
	for sz in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=sz;await frames()
		for idx in [1,0,2]:
			g.hud_text_index=idx;g.apply_hud_text_scale();g.refresh_hud();g.toggle_physique_studio();await frames();var mirror=g.physique_studio;var actual:Dictionary=C.describe(g.height_cm,g.growth,g.physique);var regions:Array=P.region_values(P.clean(g.physique,g.growth))
			ck(mirror.visible and mirror.info.text.contains("%.1f кг"%g.body_mass()) and mirror.info.text.contains("%d см"%g.height_cm) and mirror.info.text.contains("жир %.1f%%"%actual.fat_percent),"actual body composition summary")
			ck(mirror.pose_select.item_count==mirror.POSES.size() and mirror.pose_select.item_count==6,"old actual five poses + rest left unchanged")
			var px:=root.get_stretch_transform().get_scale().y;var count:=0
			for i in 8:
				var name:Label=mirror.development_labels[i].get_parent().get_child(0);var value:Label=mirror.development_labels[i];ck(value.text=="%.1f%%"%(100.*regions[i]/g.Balance.MAX_GROWTH) and name.text==P.REGION_NAMES[i],"live actual region "+name.text);ck(name.get_theme_font_size("font_size")*px>=14.,"readable muscle font");if mirror.mirror_sidebar.get_global_rect().grow(1.).encloses(name.get_global_rect()) and mirror.mirror_sidebar.get_global_rect().grow(1.).encloses(value.get_global_rect()):count+=1
			ck(count==8,"all eight names/values at once");print("MIRROR ",sz," ",idx," visible ",count,"/8; info ",mirror.info.text," font ",mirror.info.get_theme_font_size("font_size")*px)
			ck(mirror.mirror_sidebar.get_global_rect().grow(1.).encloses(mirror.info.get_global_rect()),"actual fat stays fully visible");if not output.is_empty() and idx==2:
				await frames(20);await RenderingServer.frame_post_draw;var im:=root.get_texture().get_image();ck(not im.is_empty() and im.save_png(output.path_join("mirror-%dx%d-130.png"%[sz.x,sz.y]))==OK,"actual native framebuffer")
			mirror.close_studio();await frames(6);ck(g.physique==before,"read-only mirror")
	g.queue_free();await frames();print("MIRROR RESULT ",checks," checks ",bad," failures");quit(1 if bad else 0)
