extends SceneTree
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
var g:Node;var checks:=0;var bad:=0;var seen:={}
var captures:=""
func configure_capture():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--png="):captures=a.trim_prefix("--png=")
	if not captures.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":quit(2);return
		DirAccess.make_dir_recursive_absolute(captures)
		print("NATIVE ",DisplayServer.get_name()," ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
func snap(tag:String):
	if captures.is_empty():return
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image();var sz:=root.size
	# The captured native canvas excludes letterbox margins on the 800x600 display.
	var expected:=Vector2i(sz.x,roundi(sz.x*9./16.))
	var key:="%s-window%dx%d-canvas%dx%d.png"%[tag,sz.x,sz.y,im.get_width(),im.get_height()]
	ck(not im.is_empty() and im.get_size() in [sz,expected] and im.save_png(captures.path_join(key))==OK,"native image "+key)
func _initialize():call_deferred("go")
func ck(ok:bool,msg:String):
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func frames(n:=3):
	for i in n:await process_frame
func step(n:int):
	for i in n:g._physics_process(1./60.)
func key(k:Key,on:bool):
	var e:=InputEventKey.new();e.physical_keycode=k;e.keycode=k;e.pressed=on;Input.parse_input_event(e);Input.flush_buffered_events()
func mount(kind:int)->bool:
	if g.mounted:g.toggle_mount();step(85)
	if kind==-1:
		g.walk_pos=Stations.FLOOR_POINTS[1];g.athlete.position=g.walk_pos;g.refresh_hud();key(KEY_F,true);step(1);key(KEY_F,false)
	else:
		var id:=Stations.TYPES.find(kind);g.walk_pos=Stations.center(id)+Vector3(0,0,1.05);g.athlete.position=g.walk_pos;g.refresh_hud();g.toggle_mount()
	step(100);g.refresh_hud();return g.mounted and g.station==(1 if kind==-1 else kind)
func pick(ex:int):
	if g.Balance.FRONT_VARIANTS.has(ex):var ix:int=g.Balance.FRONT_VARIANTS.find(ex)+1;g.front_select.select(ix);g.front_select.item_selected.emit(ix)
	elif g.Balance.MUSCLE_UPS.has(ex):var ix:int=g.Balance.MUSCLE_UPS.find(ex)+1;g.muscle_up_select.select(ix);g.muscle_up_select.item_selected.emit(ix)
	else:g.exercise_buttons[ex].pressed.emit()
	g.refresh_hud()
func sleeve_truth(w:Control):
	var ez:bool=w.weight_kind=="ez";var stack:Array=g.scott_stack if ez else (g.squat_stack if w.weight_kind=="squat" else g.bench_stack)
	var used:int=g.FreeWeights.scott_used_mm(stack) if ez else g.PlateLoad.used_mm(stack);var cap:int=g.FreeWeights.SCOTT_SLEEVE_MM if ez else g.PlateLoad.SLEEVE_MM
	ck(w.sleeve.stack==stack and w.sleeve.occupied==used and w.sleeve.capacity==cap,"actual ordered loaded iron geometry")
	ck(w.capacity_meter.value==used and w.capacity_meter.max_value==cap and w.capacity_label.text.contains(str(used)+"/"+str(cap)),"actual capacity readback")
func go():
	configure_capture()
	# Startup may reject a name or save before the session ever enters the tree.
	# Constructing and freeing that candidate must not strand unattached UI controls.
	var career_type=load("res://game.gd");var orphan_count:=Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for i in 5:var unopened=career_type.new();unopened.free()
	ck(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)==orphan_count,"five unentered careers leave zero new orphans")
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	g=Game.new();var d:="user://workbench-"+str(Time.get_ticks_usec());g.save_store=Slots.new(d,d+"/legacy.json");g.slot_index=1;root.add_child(g);await frames();g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);var w=g.load_workbench
	for f in [0,-1,5,6,22,23,24,28]:
		ck(mount(f),"arrived at current apparatus "+str(f))
		for ex:int in g.station_options():
			pick(ex);ck(g.exercise==ex,"actual UI exercise "+str(ex));seen[ex]=true;w.trigger.pressed.emit();await frames();ck(w.is_visible_in_tree() and w.selected_ex==ex,"new panel "+str(ex));ck(w.topic.text==g.NAMES[ex] and not g.active,"correct exercise title "+str(ex))
			if ex in [6,22,23]:
				var raw:Array=g.FreeWeights.SCOTT_VALUES if ex==23 else g.PlateLoad.VALUES;ck(w.chips.size()==raw.size() and w.picker.visible and w.previous.visible,"plate population "+str(ex));var save_id:int=w.chips[0].get_instance_id()
				for ix in raw.size():
					var old:float=g.mass;w.chips[ix].pressed.emit();ck(is_equal_approx(g.mass,old+2.*raw[ix]),"real pair adds "+str(raw[ix]));sleeve_truth(w);w.previous.pressed.emit();ck(is_equal_approx(g.mass,old),"undo pair");sleeve_truth(w)
				ck(w.chips[0].get_instance_id()==save_id,"not rebuilt while changing load");var cap:int=g.FreeWeights.SCOTT_PAIRS if ex==23 else g.PlateLoad.MAX_PAIRS
				for i in cap:w.chips[0].pressed.emit()
				var edge:float=g.mass;w.chips[0].pressed.emit();ck(w.chips[0].disabled and g.mass==edge,"physical sleeve/Scott limit enforced");sleeve_truth(w)
				if ex!=23:
					ck(w.detail.text.contains("мм") and not w.detail.text.contains("5 пар"),"real physical sleeve shown")
					ck(g.mass>20.0+5*2.5,"more than five actual pairs are selectable")
				for i in cap:w.previous.pressed.emit()
				if ex==22:
					var old:float=g.mass;w.up.pressed.emit();ck(g.mass>old,"legacy squat + control still works");w.down.pressed.emit();ck(g.mass==old,"legacy squat - control still works")
			elif ex in [24,25,26,27,29]:
				var old:float=g.mass;w.up.pressed.emit();ck(g.mass>old and not g.active,"canonical upward unit");w.down.pressed.emit();ck(is_equal_approx(g.mass,old),"return down");ck(w.mass.text.contains("одна гантель") if ex in [24,25,26,27] else (w.mass.text.contains("целиком") if ex==22 else w.mass.text.contains("дополнительный")),"honest unit")
			elif not g.weight_row.visible:ck(not w.adjust.visible and not w.picker.visible and w.mass.text=="Собственный вес","no invented adjustment for "+str(ex))
			for sz in [Vector2i(800,600),Vector2i(1024,768),Vector2i(1280,720),Vector2i(1920,1080)]:
				if not captures.is_empty() and ex not in [0,6,9,22,23,24,29]:continue
				root.size=sz
				for idx in [1,0,2]:
					if not captures.is_empty() and idx!=([2,0,1][[800,1280,1920].find(sz.x)]):continue
					g.hud_text_index=idx;w.fit();await frames();var box:Rect2=w.get_global_rect();var card:Rect2=w.panel.get_global_rect();var px:=root.get_stretch_transform().get_scale().y
					await snap("exercise%d-%d"%[ex,roundi(100.*g.PCSettings.HUD_TEXT[idx])])
					ck(box.grow(2).encloses(card) and card.grow(2).encloses(w.close.get_global_rect()) and card.grow(2).encloses(w.detail.get_global_rect()),"fits "+str(ex)+" "+str(sz)+" "+str(idx));ck(w.detail.get_theme_font_size("font_size")*px>=14.,"no tiny font");var wide:bool=w.size.x*px>=1000. and w.size.y*px>=550.
					var art:=w.art_large.texture as AtlasTexture;var compact_art:=w.art_small.texture as AtlasTexture
					ck(w.art_box.visible==wide and w.art_small.visible!=wide and art!=null and compact_art!=null and art.atlas==w.EQUIPMENT_ART and art.region==compact_art.region,"actual responsive ImageGen equipment art")
					var selected:int=w.ART_KINDS.find(w.weight_kind)
					ck(selected>=0 and art.region.position==Vector2(selected%4,floori(selected/4.0))*Vector2(256,288),"actual correct generated equipment category")
					if wide:ck(card.grow(2).encloses(w.art_caption.get_global_rect()) and w.art_caption.text.contains("фактическая нагрузка"),"honest artwork caption")
					for b:Button in w.find_children("*","Button",true,false):
						if b.is_visible_in_tree() and w.panel.is_ancestor_of(b):
							ck(card.grow(2).encloses(b.get_global_rect()) and b.get_theme_font_size("font_size")*px>=14.,"full actual target "+b.text+" "+str(sz))
					if w.sleeve.visible:
						ck(card.grow(2).encloses(w.sleeve.get_global_rect()) and card.grow(2).encloses(w.capacity_meter.get_global_rect()),"actual capacity diagram fits")
						sleeve_truth(w)
			key(KEY_ESCAPE,true);key(KEY_ESCAPE,false);ck(not w.visible and g.mounted and not g.active,"Escape returns to real preparation")
	ck(seen.size()==34,"all 34 actual movement IDs, got "+str(seen.keys()))
	ck(mount(-1),"real floor for active guard");key(KEY_SPACE,true);step(7);ck(g.active,"real live set");w.trigger.pressed.emit();ck(not w.visible and g.active,"live set not ended by workbench");key(KEY_SPACE,false)
	g.queue_free();await frames();print("EDITORIAL WORKBENCH RESULT ",checks," checks, ",bad," failures; IDs=",seen.size());quit(1 if bad else 0)
