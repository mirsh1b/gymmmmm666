extends SceneTree
# One untouched athlete and the same two public legacy shops. Counts fully visible controls, never extrapolates.
const Map=preload("res://district_map.gd")
const Start=preload("res://startup.gd")
const Slots=preload("res://save_slots.gd")
const PC=preload("res://pc_desktop.gd")
var variant:="after";var output:="";var k:=0;var bad:=0
func _initialize()->void:call_deferred("run")
func step(n:=4)->void:
	for i in n:await process_frame
func check(ok:bool,what:String)->void:
	k+=1
	if not ok:bad+=1;printerr("FAIL "+what)
func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--side="):variant=arg.trim_prefix("--side=")
		if arg.begins_with("--png="):output=arg.trim_prefix("--png=")
	if not output.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":quit(2);return
		DirAccess.make_dir_recursive_absolute(output);print("RENDERING: ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	seed(42872);var app:=Start.new();var d:="user://market-witness-%d"%Time.get_ticks_usec();app.store=Slots.new(d,d+"/unused.json");root.add_child(app);await step();await app.start_slot(0,"Мария")
	var g=app.game;check(g.session_ready,"actual playable");g.set_process(false);g.set_physics_process(false)
	var money:int=g.economy.balance;var phy:Dictionary=g.physique.duplicate(true);var stock:Dictionary=g.economy.stock.duplicate(true)
	for size:Vector2i in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=size;await step(5)
		for idx in [1,0,2]:
			var native_mode:bool=(size.x==1280 and idx in [1,2]) or (size.x==1920 and idx==1) or (size.x==800 and idx==2)
			if not output.is_empty() and not native_mode:continue
			g.hud_text_index=idx;g.apply_hud_text_scale();g.refresh_hud();await step()
			for zone in ["grocery","sports"]:
				g.walk_pos=Map.SHOP_POINTS[zone];g.athlete.position=g.walk_pos
				var sh=g.campus_shop;check(sh.enter(),"enter "+zone);await step(8)
				# Keep the entire old compact availability contract; the new default
				# larger-image gallery is checked separately. Switch through actual UI.
				if variant=="after" and sh.gallery_mode:sh.view_toggle.pressed.emit();await step(8)
				var sc:=sh.purchase_list.get_parent() as ScrollContainer;sc.scroll_vertical=0;sh.close_button.grab_focus();await step()
				var view:Rect2=sc.get_global_rect();var px:=root.get_stretch_transform().get_scale().y;var total:=0;var full:=0;var seen:={}
				for id in sh.product_rows:
					var tile:Control=sh.product_rows[id]
					if not tile.visible:continue
					total+=1
					if view.grow(1).encloses(tile.get_global_rect()) and view.grow(1).encloses(sh.buttons[id].get_global_rect()):full+=1
					if variant=="after":
						var im:TextureRect=sh.icons[id];var tex:=im.texture as AtlasTexture
						check(is_instance_valid(tex) and tex.region.size==sh.ART_CELL and not seen.has(tex.region.position),"unique original art "+id);seen[tex.region.position]=true
						check(sh.product_copy[id].get_theme_font_size("font_size")*px>=13.3 and sh.buttons[id].get_theme_font_size("font_size")*px>=14.2,"readable actual type "+id)
						check(tile.get_global_rect().grow(1).encloses(sh.buttons[id].get_global_rect()),"buy button not cropped "+id)
						var title:Label=sh.titles[id];check(title.get_line_count()<=2 and tile.get_global_rect().grow(1).encloses(title.get_global_rect()),"full product name "+id+" "+str(size))
				check(total==sh.catalog(zone).size() and full>0,"all actual products "+zone)
				if variant=="after":
					check(sh.get_global_rect().grow(1).encloses(sh.shop_frame.get_global_rect()),"panel inside viewport "+str(size))
					check(full>=(4 if zone=="grocery" else (12 if size.x>=1280 else 4)),"more products at first view "+zone+" "+str(full)+" "+str(size))
				print("MARKET ",variant," ",zone," ",size.x,"x",size.y," ",roundi(100*PC.HUD_TEXT[idx]),"% FULL ",full,"/",total," PANEL ",(sh.shop_frame.size*px).round()," SCROLL ",(view.size*px).round())
				if not output.is_empty():
					await step(12);await RenderingServer.frame_post_draw;var picture:=root.get_texture().get_image();var name:="%s-%dx%d-%d.png"%[zone,size.x,size.y,roundi(100*PC.HUD_TEXT[idx])]
					var actual:=picture.get_size() if picture!=null else Vector2i.ZERO
					var expected_content:=Vector2i((root.get_visible_rect().size*root.get_stretch_transform().get_scale()).round())
					var dimensions_ok:=actual==size or (size==Vector2i(800,600) and actual in [Vector2i(800,450),expected_content] and actual.x==800 and actual.y>=448 and actual.y<=600)
					print("FRAME ",name," window=",size," expected_content=",expected_content," native_pixels=",actual)
					var saved:=picture!=null and not picture.is_empty() and picture.save_png(output.path_join(name))==OK
					check(saved and dimensions_ok,"unaltered native framebuffer "+name+" "+str(actual))
				if variant=="after" and zone=="sports":
					sh.select_shelf(2);await step();check(sh.buttons["1:1"].visible and not sh.buttons.protein.visible,"actual apparel")
					sh.search_box.text="вкладыши";sh.search_box.text_changed.emit("вкладыши");await step();check(sh.buttons["3:4"].visible and not sh.buttons["1:1"].visible,"actual search")
					sh.search_box.text="нет совпадений";sh.search_box.text_changed.emit("нет совпадений");await step();check(sh.no_results.visible and not sc.visible,"empty result")
					sh.search_box.text="";sh.search_box.text_changed.emit("");sh.select_shelf(0);await step();sh.product_rows["3:8"].grab_focus();await step();check(sh.product_rows["3:8"].has_focus() and sh.focus_note.text.contains("Наушники"),"keyboard reaches unaffordable detail")
				sh.close_button.pressed.emit();await step();check(not sh.visible,"exit")
	check(g.economy.balance==money and g.economy.stock==stock and g.physique==phy,"browsing never changes save")
	app.queue_free();await step();print("MARKET RESULT ",variant," ",k," checks, ",bad," failures");quit(int(bad>0))
